#!/bin/bash
# 1Flow Usage Telemetry — resolve-model-limits.sh
#
# Resolve limites de janela de contexto para um modelo, usando o catálogo
# autoritativo debug-logs/<sessionId>/models.json (o diretório de debug-logs
# usa o mesmo id da sessão de chat).
#
# Uso:
#   resolve-model-limits.sh --session-id <id> --model-id <modelId> [--storage-dir <dir>]
#
# Saída (stdout): objeto JSON com contextWindowTokens/maxOutputTokens, ou
# "null" se não for possível resolver (fail-open — o chamador deve tratar
# null como "sem dado" e seguir sem bloquear). Pricing/tokenizer nao sao mais
# resolvidos aqui: nenhum consumidor os lia (dead code) — a metrica de custo
# do framework usa totals.copilotCredits/byModel[].copilotCredits, que vem
# direto do transcript, nao de calculo local de preco.

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh" 2>/dev/null || { echo "null"; exit 0; }

SESSION_ID=""
MODEL_ID=""
STORAGE_DIR=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --session-id) SESSION_ID="${2:-}"; shift 2 ;;
    --model-id) MODEL_ID="${2:-}"; shift 2 ;;
    --storage-dir) STORAGE_DIR="${2:-}"; shift 2 ;;
    *) shift ;;
  esac
done

if [[ -z "$SESSION_ID" || -z "$MODEL_ID" ]] || ! command -v jq &>/dev/null; then
  echo "null"
  exit 0
fi

MODELS_FILE=$(tel_find_workspace_file "GitHub.copilot-chat/debug-logs/${SESSION_ID}/models.json" "$STORAGE_DIR")
if [[ -z "$MODELS_FILE" || ! -f "$MODELS_FILE" ]]; then
  echo "null"
  exit 0
fi

jq -c --arg mid "$MODEL_ID" '
  ( [ .[] | select(.id == $mid) ] | first ) as $m
  | if $m == null then null else {
      contextWindowTokens: ($m.capabilities.limits.max_prompt_tokens // $m.capabilities.limits.max_context_window_tokens // null),
      maxOutputTokens: ($m.capabilities.limits.max_output_tokens // null)
    } end
' "$MODELS_FILE" 2>/dev/null || echo "null"
