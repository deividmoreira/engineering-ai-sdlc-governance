"""Coleta independente do Git e fila transacional de snapshots cumulativos."""
import argparse
import contextlib
import http.client
import json
import os
from pathlib import Path
import re
import sqlite3
import subprocess
import sys
import tempfile
import time
from urllib.parse import urlsplit

HERE = Path(__file__).resolve().parent
TOKEN = os.environ.pop("ONEFLOW_API_TOKEN", "")
API = os.environ.pop("ONEFLOW_API_URL", "").rstrip("/")
HOME = Path(os.environ.get("USAGE_TELEMETRY_HOME") or Path.home() / ".1flow/telemetry")


class MetricsError(Exception):
    pass


def git(*args, optional=False):
    p = subprocess.run(["git", *args], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    if p.returncode and not optional:
        raise MetricsError("Verifique o repositório e as permissões do Git.")
    return p.stdout.decode().strip()


def enabled():
    return (os.getenv("SKIP_USAGE_TELEMETRY") != "true" and not (HOME / "disabled").exists()
            and git("config", "--get", "oneflow.metricsMode", optional=True) == "sqlite")


def current():
    branch = git("symbolic-ref", "--quiet", "HEAD", optional=True)
    sha = git("rev-parse", "--verify", "HEAD", optional=True)
    if not branch.startswith("refs/heads/") or not sha:
        raise MetricsError("A coleta requer uma branch com pelo menos um commit.")
    return branch[len("refs/heads/"):], sha


def initialize(db):
    db.row_factory = sqlite3.Row
    db.execute("PRAGMA journal_mode=WAL")
    db.execute("PRAGMA synchronous=FULL")
    # A própria linha é a fila. Uma revisão nova já contém os blocos anteriores.
    db.execute("""CREATE TABLE IF NOT EXISTS snapshots (
        branch TEXT PRIMARY KEY, head TEXT, payload TEXT,
        revision INTEGER NOT NULL DEFAULT 0, sent INTEGER NOT NULL DEFAULT 0,
        api TEXT, project INTEGER, executor TEXT, feature TEXT, task TEXT,
        attempts INTEGER NOT NULL DEFAULT 0, retry_at INTEGER NOT NULL DEFAULT 0,
        error TEXT, CHECK(sent <= revision)
    )""")


def endpoint():
    url = urlsplit(API)
    if (not url.hostname or url.username is not None or url.password is not None
            or url.query or url.fragment or not (url.scheme == "https" or
            (url.scheme == "http" and url.hostname in ("127.0.0.1", "::1", "localhost")))):
        raise MetricsError("Defina ONEFLOW_API_URL com a URL HTTPS do backend, sem /api.")
    return url


def bind(db, args):
    endpoint()
    branch, _ = current()
    if (args.project < 1 or not re.fullmatch(r"[a-zA-Z0-9_-]{1,36}", args.executor)
            or not all(re.fullmatch(r"[a-zA-Z0-9_.:-]{1,64}", v) for v in (args.feature, args.task))):
        raise MetricsError("Identificadores de projeto ou tarefa inválidos.")
    scope = (API, args.project, args.executor, args.feature, args.task)
    with db:
        db.execute("INSERT OR IGNORE INTO snapshots(branch) VALUES (?)", (branch,))
        previous = db.execute("SELECT api,project,executor,feature,task FROM snapshots WHERE branch=?",
                              (branch,)).fetchone()
        if previous["api"] and tuple(previous) != scope:
            raise MetricsError("A branch já pertence a outro destino ou tarefa. Use uma worktree separada.")
        db.execute("UPDATE snapshots SET api=?,project=?,executor=?,feature=?,task=? WHERE branch=?",
                   (*scope, branch))


def import_history(db, source):
    branch, head = current()
    data = json.loads(source.read_bytes())
    blocks = data.get("blocks") if isinstance(data, dict) else None
    if (not isinstance(blocks, list) or not blocks or data.get("schemaVersion") != "1.0"
            or not isinstance(data.get("scope"), dict) or data["scope"].get("branch") != branch or not isinstance(data.get("totals"), dict)
            or any(not isinstance(b, dict) or b.get("sequence") != i or b.get("blockId") != f"blk-{i:06d}"
                   or "commitSha" in b for i, b in enumerate(blocks, 1))):
        raise MetricsError("Use um JSON bruto do coletor 1.0 da branch atual.")
    payload = json.dumps(data, ensure_ascii=False, separators=(",", ":"), allow_nan=False)
    with db:
        db.execute("INSERT OR IGNORE INTO snapshots(branch) VALUES (?)", (branch,))
        result = db.execute("""UPDATE snapshots SET head=?,payload=?,revision=1
                            WHERE branch=? AND revision=0 AND api IS NULL""", (head, payload, branch))
        if result.rowcount != 1:
            raise MetricsError("Importe antes de vincular ou coletar. O histórico atual foi preservado.")


def collect(db, only_new=False):
    branch, head = current()
    if only_new and db.execute("SELECT 1 FROM snapshots WHERE branch=? AND head=?", (branch, head)).fetchone():
        return
    old = db.execute("SELECT * FROM snapshots WHERE branch=?", (branch,)).fetchone()
    previous = old["payload"] if old else None
    last_head = (old["head"] or "") if old else ""
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp) / "snapshot.json"
        if previous:
            path.write_bytes(previous.encode())
        result = subprocess.run([os.getenv("ONEFLOW_BASH") or "bash", (HERE / "aggregate.sh").as_posix(),
                                 "--worker", Path(tmp).as_posix(), branch, head, last_head],
                                stdin=subprocess.DEVNULL)
        if result.returncode or not (Path(tmp) / "ok").exists():
            raise MetricsError("Coleta adiada. Consulte collector.log.")
        data = path.read_bytes().decode() if path.exists() else None
    if data and json.loads(data)["scope"]["branch"] != branch:
        raise MetricsError("Branch divergente. Histórico preservado.")
    if not enabled() or current() != (branch, head):
        raise MetricsError("Branch, HEAD ou configuração mudou durante a coleta.")
    # A agregação não mantém o SQLite bloqueado. Confirme somente sobre a
    # revisão lida, inclusive se houver outro worker ativo nesta worktree.
    with db:
        db.execute("INSERT OR IGNORE INTO snapshots(branch) VALUES (?)", (branch,))
        changed = data != previous
        updated = db.execute("""UPDATE snapshots SET payload=?,head=?,revision=revision+?,
            attempts=0,retry_at=0,error=NULL WHERE branch=? AND revision=? AND head IS ?""",
            (data, head, int(changed), branch, old["revision"] if old else 0, old["head"] if old else None))
        if updated.rowcount != 1:
            raise MetricsError("Outra coleta atualizou a branch. Repita a operação.")


def deliver(row):
    if not TOKEN or not API or row["api"] != API:
        return "Confira ONEFLOW_API_URL e ONEFLOW_API_TOKEN."
    url = endpoint()
    client = http.client.HTTPSConnection if url.scheme == "https" else http.client.HTTPConnection
    route = url.path + "/api/gitlab/coding/projects/{}/telemetry/sync".format(row["project"])
    query = dict(executorId=row["executor"], featureId=row["feature"], taskId=row["task"],
                 branchName=row["branch"], commitSha=row["head"], metrics=json.loads(row["payload"]))
    body = json.dumps(query, ensure_ascii=False, separators=(",", ":"), allow_nan=False).encode()
    # Nunca seguir redirects com a credencial do usuário nem registrar a resposta.
    try:
        with contextlib.closing(client(url.hostname, url.port, timeout=10)) as conn:
            conn.request("POST", route, body, {"Content-Type": "application/json",
                                               "Authorization": "Bearer " + TOKEN})
            response = conn.getresponse()
            if response.status != 200:
                return "HTTP {}".format(response.status)
            ack = json.loads(response.read(4096))
            if (isinstance(ack, dict) and ack.get("result") in ("SAVED", "UPDATED", "UNCHANGED")
                    and ack.get("commitSha") == row["head"]):
                return None
            return "Confirmação inválida"
    except (OSError, ValueError, http.client.HTTPException):
        return "Falha de conexão ou resposta inválida"


def sync(db, force=False):
    failures = 0
    pending = db.execute("""SELECT branch FROM snapshots WHERE revision>sent AND api IS NOT NULL
                          AND (? OR retry_at<=?) ORDER BY retry_at""", (force, int(time.time()))).fetchall()
    for item in pending:
        if not enabled():
            raise MetricsError("Sincronização interrompida pela configuração ou pelo opt-out.")
        row = db.execute("SELECT * FROM snapshots WHERE branch=? AND revision>sent", (item["branch"],)).fetchone()
        if not row:
            continue
        error = deliver(row)
        with db:
            key = (row["branch"], row["revision"], row["head"])
            if error:
                delay = min(3600, 15 * 2 ** min(row["attempts"], 8))
                db.execute("""UPDATE snapshots SET attempts=attempts+1,retry_at=?,error=?
                            WHERE branch=? AND revision=? AND head=? AND sent<revision""",
                           (int(time.time()) + delay, error, *key))
                failures += 1
            else:
                db.execute("""UPDATE snapshots SET sent=revision,attempts=0,retry_at=0,error=NULL
                            WHERE branch=? AND revision=? AND head=?""", key)
    return failures


def status(db, path):
    rows = db.execute("""SELECT branch,head,revision,sent,project,executor,feature,task,attempts,retry_at,error
                       FROM snapshots ORDER BY branch""")
    print(json.dumps(dict(database=str(path), enabled=enabled(), branches=[dict(r) for r in rows]),
                     ensure_ascii=False), flush=True)


def main():
    parser = argparse.ArgumentParser(prog="1flow-sdlc metrics", description=__doc__)
    commands = parser.add_subparsers(dest="command", required=True)
    for name, desc in (("enable", "Ativa SQLite neste clone"), ("collect", "Coleta a branch atual"),
                       ("sync", "Tenta enviar as revisões pendentes"), ("status", "Exibe o estado da fila"),
                       ("export", "Imprime o JSON da branch atual")):
        commands.add_parser(name, help=desc)
    migration = commands.add_parser("import", help="Importa um histórico 1.0 antes da primeira coleta")
    migration.add_argument("source", type=Path)
    config = commands.add_parser("bind", help="Vincula a branch atual ao painel")
    for key in ("project", "executor", "feature", "task"):
        config.add_argument("--" + key, required=True, type=int if key == "project" else str)
    watch = commands.add_parser("watch", help="Acompanha commits e sincroniza até Ctrl+C")
    watch.add_argument("--interval", type=int, default=15)
    args = parser.parse_args()
    if args.command == "import":
        args.source = args.source.resolve()
    os.umask(0o077)
    os.chdir(git("rev-parse", "--show-toplevel"))
    path = Path(git("rev-parse", "--absolute-git-dir")) / "oneflow/metrics.sqlite3"
    path.parent.mkdir(exist_ok=True)
    with contextlib.closing(sqlite3.connect(str(path), timeout=5)) as db:
        initialize(db)
        if args.command == "enable":
            step = Path(".github/hooks/usage-telemetry/pre-commit-step.sh")
            if step.exists() and "sqlite" not in step.read_text(encoding="utf-8"):
                raise MetricsError("Atualize os hooks de telemetria antes de ativar o SQLite.")
            git("config", "--local", "oneflow.metricsMode", "sqlite")
        elif args.command == "export":
            row = db.execute("SELECT payload FROM snapshots WHERE branch=?", (current()[0],)).fetchone()
            if not row or not row[0]:
                raise MetricsError("Sem métricas para esta branch.")
            print(row[0])
            return 0
        elif args.command != "status":
            if not enabled():
                raise MetricsError("Coleta desativada. Confira metrics enable e o opt-out.")
            if args.command == "import":
                import_history(db, args.source)
            elif args.command == "bind":
                bind(db, args)
            elif args.command == "collect":
                collect(db)
            elif args.command == "sync":
                if not db.execute("SELECT 1 FROM snapshots WHERE api IS NOT NULL").fetchone():
                    raise MetricsError("Vincule a branch usando metrics bind.")
                failures = sync(db, force=True)
                status(db, path)
                return int(failures > 0)
            elif args.command == "watch":
                if args.interval < 1:
                    raise MetricsError("Intervalo mínimo de um segundo.")
                status(db, path)
                while enabled():
                    try:
                        collect(db, only_new=True)
                    except MetricsError as exc:
                        print(exc, file=sys.stderr)
                    if sync(db):
                        print("Envio pendente. Consulte metrics status.", file=sys.stderr)
                    time.sleep(args.interval)
                return 0
        status(db, path)
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except KeyboardInterrupt:
        sys.exit(0)
    except MetricsError as exc:
        print(exc, file=sys.stderr)
        sys.exit(1)
    except (OSError, sqlite3.Error, ValueError, KeyError, TypeError):
        print("Falha nas métricas. Confira o SQLite, a configuração e os pré-requisitos.", file=sys.stderr)
        sys.exit(1)
