#!/bin/bash
# Pre-Tool-Use Guard Dispatcher
#
# Consolida numa UNICA invocacao PreToolUse todos os guards consultivos de edicao
# de arquivo (lint/code-review/coverage/governance/logging/resilience/api-docs).
# Antes desta mudanca, cada guard registrava seu proprio PreToolUse de forma
# independente (todos chamados "check-file-edit.sh") — um unico edit de arquivo
# disparava ate 7 processos/janelas simultaneos no host do editor. Ver
# docs/adr (consolidacao de guards PreToolUse).
#
# Descoberta dinamica: roda qualquer .github/hooks/*/check-file-edit.sh presente
# no repositorio alvo (nem todo preset instala os 7 guards). Cada guard continua
# podendo ser desligado individualmente via sua propria variavel SKIP_<NOME>_GUARD
# (nenhuma mudanca de comportamento dentro de cada guard).
#
# Environment variables:
#   SKIP_PRE_TOOL_USE_GUARDS - "true" desliga a cadeia inteira de uma vez

set -euo pipefail

# Biblioteca de portabilidade compartilhada (jq sem CRLF no Windows) — fail-open.
[[ -f "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/platform.sh" ]] && source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/platform.sh" 2>/dev/null || true

if [[ "${SKIP_PRE_TOOL_USE_GUARDS:-}" == "true" ]]; then
  exit 0
fi

INPUT=$(cat)

# Extract tool name (VS Code sends tool_name; Copilot CLI sends toolName — support both)
TOOL_NAME=""
if command -v jq &>/dev/null; then
  TOOL_NAME=$(printf '%s' "$INPUT" | jq -r '.tool_name // .toolName // empty' 2>/dev/null || echo "")
fi
if [[ -z "$TOOL_NAME" ]]; then
  TOOL_NAME=$(printf '%s' "$INPUT" | grep -oE '"(tool_name|toolName)"\s*:\s*"[^"]*"' | head -1 | sed 's/.*"[^"]*"[[:space:]]*:[[:space:]]*"//;s/"//')
fi

# Saida rapida: nenhum guard atua fora de ferramentas de edicao de arquivo.
if ! echo "$TOOL_NAME" | grep -qE '^(apply_patch|replace_string_in_file|multi_replace_string_in_file|create_file|insert_edit_into_file)$'; then
  exit 0
fi

EXIT_CODE=0
for GUARD_SCRIPT in .github/hooks/*/check-file-edit.sh; do
  [[ -f "$GUARD_SCRIPT" ]] || continue
  if ! printf '%s' "$INPUT" | bash "$GUARD_SCRIPT"; then
    EXIT_CODE=1
  fi
done

exit "$EXIT_CODE"
