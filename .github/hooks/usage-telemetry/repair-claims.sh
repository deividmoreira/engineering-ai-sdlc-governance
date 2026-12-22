#!/bin/bash
# 1Flow Usage Telemetry — repair-claims.sh
#
# Repara o ledger de posse (~/.1flow/telemetry/claims.json) contaminado por
# execucoes ANTERIORES a ADR-0009 (janela merge-base sem teto de lookback e
# sem veto por branch/repo do marcador — ver
# adr/0009-atribuicao-por-nascimento-de-branch.md). Nunca remove uma
# entrada: marca como TOMBSTONE (sem dono), garantindo que nunca mais seja
# reivindicada por nenhuma branch/repo.
#
# Este script e MANUAL — nunca roda automaticamente no pre-commit. Sempre em
# modo dry-run por padrao; requer --apply explicito para escrever, e cria um
# backup do ledger antes de qualquer escrita.
#
# Uso:
#   repair-claims.sh --repo <nome> --branch <branch> [--repo-root <path>] [--apply]
#
# Exemplo (branch feature/LBCO-1033-telemetry do repo ai-sdlc-workflow-ui):
#   cd ai-sdlc-workflow-ui
#   .github/hooks/usage-telemetry/repair-claims.sh \
#     --repo ai-sdlc-workflow-ui --branch feature/LBCO-1033-telemetry
#   # revisar a saida (dry-run) e, se correta:
#   .github/hooks/usage-telemetry/repair-claims.sh \
#     --repo ai-sdlc-workflow-ui --branch feature/LBCO-1033-telemetry --apply
#   git add .1flow/metrics/feature-LBCO-1033-telemetry.json  # apos proximo commit
#
# Escopo (ver ADR-0009 e repair-claims.jq para os criterios completos):
#   1. Turnos possuidos por repo+branch cujo completedAt e anterior ao
#      nascimento REAL recalculado da branch (tel_branch_start_ms).
#   2. Turnos cujo marcador correlacionado (por requestId, re-extraido AGORA
#      dos transcripts locais ainda existentes) declara branch/repo
#      diferente — veto retroativo.
#   3. Marcadores cujo turno foi tombstoned no criterio 1 ou 2, ou cujo
#      proprio branch/repo declarado diverge.
#
# Limitacao conhecida: turnos cujo arquivo em ~/.1flow/telemetry/turns/ ou
# cujo transcript de chat ja nao existe mais nesta maquina nao podem ser
# reavaliados pelos criterios acima — permanecem intocados.

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh" 2>/dev/null || { echo "erro: nao foi possivel carregar lib/common.sh" >&2; exit 1; }

APPLY=false
REPO_NAME=""
BRANCH=""
REPO_ROOT=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --apply) APPLY=true; shift ;;
    --repo) REPO_NAME="${2:-}"; shift 2 ;;
    --branch) BRANCH="${2:-}"; shift 2 ;;
    --repo-root) REPO_ROOT="${2:-}"; shift 2 ;;
    -h|--help)
      sed -n '2,40p' "$0" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    *) echo "argumento desconhecido: $1" >&2; exit 1 ;;
  esac
done

if [[ -z "$REPO_NAME" || -z "$BRANCH" ]]; then
  echo "uso: repair-claims.sh --repo <nome> --branch <branch> [--repo-root <path>] [--apply]" >&2
  exit 1
fi

if ! command -v jq &>/dev/null; then
  echo "erro: jq ausente" >&2
  exit 1
fi

LEDGER_FILE="$(tel_home)/claims.json"
if [[ ! -f "$LEDGER_FILE" ]]; then
  echo "nada a reparar — ledger inexistente: $LEDGER_FILE"
  exit 0
fi
if ! jq empty "$LEDGER_FILE" 2>/dev/null; then
  echo "erro: ledger invalido: $LEDGER_FILE" >&2
  exit 1
fi
# LEDGER_FILE ja foi validado acima (existe e e JSON valido) — repassado
# direto via --slurpfile abaixo, nunca via --argjson (o ledger nao tem teto
# de crescimento e um argumento literal de linha de comando eventualmente
# estoura o limite do SO, bem menor no Windows/CreateProcess do que em
# Linux/macOS — ver ADR-0012 e claims.jq).

# Resolve repo_root para recalcular branchStartMs/remoteHash/branchSlug — se
# nao informado explicitamente, tenta o diretorio atual.
if [[ -z "$REPO_ROOT" ]]; then
  REPO_ROOT=$(git rev-parse --show-toplevel 2>/dev/null || printf '')
fi

REMOTE_HASH=""
BRANCH_SLUG=""
NEW_BRANCH_START_MS="null"
NEW_BRANCH_START_SOURCE="none"
STORAGE_ROOT=""
STORAGE_HASHES=""
if [[ -n "$REPO_ROOT" && -d "$REPO_ROOT/.git" ]]; then
  pushd "$REPO_ROOT" >/dev/null 2>&1 || true
  REMOTE_HASH=$(tel_remote_hash)
  BRANCH_SLUG=$(tel_branch_slug "$BRANCH")
  RESULT="$(tel_branch_start_ms "$BRANCH")"
  NEW_BRANCH_START_MS="${RESULT%%|*}"
  NEW_BRANCH_START_SOURCE="${RESULT##*|}"
  [[ "$NEW_BRANCH_START_MS" =~ ^[0-9]+$ ]] || NEW_BRANCH_START_MS="null"
  STORAGE_ROOT="$(tel_ide_storage_root)"
  STORAGE_HASHES="$(tel_workspace_storage_dirs 2>/dev/null || printf '')"
  popd >/dev/null 2>&1 || true
else
  echo "aviso: --repo-root nao aponta para um repositorio git valido — recalculo de branchStartMs e re-extracao de marcadores desabilitados (apenas turnos ja avaliaveis por outros meios serao considerados)" >&2
fi

# Turnos conhecidos localmente (mesma fonte que aggregate.sh usa em seu
# Passo 4) — necessario para recuperar completedAt, que NAO fica gravado no
# ledger (o ledger so guarda claimedAt, o instante da reivindicacao).
TURNS_DIR="$(tel_home)/turns"
WORK_DIR=$(mktemp -d 2>/dev/null || printf '/tmp/tel-repair-%s' "$$")
mkdir -p "$WORK_DIR" 2>/dev/null || exit 1
trap 'tel_unlock_collector; rm -rf "$WORK_DIR"' EXIT
if [[ "$APPLY" == true ]] && ! tel_lock_collector; then
  echo "erro: coleta em andamento ou sem acesso ao lock; tente novamente" >&2
  exit 1
fi

ALL_TURNS_NDJSON="${WORK_DIR}/all_turns.ndjson"
: > "$ALL_TURNS_NDJSON"
if [[ -d "$TURNS_DIR" ]]; then
  for tf in "$TURNS_DIR"/*.json; do
    [[ -f "$tf" ]] && cat "$tf" >> "$ALL_TURNS_NDJSON" 2>/dev/null
  done
fi
ALL_TURNS_SESSIONS_FILE="${WORK_DIR}/all_turns_sessions.json"
if [[ -s "$ALL_TURNS_NDJSON" ]]; then
  jq -s '.' "$ALL_TURNS_NDJSON" > "$ALL_TURNS_SESSIONS_FILE" 2>/dev/null || echo '[]' > "$ALL_TURNS_SESSIONS_FILE"
else
  echo '[]' > "$ALL_TURNS_SESSIONS_FILE"
fi

# Marcadores re-extraidos dos transcripts LOCAIS AINDA EXISTENTES para este
# repositorio — usado apenas para o criterio de veto retroativo. Sessoes
# cujo transcript ja foi limpo pelo VS Code simplesmente nao produzem
# marcador aqui (fail-open, documentado).
NEW_MARKERS_NDJSON="${WORK_DIR}/markers.ndjson"
: > "$NEW_MARKERS_NDJSON"
if [[ -n "$STORAGE_HASHES" ]]; then
  while IFS= read -r hash; do
    [[ -z "$hash" ]] && continue
    cs_dir="${STORAGE_ROOT}/workspaceStorage/${hash}/chatSessions"
    [[ -d "$cs_dir" ]] || continue
    for f in "$cs_dir"/*.jsonl; do
      [[ -f "$f" ]] || continue
      session_id=$(basename "$f" .jsonl)
      tel_extract_markers_all "$f" "$session_id" >> "$NEW_MARKERS_NDJSON" 2>/dev/null || true
    done
  done <<< "$STORAGE_HASHES"
fi

REPAIRED_LEDGER=$(jq -n \
  --slurpfile prevLedger "$LEDGER_FILE" \
  --slurpfile turnsSessions "$ALL_TURNS_SESSIONS_FILE" \
  --slurpfile markerLines "$NEW_MARKERS_NDJSON" \
  --arg repo "$REPO_NAME" \
  --arg remoteHash "$REMOTE_HASH" \
  --arg branch "$BRANCH" \
  --arg branchSlug "$BRANCH_SLUG" \
  --arg jiraKey "$(tel_jira_key "$BRANCH")" \
  --arg now "$(tel_now_iso)" \
  --argjson newBranchStartMs "$NEW_BRANCH_START_MS" \
  -f "${SCRIPT_DIR}/repair-claims.jq")

if [[ -z "$REPAIRED_LEDGER" ]]; then
  echo "erro: repair-claims.jq nao produziu saida" >&2
  exit 1
fi

TOMBSTONED_TURNS=$(printf '%s' "$REPAIRED_LEDGER" | jq -r '._repairMeta.tombstonedTurnCount')
TOMBSTONED_MARKERS=$(printf '%s' "$REPAIRED_LEDGER" | jq -r '._repairMeta.tombstonedMarkerCount')

echo "repo=${REPO_NAME} branch=${BRANCH}"
echo "branchStartMs recalculado=${NEW_BRANCH_START_MS} (fonte: ${NEW_BRANCH_START_SOURCE})"
echo "turnos a tombstonar: ${TOMBSTONED_TURNS}"
echo "marcadores a tombstonar: ${TOMBSTONED_MARKERS}"

if [[ "$APPLY" != "true" ]]; then
  echo ""
  echo "modo dry-run (nenhuma escrita realizada) — rode novamente com --apply para persistir"
  exit 0
fi

if [[ "$TOMBSTONED_TURNS" == "0" && "$TOMBSTONED_MARKERS" == "0" ]]; then
  echo "nada a reparar — ledger ja consistente para repo=${REPO_NAME} branch=${BRANCH}"
  exit 0
fi

BACKUP_FILE="${LEDGER_FILE}.bak.$(date -u +%Y%m%dT%H%M%SZ 2>/dev/null || echo backup)"
cp "$LEDGER_FILE" "$BACKUP_FILE" 2>/dev/null || { echo "erro: nao foi possivel criar backup em ${BACKUP_FILE}" >&2; exit 1; }
echo "backup criado em: ${BACKUP_FILE}"

FINAL_LEDGER=$(printf '%s' "$REPAIRED_LEDGER" | jq 'del(._repairMeta)')
tel_atomic_write "$LEDGER_FILE" "$FINAL_LEDGER" || exit 1
echo "ledger reparado e persistido em: ${LEDGER_FILE}"
echo ""
echo "proximo passo: gere um novo commit (ou 'git commit --allow-empty -m telemetry-repair') em ${REPO_ROOT:-<repo-root>} na branch ${BRANCH} para regenerar .1flow/metrics/${BRANCH_SLUG:-<slug>}.json com os totais corrigidos."
