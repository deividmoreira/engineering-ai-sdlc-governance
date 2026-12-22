#!/bin/bash
# 1Flow Usage Telemetry — aggregate.sh
#
# Materializa .1flow/metrics/<branch-slug>.json a partir dos transcripts de
# chat locais do VS Code (chatSessions/<sessionId>.jsonl) — SEM depender de
# agent hooks (SessionStart/PreToolUse/PostToolUse/Stop/SubagentStart/Stop),
# que estao desabilitados por policy corporativa (ChatHooks -> chat.useHooks
# = false) em ambientes Fiserv. Ver adr/0002-telemetria-sem-agent-hooks.md.
#
# Arquitetura PULL (rodada no pre-commit — unico momento em que sabemos com
# certeza em qual branch o desenvolvedor esta):
#   1. Resolve quais workspaceStorage/<hash> pertencem a ESTE repositorio
#      (tel_workspace_storage_dirs em lib/common.sh — necessario porque este
#      e um workspace multi-root e o VS Code guarda o historico de chat por
#      workspaceStorage, nao por repositorio).
#   2. Para cada chatSessions/<id>.jsonl encontrado (tetado aos N mais
#      recentes por rodada — USAGE_TELEMETRY_MAX_SESSIONS), roda
#      extract-usage.sh (cursor incremental por sessao, ja existente) e
#      tel_extract_markers_all (marcadores semanticos).
#   3. Ledger de posse (claims.jq): reivindica cada turno/marcador NOVO
#      (ainda nao reivindicado por nenhuma outra branch/repo) para o
#      repo+branch atuais. Idempotente por requestId/sessionId#ordinal —
#      nunca reatribui algo ja reivindicado. Ver claims.jq para as regras de
#      bootstrap (nao reivindica retroativo) e anti-lag do watermark.
#   4. aggregate.jq: carrega as sessões da branch indicadas pelo ledger
#      (mantem apenas o que foi reivindicado para este repo+branch), une com
#      o arquivo ja commitado ($prev) e recomputa totals/byModel/byAgent.
#   5. Guarda anti-vazio/anti-regressao: nunca cria nem sobrescreve o arquivo
#      de metricas com uma agregacao integralmente vazia, e nunca regride um
#      arquivo ja commitado com dados para um estado zerado.
#
# Nunca falha o commit: qualquer erro e registrado em collector.log e o
# script termina com exit 0.
#
# Uso:
#   aggregate.sh [--stage | --path]
#
# Environment variables:
#   SKIP_USAGE_TELEMETRY - "true" para desabilitar (default: unset)
#   USAGE_TELEMETRY_MAX_SESSIONS - teto de transcripts processados por
#     rodada, mais recentes primeiro (default: 50)

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh" 2>/dev/null || exit 0

source "${SCRIPT_DIR}/lib/metrics.sh" || exit 0
TEL_PRECOMMIT=0
[[ "${1:-}" == "--stage" ]] && TEL_PRECOMMIT=1

REPO_ROOT=$(git rev-parse --show-toplevel 2>/dev/null || printf '')
[[ -z "$REPO_ROOT" ]] && exit 0
cd "$REPO_ROOT" || exit 0

BRANCH=$(tel_current_branch)
[[ -z "$BRANCH" ]] && exit 0
tel_resolve_metrics || exit 0
if [[ "${1:-}" == "--path" ]]; then
  printf '%s\n' "$METRICS_FILE"
  exit 0
fi
tel_enabled || exit 0
DIFF_REFS=(--cached)
if [[ "${1:-}" == --worker ]]; then
  # O worker fornece uma cópia privada da última revisão do SQLite.
  # Só ele pode publicar o resultado no banco, após conferir o HEAD novamente.
  [[ "$METRICS_MODE" == sqlite && "$BRANCH" == "$3" && "$(git rev-parse HEAD)" == "$4" ]] || exit 1
  METRICS_FILE="$2/snapshot.json"
  WORKER_DONE="$2/ok"
  parent=$(git rev-parse --verify "$4^" 2>/dev/null || git hash-object -t tree --stdin </dev/null) || exit 1
  # Vários commits podem ter ocorrido entre duas leituras do monitor.
  if [[ "${5:-}" =~ ^[0-9a-f]{40,64}$ && "$5" != "$4" ]] &&
     git merge-base --is-ancestor "$5" "$4" 2>/dev/null; then
    parent="$5"
  fi
  DIFF_REFS=("$parent" "$4")
elif [[ "$METRICS_MODE" == sqlite ]]; then
  [[ "$TEL_PRECOMMIT" == 1 ]] || printf '%s\n' 'Use 1flow-sdlc metrics collect ou metrics watch.' >&2
  exit 0
fi

# Fase 1 do plano LBCO-1452: marca o inicio da medicao de tempo total desta
# rodada (SECONDS e um builtin do bash, nao depende de "date +%N" —
# ausente no "date" nativo do macOS — nem de nenhum comando externo).
TOTAL_START=$SECONDS

# Fase 3 do plano LBCO-1452: aquece onef_python UMA unica vez, chamado
# DIRETAMENTE (nunca dentro de "$(...)", que forca um subshell e descarta o
# cache ao retornar) — populando _ONEF_PYTHON_CHECKED/_ONEF_PYTHON_RESOLVED
# (platform.sh) no PROPRIO processo deste script. Toda chamada subsequente a
# "$(onef_python)" dentro de uma funcao invocada diretamente neste mesmo
# processo (ex.: tel_extract_markers_all, tel_json_escape) ainda forca seu
# proprio subshell, mas esse subshell HERDA o estado ja aquecido do processo
# pai no momento do fork — eliminando uma nova sondagem de interprete
# ("-c 'import sys'") por sessao candidata.
if declare -f onef_python &>/dev/null; then
  onef_python >/dev/null 2>&1 || true
fi

if ! command -v jq &>/dev/null; then
  tel_log_degraded "jq ausente - agregacao de metricas desabilitada"
  exit 0
fi

REPO_NAME=$(tel_repo_name)
REMOTE_HASH=$(tel_remote_hash)
SLUG=$(tel_branch_slug "$BRANCH")
JIRA_KEY=$(tel_jira_key "$BRANCH")
FEATURE_KEY=$(tel_task_feature_key "$BRANCH")
FEATURE_KEY_SOURCE=$(tel_task_feature_key_reason "$BRANCH")
BASE_COMMIT=$(tel_base_commit)
USER_HASH=$(tel_user_hash)
USER_DOMAIN=$(tel_user_domain)

# ---------------------------------------------------------------------------
# Merge-base da branch (estatisticas de diff), janela de nascimento da
# branch (ADR-0007, emendada pela ADR-0009 — ver tel_branch_start_ms em
# lib/common.sh) e carimbo diferido — resolvidos cedo porque o ledger de
# posse (Passo 3, claims.jq) ja precisa de $BRANCH_START_MS para reivindicar
# turnos orfaos no bootstrap.
# ---------------------------------------------------------------------------
MERGE_BASE=""
# shellcheck disable=SC2206 # split intencional por espaco (lista de branches)
BASE_BRANCHES=(${ONEFLOW_BASE_BRANCHES:-develop main master})
for candidate in "${BASE_BRANCHES[@]}"; do
  MERGE_BASE=$(git merge-base HEAD "$candidate" 2>/dev/null || printf '')
  [[ -n "$MERGE_BASE" ]] && break
done

BRANCH_START_RESULT="$(tel_branch_start_ms "$BRANCH")"
BRANCH_START_MS="${BRANCH_START_RESULT%%|*}"
BRANCH_START_SOURCE="${BRANCH_START_RESULT##*|}"
[[ "$BRANCH_START_MS" =~ ^[0-9]+$ ]] || BRANCH_START_MS="null"

# HEAD_COMMIT (ver adr/0011-consolidacao-schema-1-0.md): o hook roda no
# pre-commit, quando HEAD ainda e o commit PAI (o commit sendo criado ainda
# nao existe). O coletor nunca afirma commitSha/committedAt/pushedAt de um
# bloco — essa vinculacao e feita pelo backend ao ler o arquivo de um commit
# real do GitLab. Aqui HEAD_COMMIT serve apenas como scope.headCommit
# (contexto informativo). Repositorio sem nenhum commit ainda -> vazio.
HEAD_COMMIT=$(git rev-parse --short HEAD 2>/dev/null || printf '')

WORK_DIR=$(mktemp -d) || exit 0
PUBLISH_TMP=""
LEDGER_TMP=""
cleanup() {
  [[ -z "$PUBLISH_TMP" ]] || rm -f "$PUBLISH_TMP"
  [[ -z "$LEDGER_TMP" ]] || rm -f "$LEDGER_TMP"
  tel_unlock_collector
  tel_log_timing "total" "$((SECONDS - TOTAL_START))" 2>/dev/null || true
  rm -rf "$WORK_DIR"
}
trap cleanup EXIT
trap 'exit 0' HUP INT TERM

# Cursores e claims.json são compartilhados por todas as worktrees e repos.
# Uma coleta concorrente não deve sobrescrever os claims da primeira.
mkdir -p "$(tel_home)" || exit 0
if ! tel_lock_collector; then
  tel_log_degraded "coleta em andamento ou sem acesso a collector.lock; repita a coleta após o término"
  exit 0
fi
tel_prepare_metrics || { tel_log_degraded "falha ao ler o arquivo de métricas"; exit 0; }

MAX_SESSIONS="${USAGE_TELEMETRY_MAX_SESSIONS:-50}"
STORAGE_ROOT="$(tel_ide_storage_root)"
TURNS_DIR="$(tel_home)/turns"
mkdir -p "$TURNS_DIR" 2>/dev/null || true
# Fase 4 (LBCO-1452): cache de varredura por sessao — ver tel_scan_signature
# em lib/common.sh. Vive fora do repositorio, ao lado de turns/cursors
# (mesmo diretorio raiz da telemetria).
SCAN_CACHE_DIR="$(tel_home)/scan-cache"
mkdir -p "$SCAN_CACHE_DIR" 2>/dev/null || true

# ---------------------------------------------------------------------------
# Passo 1 — resolve workspaceStorage/<hash> deste repositorio e lista
# transcripts candidatos (tetados aos N mais recentes por mtime).
# ---------------------------------------------------------------------------
STAGE_T0=$SECONDS
CANDIDATE_TRANSCRIPTS_FILE="${WORK_DIR}/candidate_transcripts.txt"
: > "$CANDIDATE_TRANSCRIPTS_FILE"

STORAGE_HASHES="$(tel_workspace_storage_dirs 2>/dev/null || printf '')"
if [[ -n "$STORAGE_HASHES" ]]; then
  while IFS= read -r hash; do
    [[ -z "$hash" ]] && continue
    cs_dir="${STORAGE_ROOT}/workspaceStorage/${hash}/chatSessions"
    [[ -d "$cs_dir" ]] || continue
    for f in "$cs_dir"/*.jsonl; do
      [[ -f "$f" ]] && printf '%s\n' "$f" >> "$CANDIDATE_TRANSCRIPTS_FILE"
    done
  done <<< "$STORAGE_HASHES"
else
  tel_log_degraded "nenhum workspaceStorage resolvido para este repositorio nesta rodada" quiet
fi
tel_log_timing "resolve_storage" "$((SECONDS - STAGE_T0))"

STAGE_T0=$SECONDS
SORTED_TRANSCRIPTS_FILE="${WORK_DIR}/sorted_transcripts.txt"
PYTHON_BIN=""
if declare -f onef_python &>/dev/null; then
  PYTHON_BIN=$(onef_python 2>/dev/null || printf '')
elif command -v python3 &>/dev/null; then
  PYTHON_BIN="python3"
fi
if [[ -s "$CANDIDATE_TRANSCRIPTS_FILE" ]] && [[ -n "$PYTHON_BIN" ]]; then
  # Pares "<original><TAB><forma mista>" em lote (onef_path_mixed_list,
  # platform.sh) — necessario porque o Python nativo do Windows nao entende
  # paths POSIX do Git Bash ("/c/...") quando chegam dentro de um ARQUIVO (a
  # conversao automatica de argv do MSYS nao se aplica a conteudo de
  # arquivo). Sem isso, os.path.getmtime() falha silenciosamente para todos
  # os arquivos e a ordenacao por "mais recentes primeiro" fica sem efeito.
  CANDIDATE_PAIRS_FILE="${WORK_DIR}/candidate_pairs.tsv"
  if declare -f onef_path_mixed_list &>/dev/null; then
    onef_path_mixed_list "$CANDIDATE_TRANSCRIPTS_FILE" > "$CANDIDATE_PAIRS_FILE" 2>/dev/null
  else
    awk '{print $0"\t"$0}' "$CANDIDATE_TRANSCRIPTS_FILE" > "$CANDIDATE_PAIRS_FILE" 2>/dev/null
  fi

  $PYTHON_BIN - "$CANDIDATE_PAIRS_FILE" "$MAX_SESSIONS" <<'PYEOF' > "$SORTED_TRANSCRIPTS_FILE" 2>/dev/null
import sys, os
try:
    sys.stdout.reconfigure(newline='\n', encoding='utf-8')
except (AttributeError, ValueError):
    pass

list_path, max_n = sys.argv[1], int(sys.argv[2])
pairs = []
with open(list_path, encoding='utf-8') as f:
    for line in f:
        line = line.rstrip('\n').rstrip('\r')
        if not line:
            continue
        parts = line.split('\t', 1)
        original = parts[0]
        mixed = parts[1] if len(parts) > 1 else parts[0]
        pairs.append((original, mixed))

# Dedup pelo original, preservando a ultima ocorrencia (equivalente ao
# set() da versao anterior).
seen = {}
for original, mixed in pairs:
    seen[original] = mixed


def mtime_of(mixed_path, original_path):
    # Tenta a forma mista primeiro (a que o Python nativo do Windows
    # entende); cai para o original (identidade fora do Windows, ou quando
    # o lote nao converteu por algum motivo).
    for candidate in (mixed_path, original_path):
        try:
            stat = os.stat(candidate)
            return stat.st_mtime_ns, stat.st_size
        except OSError:
            pass
    return 0, None


# Reutilize o stat da ordenação. Evita wc, tr e stat para cada sessão no Git Bash.
items = [(path, *mtime_of(mixed, path)) for path, mixed in seen.items()]
for path, mtime, size in sorted(items, key=lambda item: item[1], reverse=True)[:max_n]:
    print(path if size is None else f"{path}\t{size}|{mtime}")
PYEOF
  SORT_RC=$?
  if [[ $SORT_RC -ne 0 || ! -s "$SORTED_TRANSCRIPTS_FILE" ]]; then
    tel_log_degraded "ordenacao por mtime falhou (rc=${SORT_RC}) - fallback sort -u | head"
    sort -u "$CANDIDATE_TRANSCRIPTS_FILE" | head -n "$MAX_SESSIONS" > "$SORTED_TRANSCRIPTS_FILE"
  fi
elif [[ -s "$CANDIDATE_TRANSCRIPTS_FILE" ]]; then
  # Sem nenhum interprete Python funcional: nao ha ordenacao por mtime
  # portavel (ver notas de convenção) — melhor esforço, processa os N
  # primeiros encontrados.
  sort -u "$CANDIDATE_TRANSCRIPTS_FILE" | head -n "$MAX_SESSIONS" > "$SORTED_TRANSCRIPTS_FILE"
else
  : > "$SORTED_TRANSCRIPTS_FILE"
fi
tel_log_timing "sort" "$((SECONDS - STAGE_T0))"

# ---------------------------------------------------------------------------
# Passo 2 — extrai turnos (cursor incremental) e marcadores de cada
# transcript candidato.
#
# Fase 4 (LBCO-1452): cache de varredura por sessao
# (~/.1flow/telemetry/scan-cache/<sessionId>.{sig,markers.ndjson}). Se a
# assinatura do transcript (tamanho + mtime + versao do coletor, ver
# tel_scan_signature em lib/common.sh) bate com a do cache E o NDJSON de
# marcadores em cache existe, a sessao e pulada por inteiro: nem
# extract-usage.sh nem o scan Python de marcadores (tel_extract_markers_all)
# sao chamados — a sessao nao mudou desde a rodada anterior. Qualquer duvida
# (assinatura vazia, cache ilegivel) conta como MISS: reprocessa como hoje,
# nunca perde dado por causa do cache (fail-open).
# ---------------------------------------------------------------------------
STAGE_T0=$SECONDS
CANDIDATE_SESSION_IDS_FILE="${WORK_DIR}/candidate_session_ids.txt"
: > "$CANDIDATE_SESSION_IDS_FILE"
NEW_MARKERS_NDJSON="${WORK_DIR}/candidate_markers.ndjson"
: > "$NEW_MARKERS_NDJSON"
EXTRACT_SCRIPT="${SCRIPT_DIR}/extract-usage.sh"
SESSIONS_TOTAL_COUNT=0
SESSIONS_SKIPPED_COUNT=0

if [[ -s "$SORTED_TRANSCRIPTS_FILE" ]]; then
  MISSING_TRANSCRIPTS_COUNT=0
  while IFS=$'\t' read -r transcript_path metadata; do
    # Strip defensivo de CR: o python.exe nativo do Windows traduz '\n' para
    # CRLF no stdout redirecionado mesmo dentro do Git Bash (mesmo com o
    # sys.stdout.reconfigure acima, em interpretes < 3.7 sem suporte a
    # reconfigure). Sem isto, "[[ -f ]]" falha para TODAS as sessoes porque
    # o caminho nunca bate com um arquivo real — a causa raiz original do
    # claims.json ficar vazio para sempre, sem nenhum erro no collector.log.
    transcript_path="${transcript_path%$'\r'}"
    [[ -z "$transcript_path" ]] && continue
    if [[ ! -f "$transcript_path" ]]; then
      MISSING_TRANSCRIPTS_COUNT=$((MISSING_TRANSCRIPTS_COUNT + 1))
      continue
    fi
    session_id="${transcript_path##*/}"
    session_id="${session_id%.jsonl}"
    printf '%s\n' "$session_id" >> "$CANDIDATE_SESSION_IDS_FILE"
    SESSIONS_TOTAL_COUNT=$((SESSIONS_TOTAL_COUNT + 1))

    cache_sig_file="${SCAN_CACHE_DIR}/${session_id}.sig"
    cache_markers_file="${SCAN_CACHE_DIR}/${session_id}.markers.ndjson"
    metadata="${metadata%$'\r'}"
    if [[ -n "$metadata" ]]; then
      current_sig="$metadata|$TEL_COLLECTOR_VERSION"
    else
      current_sig="$(tel_scan_signature "$transcript_path")"
    fi
    cached_sig=""
    if [[ -n "$current_sig" && -f "$cache_sig_file" ]]; then
      cached_sig=$(< "$cache_sig_file")
      cached_sig="${cached_sig%$'\r'}"
    fi

    if [[ -n "$current_sig" && -n "$cached_sig" && "$current_sig" == "$cached_sig" && -f "$cache_markers_file" && -s "$TURNS_DIR/$session_id.json" ]]; then
      # A maioria das sessões sem agente tem o cache de marcadores vazio.
      if [[ -s "$cache_markers_file" ]]; then
        cat "$cache_markers_file" >> "$NEW_MARKERS_NDJSON" || exit 0
      fi
      SESSIONS_SKIPPED_COUNT=$((SESSIONS_SKIPPED_COUNT + 1))
      continue
    fi

    # MISS: fluxo de extracao normal (identico ao existente antes da Fase 4),
    # com --storage-dir repassado (Fase 2).
    session_storage_dir="$(tel_storage_dir_of_transcript "$transcript_path")"
    EXTRACT_OK=0
    if [[ -x "$EXTRACT_SCRIPT" || ( "$METRICS_MODE" == sqlite && -f "$EXTRACT_SCRIPT" ) ]]; then
      if TEL_EXTRACT_STRICT=1 bash "$EXTRACT_SCRIPT" --session-id "$session_id" --transcript-path "$transcript_path" --storage-dir "$session_storage_dir"; then
        EXTRACT_OK=1
      else
        tel_log_degraded "extract-usage.sh falhou para sessao ${session_id}"
      fi
    fi

    SESSION_MARKERS_FILE="${WORK_DIR}/markers_${session_id}.ndjson"
    : > "$SESSION_MARKERS_FILE"
    tel_extract_markers_all "$transcript_path" "$session_id" >> "$SESSION_MARKERS_FILE" 2>/dev/null || EXTRACT_OK=0
    cat "$SESSION_MARKERS_FILE" >> "$NEW_MARKERS_NDJSON" 2>/dev/null

    # So grava o cache em caso de sucesso de extract-usage.sh e com
    # assinatura valida — uma falha aqui deixa a sessao sem cache (ou com o
    # cache antigo, se ja existia), forcando reprocessamento na proxima
    # rodada em vez de persistir um estado potencialmente inconsistente.
    if [[ "$EXTRACT_OK" == "1" && -n "$current_sig" ]]; then
      if cp "$SESSION_MARKERS_FILE" "${cache_markers_file}.tmp.$$" 2>/dev/null; then
        if mv -f "${cache_markers_file}.tmp.$$" "$cache_markers_file" 2>/dev/null; then
          tel_atomic_write "$cache_sig_file" "$current_sig"
        else
          rm -f "${cache_markers_file}.tmp.$$" 2>/dev/null
        fi
      fi
    fi
  done < "$SORTED_TRANSCRIPTS_FILE"
  if [[ $MISSING_TRANSCRIPTS_COUNT -gt 0 ]]; then
    tel_log_degraded "${MISSING_TRANSCRIPTS_COUNT} transcript(s) candidato(s) inexistente(s) apos ordenacao"
  fi
fi
tel_log_timing "extract" "$((SECONDS - STAGE_T0))" "sessions=${SESSIONS_TOTAL_COUNT}" "skipped=${SESSIONS_SKIPPED_COUNT}"

# ---------------------------------------------------------------------------
# Passo 3 — ledger de posse: reivindica turnos/marcadores NOVOS das sessoes
# candidatas para o repo+branch atuais (claims.jq).
# ---------------------------------------------------------------------------
STAGE_T0=$SECONDS
# Recebe IDs de sessão pela entrada padrão. Limite o tamanho do lote
# para reduzir processos no Git Bash sem exceder o limite do Windows.
collect_turns() {
  local session_id tf count=0
  local -a files
  while IFS= read -r session_id; do
    [[ -n "$session_id" ]] || continue
    if [[ "$session_id" == "*" ]]; then
      # Compatibilidade com registros anteriores ao sessionId no ledger.
      for tf in "$TURNS_DIR"/*.json; do
        [[ ! -f "$tf" ]] || cat "$tf" || return 1
      done
      return 0
    fi
    tf="$TURNS_DIR/$session_id.json"
    [[ -f "$tf" ]] || continue
    files[count]="$tf"
    count=$((count + 1))
    if [[ "$count" == 32 ]]; then
      cat "${files[@]}" || return 1
      files=()
      count=0
    fi
  done
  [[ "$count" == 0 ]] || cat "${files[@]}"
}
CANDIDATE_TURNS_NDJSON="${WORK_DIR}/candidate_turns.ndjson"
if ! collect_turns < "$CANDIDATE_SESSION_IDS_FILE" > "$CANDIDATE_TURNS_NDJSON"; then
  tel_log_degraded "leitura incompleta dos turnos, coleta adiada"
  exit 0
fi
LEDGER_FILE="$(tel_home)/claims.json"
PREV_LEDGER_FILE="$LEDGER_FILE"
if [[ ! -e "$LEDGER_FILE" ]]; then
  PREV_LEDGER_FILE="$WORK_DIR/empty-ledger.json"
  printf '{"watermark":null,"turns":{},"markers":{}}' > "$PREV_LEDGER_FILE"
fi

# Passe arquivos diretamente ao jq. O tamanho do ledger não pode depender
# do limite de argumentos do SO nem de cópias de strings do Bash.
LEDGER_TMP=$(mktemp "$(tel_home)/.claims.XXXXXX") || exit 0
NOW_ISO="$(tel_now_iso)"
if ! jq -ne \
  --slurpfile prevLedger "$PREV_LEDGER_FILE" \
  --slurpfile turnsSessions "$CANDIDATE_TURNS_NDJSON" \
  --slurpfile markerLines "$NEW_MARKERS_NDJSON" \
  --arg repo "$REPO_NAME" \
  --arg remoteHash "$REMOTE_HASH" \
  --arg branch "$BRANCH" \
  --arg branchSlug "$SLUG" \
  --arg jiraKey "$JIRA_KEY" \
  --arg now "$NOW_ISO" \
  --argjson branchStartMs "$BRANCH_START_MS" \
  -f "${SCRIPT_DIR}/claims.jq" > "$LEDGER_TMP" 2>>"$(tel_home)/collector.log"; then
  tel_log_degraded "falha ao calcular atribuições; claims.json e métricas preservados. Consulte collector.log"
  exit 0
fi

# Uma leitura do ledger para contadores e sessões da branch. Em instalações
# antigas, claims sem sessionId exigem o caminho compatível de varredura total.
if ! jq -r --arg b "$BRANCH" --arg r "$REPO_NAME" --arg rh "$REMOTE_HASH" '
  [.turns[]? | select(.branch == $b and
    (if (.remoteHash // "") == "" then .repo == $r else .remoteHash == $rh end))] as $ours
  | ([ (._meta.vetoedTurnRequestIds | length), (._meta.vetoedMarkerKeys | length), ($ours | length) ] | @tsv),
    (if any($ours[]; (.sessionId // "" | test("^[a-zA-Z0-9._-]+$") | not))
     then "*" else ([$ours[].sessionId] | unique[]) end)
' "$LEDGER_TMP" > "$WORK_DIR/branch-claims" 2>>"$(tel_home)/collector.log"; then
  tel_log_degraded "falha ao ler atribuições; coleta adiada"
  exit 0
fi
if ! cmp -s "$LEDGER_TMP" "$LEDGER_FILE"; then
  if [[ "$(tel_current_branch)" != "$BRANCH" ]]; then
    tel_log_degraded "branch alterada durante a coleta, atribuições preservadas"
    exit 0
  fi
  mv -f "$LEDGER_TMP" "$LEDGER_FILE" || { tel_log_degraded "falha ao atualizar claims.json"; exit 0; }
  LEDGER_TMP=""
fi
tel_log_timing "claims" "$((SECONDS - STAGE_T0))"

# Passo 4 — leia apenas as sessões pertinentes, inclusive as que saíram
# da janela dos N transcripts candidatos.
ALL_TURNS_NDJSON="$WORK_DIR/all_turns.ndjson"
{
  IFS=$'\t' read -r VETOED_TURNS_COUNT VETOED_MARKERS_COUNT CLAIMED_FOR_BRANCH || exit 0
  collect_turns || { tel_log_degraded "leitura incompleta dos turnos da branch"; exit 0; }
} < "$WORK_DIR/branch-claims" > "$ALL_TURNS_NDJSON"

# ---------------------------------------------------------------------------
# Estatísticas de diff (melhor esforço — nunca bloqueante).
#
# Duas janelas distintas e deliberadamente diferentes (ver ADR-0010):
#   DIFF_STATS        merge-base..HEAD — o diff LÍQUIDO da branch, atribuído a
#                     totals do topo do arquivo.
#   STAGED_DIFF_STATS git diff --cached — exatamente o que está prestes a virar
#                     commit, atribuído ao NOVO bloco incremental desta rodada.
# A soma dos blocos e o líquido não batem por construção: um arquivo alterado
# em três commits conta uma vez no líquido e três vezes na soma.
# ---------------------------------------------------------------------------
tel_shortstat_to_json() {
  local shortstat="$1"
  local files added removed
  [[ -z "$shortstat" ]] && { printf '{}'; return 0; }
  files=0 added=0 removed=0
  [[ "$shortstat" =~ ([0-9]+)[[:space:]]file ]] && files="${BASH_REMATCH[1]}"
  [[ "$shortstat" =~ ([0-9]+)[[:space:]]insertion ]] && added="${BASH_REMATCH[1]}"
  [[ "$shortstat" =~ ([0-9]+)[[:space:]]deletion ]] && removed="${BASH_REMATCH[1]}"
  printf '{"filesTouched":%s,"linesAdded":%s,"linesRemoved":%s}' "$files" "$added" "$removed"
}

DIFF_STATS='{}'
if [[ -n "$MERGE_BASE" ]]; then
  DIFF_STATS=$(tel_shortstat_to_json "$(LC_ALL=C git diff --shortstat "${MERGE_BASE}..HEAD" -- . ':(exclude).1flow/metrics/**'  2>/dev/null || printf '')")
fi

STAGED_DIFF_STATS=$(tel_shortstat_to_json "$(LC_ALL=C git diff "${DIFF_REFS[@]}" --shortstat -- . ':(exclude).1flow/metrics/**' 2>/dev/null || printf '')")
[[ -z "$STAGED_DIFF_STATS" ]] && STAGED_DIFF_STATS='{}'

# ---------------------------------------------------------------------------
# Proveniência de código assistido por IA (marcador AIP, ver lib/common.sh) —
# varre o MESMO diff staged acima em busca de "AIP-<id> | generated by
# <modelo>" em linhas adicionadas. Nunca cria arquivo próprio: o resultado é
# mesclado dentro do artefato ja existente .1flow/metrics/<branch-slug>.json
# (bloco atual + lista agregada em codeContributions), por aggregate.jq.
# ---------------------------------------------------------------------------
AI_PROVENANCE_NDJSON="${WORK_DIR}/ai_provenance.ndjson"
: > "$AI_PROVENANCE_NDJSON"
if ! tel_scan_ai_provenance_markers "${DIFF_REFS[@]}" > "$AI_PROVENANCE_NDJSON" 2>>"$(tel_home)/collector.log"; then
  tel_log_degraded "falha ao ler marcadores AIP; verifique collector.log"
  exit 0
fi

IDENTITY_JSON=$(jq -n --arg h "$USER_HASH" --arg d "$USER_DOMAIN" '
  { userHash: ($h | if . == "" then null else . end), userDomain: ($d | if . == "" then null else . end), hostType: "vscode" }
')
SCOPE_JSON=$(jq -n --arg repo "$REPO_NAME" --arg remote "$REMOTE_HASH" --arg branch "$BRANCH" --arg jira "$JIRA_KEY" --arg feature "$FEATURE_KEY" --arg featureSource "$FEATURE_KEY_SOURCE" --arg commit "$BASE_COMMIT" --arg headCommit "$HEAD_COMMIT" --argjson branchStartMs "$BRANCH_START_MS" --arg branchStartSource "$BRANCH_START_SOURCE" '
  { repository: $repo,
    remoteHash: ($remote | if . == "" then null else . end),
    branch: $branch,
    jiraKey: ($jira | if . == "" then null else . end),
    featureKey: ($feature | if . == "" then null else . end),
    featureKeySource: ($featureSource | if . == "" then "none" else . end),
    baseCommit: ($commit | if . == "" then null else . end),
    headCommit: ($headCommit | if . == "" then null else . end),
    branchStartMs: $branchStartMs,
    branchStartSource: ($branchStartSource | if . == "" then "none" else . end) }
')

COMPLETENESS="full"
DEGRADED_REASONS='[]'
if [[ "$CLAIMED_FOR_BRANCH" -eq 0 ]]; then
  COMPLETENESS="partial"
  DEGRADED_REASONS='["nenhum turno reivindicado ainda para esta branch (bootstrap do ledger ou nenhuma sessao de chat local nesta maquina)"]'
fi

# Fase 4 (fidelidade/rastreabilidade): scope.featureKey vazio deixa de ser
# silencioso — o motivo (scope.featureKeySource) tambem aparece aqui, em
# texto, para quem le apenas quality.degradedReasons. Nunca deriva/inventa
# o featureKey a partir de outra fonte.
if [[ -z "$FEATURE_KEY" && "$FEATURE_KEY_SOURCE" != "resolved" ]]; then
  DEGRADED_REASONS=$(printf '%s' "$DEGRADED_REASONS" | jq --arg src "$FEATURE_KEY_SOURCE" '. + ["scope.featureKey vazio (motivo: " + $src + ") — ver scope.featureKeySource"]' 2>/dev/null || printf '%s' "$DEGRADED_REASONS")
fi

STAGE_T0=$SECONDS
FRAMEWORK_VERSION="$(tel_framework_version "$REPO_ROOT")"
NEW_METRICS_FILE="$WORK_DIR/new_metrics.json"
if ! jq -nS \
  --argjson hasPrevious "$HAS_PREVIOUS" \
  --slurpfile prev "$PREV_METRICS_FILE" \
  --slurpfile turnsSessions "$ALL_TURNS_NDJSON" \
  --slurpfile ledger "$LEDGER_FILE" \
  --slurpfile markerLines "$NEW_MARKERS_NDJSON" \
  --slurpfile aiProvenanceMarkers "$AI_PROVENANCE_NDJSON" \
  --argjson identity "$IDENTITY_JSON" \
  --argjson scope "$SCOPE_JSON" \
  --argjson diffStats "$DIFF_STATS" \
  --argjson stagedDiffStats "$STAGED_DIFF_STATS" \
  --arg generatedAt "$(tel_now_iso)" \
  --arg completeness "$COMPLETENESS" \
  --argjson degradedReasons "$DEGRADED_REASONS" \
  --arg branch "$BRANCH" \
  --arg branchSlug "$SLUG" \
  --arg jiraKey "$JIRA_KEY" \
  --arg repo "$REPO_NAME" \
  --arg remoteHash "$REMOTE_HASH" \
  --arg collectorVersion "$TEL_COLLECTOR_VERSION" \
  --arg frameworkVersion "$FRAMEWORK_VERSION" \
  --arg headCommit "$HEAD_COMMIT" \
  --argjson vetoedTurns "$VETOED_TURNS_COUNT" \
  --argjson vetoedMarkers "$VETOED_MARKERS_COUNT" \
  -f "${SCRIPT_DIR}/aggregate.jq" > "$NEW_METRICS_FILE" 2>>"$(tel_home)/collector.log"; then
  tel_log_degraded "histórico preservado; verifique JSON, schema e scope.branch de $METRICS_FILE em collector.log"
  exit 0
fi
tel_log_timing "aggregate" "$((SECONDS - STAGE_T0))"

# jq usa empty quando o conteúdo útil continua igual.
if [[ ! -s "$NEW_METRICS_FILE" ]]; then
  [[ "$METRICS_MODE" != sqlite ]] || touch "$WORKER_DONE"
  exit 0
fi
if [[ "$(tel_metrics_is_empty "$NEW_METRICS_FILE")" != false ]]; then
  tel_log_degraded "agregacao vazia para ${SLUG} — arquivo preservado" quiet
  [[ "$METRICS_MODE" != sqlite ]] || touch "$WORKER_DONE"
  exit 0
fi

if tel_publish_metrics "$NEW_METRICS_FILE"; then
  [[ "$METRICS_MODE" != sqlite ]] || touch "$WORKER_DONE"
else
  tel_log_degraded "métricas não publicadas nesta rodada"
fi
exit 0
