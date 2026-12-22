#!/bin/bash
# 1Flow Usage Telemetry — extract-usage.sh
#
# Wrapper de linha de comando para extract-usage.jq. Localiza o transcript da
# sessão (chatSessions/<sessionId>.jsonl), aplica apenas as linhas novas desde
# a última execução (cursor persistido) e materializa o resultado distilado em
# ~/.1flow/telemetry/turns/<sessionId>.json — SEM conteúdo de prompt/resposta.
#
# Invocado por aggregate.sh (rodado no pre-commit — sem depender de agent
# hooks do VS Code, que podem estar desabilitados por policy corporativa; ver
# adr/0002-telemetria-sem-agent-hooks.md) para cada sessão de chat
# encontrada nos workspaceStorage deste repositório (tel_workspace_storage_dirs
# em lib/common.sh). Pode também ser chamado manualmente para depuração.
#
# Sem `jq` disponível: a extração de tokens/modelo é desabilitada nesta
# máquina (não há um fallback seguro de reconstrução de delta log em shell
# puro) e a degradação é registrada.
#
# Uso:
#   extract-usage.sh --session-id <id> [--transcript-path <path>] [--storage-dir <dir>]
#
# --storage-dir (Fase 2, LBCO-1452): diretorio "workspaceStorage/<hash>" ja
# resolvido pelo chamador (aggregate.sh resolve isso uma unica vez no Passo
# 1) — repassado para localizar o transcript estrutural e os limites de
# modelo em O(1), sem o "find" recursivo em TODO o workspaceStorage da
# maquina (ver tel_find_workspace_file em lib/common.sh). Opcional: sem ele,
# e derivado do proprio --transcript-path; se nenhum dos dois resolver,
# tel_find_workspace_file cai no "find" legado (compatibilidade preservada
# para invocacao manual de depuracao).
#
# Environment variables:
#   SKIP_USAGE_TELEMETRY - "true" para desabilitar (default: unset)

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh" 2>/dev/null || exit 0

tel_enabled || exit 0

# O uso manual permanece fail-open. O agregador precisa distinguir uma
# extração incompleta para não confirmar a assinatura no cache.
EXTRACT_FAILURE=0
[[ "${TEL_EXTRACT_STRICT:-}" == 1 ]] && EXTRACT_FAILURE=1

SESSION_ID=""
TRANSCRIPT_PATH=""
STORAGE_DIR=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --session-id) SESSION_ID="${2:-}"; shift 2 ;;
    --transcript-path) TRANSCRIPT_PATH="${2:-}"; shift 2 ;;
    --storage-dir) STORAGE_DIR="${2:-}"; shift 2 ;;
    *) shift ;;
  esac
done

[[ -z "$SESSION_ID" ]] && exit "$EXTRACT_FAILURE"

if ! command -v jq &>/dev/null; then
  tel_log_degraded "jq ausente - extracao de tokens/modelo desabilitada para sessao ${SESSION_ID}"
  exit "$EXTRACT_FAILURE"
fi

# ---------------------------------------------------------------------------
# Localiza o arquivo fonte (chatSessions/<sessionId>.jsonl)
# ---------------------------------------------------------------------------
SOURCE_FILE=""
if [[ -n "$TRANSCRIPT_PATH" && -f "$TRANSCRIPT_PATH" ]]; then
  # Aceita transcript_path apenas se tiver o formato esperado (kind/v na 1a linha).
  if head -1 "$TRANSCRIPT_PATH" 2>/dev/null | jq -e 'has("kind") and has("v")' &>/dev/null; then
    SOURCE_FILE="$TRANSCRIPT_PATH"
  fi
fi

if [[ -z "$SOURCE_FILE" ]]; then
  SOURCE_FILE=$(tel_find_workspace_file "chatSessions/${SESSION_ID}.jsonl" "$STORAGE_DIR")
fi

if [[ -z "$SOURCE_FILE" || ! -f "$SOURCE_FILE" ]]; then
  tel_log_degraded "transcript chatSessions nao localizado para sessao ${SESSION_ID}"
  exit "$EXTRACT_FAILURE"
fi

# --storage-dir (Fase 2, LBCO-1452): quando ausente (invocacao manual), deriva
# do proprio SOURCE_FILE ja resolvido acima — pura manipulacao de string, sem
# I/O (tel_storage_dir_of_transcript, lib/common.sh). Vazio aqui apenas faz
# tel_find_workspace_file cair no "find" legado mais abaixo.
if [[ -z "$STORAGE_DIR" ]]; then
  STORAGE_DIR=$(tel_storage_dir_of_transcript "$SOURCE_FILE")
fi

# WORK_DIR: estado intermediario (estado anterior, limites de modelo,
# chamadas de subagente) materializado em arquivo para ser lido via
# --slurpfile pelo jq, nunca via --argjson — o estado acumulado cresce com
# o tamanho da sessao e eventualmente estoura o limite de linha de comando
# do SO, bem menor no Windows (CreateProcess, ~32KB) do que em Linux/macOS
# (ARG_MAX, tipicamente na casa de MB) — ver
# adr/0013-canonicalizacao-branch-marcador-e-estado-via-arquivo.md (emenda
# ADR-0012, mesmo raciocinio ja aplicado ao ledger em aggregate.sh).
WORK_DIR=$(mktemp -d 2>/dev/null || printf '/tmp/tel-extract-%s' "$$")
mkdir -p "$WORK_DIR" 2>/dev/null || exit "$EXTRACT_FAILURE"
trap 'rm -rf "$WORK_DIR"' EXIT

# ---------------------------------------------------------------------------
# Cursor incremental (evita reprocessar linhas já folded em execuções anteriores)
# ---------------------------------------------------------------------------
CURSORS_DIR="$(tel_home)/cursors"
mkdir -p "$CURSORS_DIR" 2>/dev/null || { tel_log_degraded "nao foi possivel criar $CURSORS_DIR"; exit "$EXTRACT_FAILURE"; }
CURSOR_FILE="${CURSORS_DIR}/${SESSION_ID}.state.json"

TURNS_DIR="$(tel_home)/turns"
mkdir -p "$TURNS_DIR" 2>/dev/null || { tel_log_degraded "nao foi possivel criar $TURNS_DIR"; exit "$EXTRACT_FAILURE"; }
TURNS_FILE="${TURNS_DIR}/${SESSION_ID}.json"

PREV_STATE_FILE="${WORK_DIR}/prev_state.json"
printf 'null' > "$PREV_STATE_FILE"
PREV_LINES=0

if [[ -f "$CURSOR_FILE" ]]; then
  if [[ -s "$TURNS_FILE" ]]; then
    PREV_LINES=$(jq -r '.linesProcessed // 0 | if type == "number" then . else 0 end' "$CURSOR_FILE" 2>/dev/null || echo 0)
    [[ -z "$PREV_LINES" ]] && PREV_LINES=0
    [[ "$PREV_LINES" =~ ^[0-9]+$ ]] || PREV_LINES=0
    jq -c 'del(.linesProcessed)' "$CURSOR_FILE" > "$PREV_STATE_FILE" 2>/dev/null || printf 'null' > "$PREV_STATE_FILE"
    [[ -s "$PREV_STATE_FILE" ]] || printf 'null' > "$PREV_STATE_FILE"
  else
    # Cursor existe mas turns/<sessionId>.json nao existe — a rodada anterior
    # avancou o cursor sem conseguir materializar os turnos (ex.: falha do
    # jq por linha de comando excedida no Windows, antes desta correcao) ou o
    # arquivo foi removido manualmente. Nunca confiar em um cursor orfao:
    # reprocessa a sessao INTEIRA (PREV_LINES=0/estado vazio) em vez de
    # perder essas linhas para sempre — ver
    # adr/0013-canonicalizacao-branch-marcador-e-estado-via-arquivo.md.
    tel_log_degraded "cursor sem turns/${SESSION_ID}.json - reprocessando sessao desde o inicio"
  fi
fi

TOTAL_LINES=$(wc -l < "$SOURCE_FILE" 2>/dev/null | tr -d '[:space:]' || echo 0)
[[ "$TOTAL_LINES" =~ ^[0-9]+$ ]] || TOTAL_LINES=0

if [[ "$TOTAL_LINES" -eq 0 ]]; then
  exit "$EXTRACT_FAILURE"
elif [[ "$TOTAL_LINES" -le "$PREV_LINES" && "${TEL_EXTRACT_STRICT:-}" == 1 ]]; then
  # A assinatura mudou, mas o número de linhas não cresceu: o editor
  # substituiu ou compactou o transcript. Recomece pelo snapshot atual.
  PREV_LINES=0
  printf 'null' > "$PREV_STATE_FILE"
elif [[ "$TOTAL_LINES" -le "$PREV_LINES" ]]; then
  # Nada novo desde a última execução — encerra sem trabalho adicional.
  exit 0
fi

# ---------------------------------------------------------------------------
# Transcript estrutural de subagentes (Fase 3, LBCO-1452: movido para DEPOIS
# do early-exit acima). SUBAGENT_STATE so e consumido na materializacao mais
# abaixo (TURNS_OUTPUT) — rodar extract-subagents.jq (jq -s, le o arquivo
# INTEIRO) sobre o transcript estrutural ANTES de saber se ha linha nova no
# transcript principal desperdicava um "jq -s" completo a cada commit, para
# toda sessao ja estacionada (nenhuma linha nova desde a rodada anterior).
# The Copilot extension stores structural subagent invocations in a separate
# transcript. Keep them as detected-but-unreconciled until they can be linked
# to a parent request by stable evidence; never infer ownership by timestamp.
# ---------------------------------------------------------------------------
STRUCTURAL_TRANSCRIPT_FILE=$(tel_find_workspace_file "GitHub.copilot-chat/transcripts/${SESSION_ID}.jsonl" "$STORAGE_DIR")
SUBAGENT_STATE_FILE="${WORK_DIR}/subagent_state.json"
printf '[]' > "$SUBAGENT_STATE_FILE"
if [[ -n "$STRUCTURAL_TRANSCRIPT_FILE" && -f "$STRUCTURAL_TRANSCRIPT_FILE" ]]; then
  jq -s -c -f "${SCRIPT_DIR}/extract-subagents.jq" "$STRUCTURAL_TRANSCRIPT_FILE" > "$SUBAGENT_STATE_FILE" 2>>"$(tel_home)/collector.log" \
    || printf '[]' > "$SUBAGENT_STATE_FILE"
  [[ -s "$SUBAGENT_STATE_FILE" ]] || printf '[]' > "$SUBAGENT_STATE_FILE"
fi

NEW_LINES_FILE="${WORK_DIR}/new_lines.ndjson"
tail -n "+$((PREV_LINES + 1))" "$SOURCE_FILE" > "$NEW_LINES_FILE" 2>/dev/null || {
  tel_log_degraded "falha ao ler linhas novas do transcript para sessao ${SESSION_ID}"
  exit "$EXTRACT_FAILURE"
}

NEW_STATE_FILE="$WORK_DIR/state.json"
jq -ne --slurpfile prevIn "$PREV_STATE_FILE" -f "${SCRIPT_DIR}/extract-usage.jq" -- "$NEW_LINES_FILE" > "$NEW_STATE_FILE" 2>>"$(tel_home)/collector.log"
JQ_EXIT=$?

if [[ $JQ_EXIT -ne 0 || ! -s "$NEW_STATE_FILE" ]]; then
  tel_log_degraded "extract-usage.jq falhou (exit ${JQ_EXIT}) para sessao ${SESSION_ID}"
  exit "$EXTRACT_FAILURE"
fi

# ---------------------------------------------------------------------------
# Materializa turns em ESTADO TERMINAL (completed/cancelled/error) em
# turns/<sessionId>.json. Turnos NAO-terminais (modelState.value 0=pending ou
# 4=streaming em andamento) NUNCA sao persistidos aqui — persistir um turno
# em andamento o congelaria com tokens/creditos parciais em commits[] (que e
# frozen em aggregate.jq), produzindo um numero permanentemente errado.
#
# Mapeamento de modelState.value (ver spike de fidelidade,
# /memories/session/telemetry-spike.md secao A, validado com transcripts
# reais): 1=completed (sucesso), 2=cancelled (cancelado pelo usuario antes
# do streaming concluir — tipicamente sem tokens/creditos), 3=error (o
# proprio modelo/extensao retornou result.errorDetails — PODE ter
# tokens/creditos reais consumidos antes de falhar, o caso mais relevante
# para nao perder custo). 0/4 permanecem nao-terminais e sao ignorados.
#
# claimAtMs: normalmente igual a modelStateCompletedAt, com fallback para
# responseTimestamp/timestamp caso um turno terminal (2 ou 3) chegue sem
# completedAt preenchido (defensivo — nos dados reais observados, tanto
# cancelled quanto error sempre tinham completedAt, mas o fallback evita
# perder o turno silenciosamente se isso mudar em versao futura do VS Code).
#
# Turnos NAO carregam mais branch neste arquivo (nao ha hook no instante do
# turno para carimbar isso com seguranca). A atribuicao de um turno a uma
# branch especifica e feita pelo ledger de posse em aggregate.sh/claims.jq,
# que reivindica cada requestId novo para a branch/repo vigentes no momento
# do commit (git pre-commit e a unica ocasiao em que sabemos com certeza em
# qual branch o desenvolvedor esta).
# ---------------------------------------------------------------------------
CURRENT_REPO="$(tel_repo_name)"
CURRENT_REMOTE_HASH="$(tel_remote_hash)"

RESOLVE_SCRIPT="${SCRIPT_DIR}/resolve-model-limits.sh"
MODEL_LIMITS_FILE="${WORK_DIR}/model_limits.json"
printf '{}' > "$MODEL_LIMITS_FILE"
if [[ -x "$RESOLVE_SCRIPT" ]]; then
  UNIQUE_MODEL_IDS=$(jq -r '[.requestsList[].modelId // empty] | unique | .[]' "$NEW_STATE_FILE" 2>/dev/null || true)
  if [[ -n "$UNIQUE_MODEL_IDS" ]]; then
    while IFS= read -r mid; do
      [[ -z "$mid" ]] && continue
      LIMIT_JSON=$("$RESOLVE_SCRIPT" --session-id "$SESSION_ID" --model-id "$mid" --storage-dir "$STORAGE_DIR" 2>>"$(tel_home)/collector.log" || echo "null")
      [[ -z "$LIMIT_JSON" || "$LIMIT_JSON" == "null" ]] && continue
      jq --arg mid "$mid" --argjson lim "$LIMIT_JSON" '. + {($mid): $lim}' "$MODEL_LIMITS_FILE" > "${MODEL_LIMITS_FILE}.tmp" 2>/dev/null \
        && mv "${MODEL_LIMITS_FILE}.tmp" "$MODEL_LIMITS_FILE"
    done <<< "$UNIQUE_MODEL_IDS"
  fi
fi

TURNS_TMP=$(mktemp "$TURNS_DIR/.turns.XXXXXX") || exit "$EXTRACT_FAILURE"
CURSOR_TMP=""
trap 'rm -rf "$WORK_DIR"; rm -f "$TURNS_TMP"; [[ -z "$CURSOR_TMP" ]] || rm -f "$CURSOR_TMP"' EXIT
if ! jq -e \
  --slurpfile limitsIn "$MODEL_LIMITS_FILE" \
  --slurpfile structuralSubagentCallsIn "$SUBAGENT_STATE_FILE" \
  --arg currentRepo "$CURRENT_REPO" \
  --arg currentRemoteHash "$CURRENT_REMOTE_HASH" \
  '
  ($limitsIn[0] // {}) as $limits
  | ($structuralSubagentCallsIn[0] // []) as $structuralSubagentCalls
  | . as $state
  | ($state.selectedModel.maxInputTokens // null) as $sessionWindowTokens
  | {
    sessionId: .sessionId,
    startedAt: .startedAt,
    hostType: "vscode",
    repo: ($currentRepo | if . == "" then null else . end),
    remoteHash: ($currentRemoteHash | if . == "" then null else . end),
    selectedModel: .selectedModel,
    modeId: .modeId,
    structuralSubagentCalls: $structuralSubagentCalls,
    turns: [
      .requestsList[]
      | select(.requestId != null and (.modelStateValue == 1 or .modelStateValue == 2 or .modelStateValue == 3))
      | . as $r
      | ($r.modelStateCompletedAt // $r.responseTimestamp // $r.timestamp) as $claimAtMs
      | select($claimAtMs != null)
      | ($limits[$r.modelId // ""] // {}) as $lim
      | (($lim.contextWindowTokens // $sessionWindowTokens // 0)) as $win
      | {
          requestId: $r.requestId,
          startedAt: $r.timestamp,
          # claimAtMs e modelStateCompletedAt quando presente (imensa maioria
          # dos casos reais), com fallback para responseTimestamp/timestamp
          # apenas se um turno terminal chegar sem completedAt preenchido.
          completedAt: $claimAtMs,
          turnState: (
            if $r.modelStateValue == 1 then "completed"
            elif $r.modelStateValue == 2 then "cancelled"
            elif $r.modelStateValue == 3 then "error"
            else "unknown" end
          ),
          modelId: $r.modelId,
          tokens: { prompt: $r.promptTokens, completion: $r.completionTokens },
          credits: $r.copilotCredits,
          timing: { elapsedMs: $r.elapsedMs, ttftMs: $r.timingsFirstProgress, totalElapsedMs: $r.timingsTotalElapsed },
          context: {
            windowTokens: (if $win > 0 then $win else null end),
            utilizationPct: (if $win > 0 then (($r.promptTokens // 0) / $win * 100) else null end)
          },
          promptTokenDetails: $r.promptTokenDetails,
          modeInfo: {
            uriPath: $r.modeInfoUriPath,
            uriScheme: $r.modeInfoUriScheme,
            isBuiltin: $r.modeInfoIsBuiltin,
            telemetryModeId: $r.modeInfoTelemetryModeId
          },
          # subagentCalls (schema 5.0): estado estrutural allowlisted
          # (toolCallId/agentName/modelName/isComplete) ja saneado por
          # extract-usage.jq/extractSubagentCalls — passthrough puro, nunca
          # conteudo de mensagem.
          subagentCalls: ($r.subagentCalls // [])
        }
    ]
  }
 ' "$NEW_STATE_FILE" > "$TURNS_TMP" 2>>"$(tel_home)/collector.log"; then
  tel_log_degraded "nao foi possivel montar turns/${SESSION_ID}.json"
  exit "$EXTRACT_FAILURE"
fi

# Prepare ambos antes da publicação. O cursor só avança depois dos turnos.
CURSOR_TMP=$(mktemp "$CURSORS_DIR/.cursor.XXXXXX") || exit "$EXTRACT_FAILURE"
if ! jq -e --argjson lines "$TOTAL_LINES" '. + {linesProcessed: $lines}' "$NEW_STATE_FILE" > "$CURSOR_TMP" ||
   ! mv -f "$TURNS_TMP" "$TURNS_FILE" || ! mv -f "$CURSOR_TMP" "$CURSOR_FILE"; then
  tel_log_degraded "falha ao publicar turnos ou cursor da sessão"
  exit "$EXTRACT_FAILURE"
fi
exit 0
