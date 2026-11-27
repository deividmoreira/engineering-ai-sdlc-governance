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
#   4. aggregate.jq: filtra TODOS os turns/*.json locais pelo ledger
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
#   aggregate.sh
#
# Environment variables:
#   SKIP_USAGE_TELEMETRY - "true" para desabilitar (default: unset)
#   USAGE_TELEMETRY_MAX_SESSIONS - teto de transcripts processados por
#     rodada, mais recentes primeiro (default: 50)

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh" 2>/dev/null || exit 0

tel_enabled || exit 0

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

REPO_ROOT=$(git rev-parse --show-toplevel 2>/dev/null || printf '')
[[ -z "$REPO_ROOT" ]] && exit 0
cd "$REPO_ROOT" || exit 0

BRANCH=$(tel_current_branch)
[[ -z "$BRANCH" ]] && exit 0
REPO_NAME=$(tel_repo_name)
REMOTE_HASH=$(tel_remote_hash)
SLUG=$(tel_branch_slug "$BRANCH")
JIRA_KEY=$(tel_jira_key "$BRANCH")
FEATURE_KEY=$(tel_task_feature_key "$BRANCH")
FEATURE_KEY_SOURCE=$(tel_task_feature_key_reason "$BRANCH")
BASE_COMMIT=$(tel_base_commit)
USER_HASH=$(tel_user_hash)
USER_DOMAIN=$(tel_user_domain)

METRICS_DIR="$(tel_metrics_dir "$REPO_ROOT")"
mkdir -p "$METRICS_DIR" 2>/dev/null || { tel_log_degraded "nao foi possivel criar $METRICS_DIR"; exit 0; }
METRICS_FILE="$(tel_metrics_file "$BRANCH" "$REPO_ROOT")"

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

WORK_DIR=$(mktemp -d 2>/dev/null || printf '/tmp/tel-agg-%s' "$$")
mkdir -p "$WORK_DIR" 2>/dev/null || exit 0
# Combina a limpeza do WORK_DIR com o registro do tempo TOTAL desta rodada
# (Fase 1, LBCO-1452) em um unico trap EXIT — bash mantem apenas o ULTIMO
# trap registrado para um dado sinal, entao os dois efeitos precisam viver
# na mesma chamada de trap.
trap '
  tel_log_timing "total" "$((SECONDS - TOTAL_START))" 2>/dev/null || true
  rm -rf "$WORK_DIR"
' EXIT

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
  tel_log_degraded "nenhum workspaceStorage resolvido para este repositorio nesta rodada"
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
            if candidate and os.path.exists(candidate):
                return os.path.getmtime(candidate)
        except OSError:
            pass
    return 0


items = sorted(seen.items(), key=lambda kv: mtime_of(kv[1], kv[0]), reverse=True)
for original, _mixed in items[:max_n]:
    print(original)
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
  while IFS= read -r transcript_path; do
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
    session_id=$(basename "$transcript_path" .jsonl)
    printf '%s\n' "$session_id" >> "$CANDIDATE_SESSION_IDS_FILE"
    SESSIONS_TOTAL_COUNT=$((SESSIONS_TOTAL_COUNT + 1))

    # Diretorio "workspaceStorage/<hash>" desta sessao (Fase 2, LBCO-1452) —
    # derivacao puramente textual, sem I/O (tel_storage_dir_of_transcript).
    # Repassado a extract-usage.sh (e, por ele, a resolve-model-limits.sh)
    # para eliminar o "find" recursivo em TODO o workspaceStorage da maquina.
    session_storage_dir="$(tel_storage_dir_of_transcript "$transcript_path")"

    cache_sig_file="${SCAN_CACHE_DIR}/${session_id}.sig"
    cache_markers_file="${SCAN_CACHE_DIR}/${session_id}.markers.ndjson"
    current_sig="$(tel_scan_signature "$transcript_path")"
    cached_sig=""
    if [[ -n "$current_sig" && -f "$cache_sig_file" ]]; then
      if declare -f onef_sanitize_string &>/dev/null; then
        cached_sig="$(onef_sanitize_string "$(cat "$cache_sig_file" 2>/dev/null)")"
      else
        cached_sig="$(cat "$cache_sig_file" 2>/dev/null)"
      fi
    fi

    if [[ -n "$current_sig" && -n "$cached_sig" && "$current_sig" == "$cached_sig" && -f "$cache_markers_file" ]]; then
      # HIT: sessao identica a ultima rodada em que foi vista — reaproveita
      # os marcadores ja extraidos, sem abrir nenhum processo novo.
      cat "$cache_markers_file" >> "$NEW_MARKERS_NDJSON" 2>/dev/null
      SESSIONS_SKIPPED_COUNT=$((SESSIONS_SKIPPED_COUNT + 1))
      continue
    fi

    # MISS: fluxo de extracao normal (identico ao existente antes da Fase 4),
    # com --storage-dir repassado (Fase 2).
    EXTRACT_OK=0
    if [[ -x "$EXTRACT_SCRIPT" ]]; then
      if "$EXTRACT_SCRIPT" --session-id "$session_id" --transcript-path "$transcript_path" --storage-dir "$session_storage_dir"; then
        EXTRACT_OK=1
      else
        tel_log_degraded "extract-usage.sh falhou para sessao ${session_id}"
      fi
    fi

    SESSION_MARKERS_FILE="${WORK_DIR}/markers_${session_id}.ndjson"
    : > "$SESSION_MARKERS_FILE"
    tel_extract_markers_all "$transcript_path" "$session_id" >> "$SESSION_MARKERS_FILE" 2>/dev/null || true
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
CANDIDATE_TURNS_NDJSON="${WORK_DIR}/candidate_turns.ndjson"
: > "$CANDIDATE_TURNS_NDJSON"
if [[ -s "$CANDIDATE_SESSION_IDS_FILE" ]]; then
  while IFS= read -r session_id; do
    [[ -z "$session_id" ]] && continue
    tf="${TURNS_DIR}/${session_id}.json"
    [[ -f "$tf" ]] && cat "$tf" >> "$CANDIDATE_TURNS_NDJSON" 2>/dev/null
  done < "$CANDIDATE_SESSION_IDS_FILE"
fi
CANDIDATE_TURNS_SESSIONS_FILE="${WORK_DIR}/candidate_turns_sessions.json"
if [[ -s "$CANDIDATE_TURNS_NDJSON" ]]; then
  jq -s '.' "$CANDIDATE_TURNS_NDJSON" > "$CANDIDATE_TURNS_SESSIONS_FILE" 2>/dev/null || echo '[]' > "$CANDIDATE_TURNS_SESSIONS_FILE"
else
  echo '[]' > "$CANDIDATE_TURNS_SESSIONS_FILE"
fi

LEDGER_FILE="$(tel_home)/claims.json"
# PREV_LEDGER_FILE materializa o conteudo do ledger (ou "null") em um
# arquivo de trabalho para ser lido via --slurpfile abaixo, nunca via
# --argjson. O ledger cresce sem teto (acumula posse de turnos/marcadores
# de toda branch/repo ja processados nesta maquina) e passa-lo como
# argumento literal de linha de comando eventualmente estoura o limite do
# SO — bem menor no Windows (CreateProcess, ~32KB) do que em Linux/macOS
# (ARG_MAX, tipicamente na casa de MB) — ver ADR-0012.
PREV_LEDGER_FILE="${WORK_DIR}/prev_ledger.json"
printf 'null' > "$PREV_LEDGER_FILE"
if [[ -f "$LEDGER_FILE" ]]; then
  if jq empty "$LEDGER_FILE" 2>/dev/null; then
    cp "$LEDGER_FILE" "$PREV_LEDGER_FILE" 2>/dev/null || cat "$LEDGER_FILE" > "$PREV_LEDGER_FILE"
  else
    tel_log_degraded "ledger de posse invalido: $LEDGER_FILE — sera recriado"
  fi
fi

NOW_ISO="$(tel_now_iso)"
UPDATED_LEDGER=$(jq -n \
  --slurpfile prevLedger "$PREV_LEDGER_FILE" \
  --slurpfile turnsSessions "$CANDIDATE_TURNS_SESSIONS_FILE" \
  --slurpfile markerLines "$NEW_MARKERS_NDJSON" \
  --arg repo "$REPO_NAME" \
  --arg remoteHash "$REMOTE_HASH" \
  --arg branch "$BRANCH" \
  --arg branchSlug "$SLUG" \
  --arg jiraKey "$JIRA_KEY" \
  --arg now "$NOW_ISO" \
  --argjson branchStartMs "$BRANCH_START_MS" \
  -f "${SCRIPT_DIR}/claims.jq" 2>>"$(tel_home)/collector.log")

# UPDATED_LEDGER_FILE e a contraparte de PREV_LEDGER_FILE para a chamada
# seguinte (aggregate.jq, mais abaixo) — mesmo motivo: nunca repassar o
# ledger via --argjson.
UPDATED_LEDGER_FILE="${WORK_DIR}/updated_ledger.json"
if [[ -z "$UPDATED_LEDGER" ]]; then
  tel_log_degraded "claims.jq nao produziu saida — ledger preservado sem alteracoes"
  UPDATED_LEDGER="$(cat "$PREV_LEDGER_FILE" 2>/dev/null || printf 'null')"
  [[ "$UPDATED_LEDGER" == "null" ]] && UPDATED_LEDGER='{"watermark":null,"turns":{},"markers":{}}'
  printf '%s' "$UPDATED_LEDGER" > "$UPDATED_LEDGER_FILE"
else
  printf '%s' "$UPDATED_LEDGER" > "$UPDATED_LEDGER_FILE"
  tel_atomic_write "$LEDGER_FILE" "$UPDATED_LEDGER"
fi

# Contagem de veto DESTA RODADA (ADR-0009) — puramente informativa, lida do
# _meta transiente do ledger imediatamente apos esta mesma invocacao de
# claims.jq (ver comentario da secao 6 daquele arquivo).
VETOED_TURNS_COUNT=$(printf '%s' "$UPDATED_LEDGER" | jq '(._meta.vetoedTurnRequestIds // []) | length' 2>/dev/null || echo 0)
VETOED_MARKERS_COUNT=$(printf '%s' "$UPDATED_LEDGER" | jq '(._meta.vetoedMarkerKeys // []) | length' 2>/dev/null || echo 0)
[[ -z "$VETOED_TURNS_COUNT" ]] && VETOED_TURNS_COUNT=0
[[ -z "$VETOED_MARKERS_COUNT" ]] && VETOED_MARKERS_COUNT=0
tel_log_timing "claims" "$((SECONDS - STAGE_T0))"

# ---------------------------------------------------------------------------
# Passo 4 — junta TODOS os turns/*.json locais (nao apenas os candidatos
# desta rodada — sessoes reivindicadas em rodadas anteriores continuam
# persistidas em disco e precisam ser recontadas) para o aggregate.jq
# filtrar via ledger.
# ---------------------------------------------------------------------------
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
  files=$(printf '%s' "$shortstat" | grep -oE '[0-9]+ file' | grep -oE '[0-9]+' || echo 0)
  added=$(printf '%s' "$shortstat" | grep -oE '[0-9]+ insertion' | grep -oE '[0-9]+' || echo 0)
  removed=$(printf '%s' "$shortstat" | grep -oE '[0-9]+ deletion' | grep -oE '[0-9]+' || echo 0)
  [[ -z "$files" ]] && files=0
  [[ -z "$added" ]] && added=0
  [[ -z "$removed" ]] && removed=0
  printf '{"filesTouched":%s,"linesAdded":%s,"linesRemoved":%s}' "$files" "$added" "$removed"
}

DIFF_STATS='{}'
if [[ -n "$MERGE_BASE" ]]; then
  DIFF_STATS=$(tel_shortstat_to_json "$(git diff --shortstat "${MERGE_BASE}..HEAD" 2>/dev/null || printf '')")
fi

STAGED_DIFF_STATS=$(tel_shortstat_to_json "$(git diff --cached --shortstat 2>/dev/null || printf '')")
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
tel_scan_ai_provenance_markers >> "$AI_PROVENANCE_NDJSON" 2>>"$(tel_home)/collector.log" || true

# ---------------------------------------------------------------------------
# Carrega métricas já commitadas (se existirem) e monta identidade/escopo
# ---------------------------------------------------------------------------
# Lê via tel_read_json_file (sanitiza BOM/CR) antes de validar com jq — um
# BOM residual (gravado antes da normalização, ou por instalação desatualizada
# em Windows) nunca deve fazer este bloco recriar o arquivo do zero e
# descartar o histórico incremental de blocks[] (ver docs/adr/0011-...).
PREV_METRICS="null"
if [[ -f "$METRICS_FILE" ]]; then
  PREV_METRICS_RAW="$(tel_read_json_file "$METRICS_FILE")"
  if printf '%s' "$PREV_METRICS_RAW" | jq empty 2>/dev/null; then
    PREV_METRICS="$PREV_METRICS_RAW"
  else
    tel_log_degraded "arquivo de metricas existente invalido: $METRICS_FILE — sera recriado"
  fi
fi
# Materializado em arquivo para --slurpfile (nunca --argjson) — mesmo
# motivo do ledger acima: métricas já commitadas também crescem a cada
# commit (blocks[] incrementais, ver ADR-0010) e não devem depender do
# limite de linha de comando do SO.
PREV_METRICS_FILE="${WORK_DIR}/prev_metrics.json"
printf '%s' "$PREV_METRICS" > "$PREV_METRICS_FILE"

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

CLAIMED_FOR_BRANCH=$(printf '%s' "$UPDATED_LEDGER" | jq --arg b "$BRANCH" --arg r "$REPO_NAME" --arg rh "$REMOTE_HASH" '
  [.turns[]? | select(.branch == $b and (((($rh) != "") and .remoteHash == $rh) or ((($rh) == "") and .repo == $r)))] | length
' 2>/dev/null || echo 0)
[[ -z "$CLAIMED_FOR_BRANCH" ]] && CLAIMED_FOR_BRANCH=0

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
NEW_METRICS=$(jq -n \
  --slurpfile prev "$PREV_METRICS_FILE" \
  --slurpfile turnsSessions "$ALL_TURNS_SESSIONS_FILE" \
  --slurpfile ledger "$UPDATED_LEDGER_FILE" \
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
  -f "${SCRIPT_DIR}/aggregate.jq" 2>>"$(tel_home)/collector.log")
tel_log_timing "aggregate" "$((SECONDS - STAGE_T0))"

if [[ -z "$NEW_METRICS" ]]; then
  tel_log_degraded "aggregate.jq nao produziu saida para ${SLUG}"
  exit 0
fi

# ---------------------------------------------------------------------------
# Guarda anti-arquivo-vazio e anti-regressão
#
# Nunca cria nem sobrescreve o arquivo de métricas com uma agregação
# integralmente vazia (nenhuma sessão/turno/agente/ferramenta/evento de hook
# casou com a branch atual) — evita commitar um JSON zerado. Também nunca
# regride um arquivo já commitado com dados para um estado zerado.
# ---------------------------------------------------------------------------
IS_EMPTY=$(printf '%s' "$NEW_METRICS" > "${WORK_DIR}/new_metrics.json" && tel_metrics_is_empty "${WORK_DIR}/new_metrics.json")

if [[ "$IS_EMPTY" == "true" ]]; then
  if [[ ! -f "$METRICS_FILE" ]]; then
    tel_log_degraded "agregacao vazia para ${SLUG} — arquivo nao criado (nenhum dado local casou com a branch atual)"
    exit 0
  fi
  tel_log_degraded "agregacao vazia para ${SLUG} — arquivo existente preservado sem alteracoes"
  exit 0
fi

# ALTO-01 (hardening): PREV_TOTAL_TOKENS/NEW_TOTAL_TOKENS vem de um JSON que
# pode ter sido versionado e distribuido via pull/merge (o arquivo de
# metricas commitado). Nunca submeter um valor de origem externa a uma
# avaliacao aritmetica do bash ([[ ... -gt ... ]]) sem antes validar que e um
# inteiro puro — bash expande `$(...)` durante avaliacao aritmetica, o que
# permite execucao de comando arbitrario via um payload como
# "1 -o -x $(touch /tmp/pwned)" em totals.totalTokens. Guarda estrita antes
# de qualquer uso em contexto aritmetico.
PREV_TOTAL_TOKENS=$(printf '%s' "$PREV_METRICS" | jq -r '.totals.totalTokens // 0 | if type == "number" then . else 0 end' 2>/dev/null || echo 0)
NEW_TOTAL_TOKENS=$(printf '%s' "$NEW_METRICS" | jq -r '.totals.totalTokens // 0 | if type == "number" then . else 0 end' 2>/dev/null || echo 0)
[[ "$PREV_TOTAL_TOKENS" =~ ^[0-9]+$ ]] || PREV_TOTAL_TOKENS=0
[[ "$NEW_TOTAL_TOKENS" =~ ^[0-9]+$ ]] || NEW_TOTAL_TOKENS=0
if [[ "$PREV_TOTAL_TOKENS" -gt 0 && "$NEW_TOTAL_TOKENS" -eq 0 ]]; then
  tel_log_degraded "agregacao para ${SLUG} regrediria totals.totalTokens de ${PREV_TOTAL_TOKENS} para 0 — escrita abortada"
  exit 0
fi

# Ordena chaves para saída determinística (minimiza diff/conflito de merge).
SORTED_METRICS=$(printf '%s' "$NEW_METRICS" | jq -S '.' 2>/dev/null || printf '%s' "$NEW_METRICS")

tel_atomic_write "$METRICS_FILE" "${SORTED_METRICS}
"

exit 0
