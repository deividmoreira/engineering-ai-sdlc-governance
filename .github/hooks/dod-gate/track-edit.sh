#!/bin/bash
# DoD Gate — postToolUse hook
# Marca .git/.dod-pending quando arquivos de código-fonte são editados.
# O gate é liberado apenas após o agent fiserv-dod emitir relatório APROVADO.
#
# Environment variables:
#   SKIP_DOD_GATE - "true" para desabilitar (default: unset)

set -euo pipefail

# Biblioteca de portabilidade compartilhada (jq sem CRLF no Windows) — fail-open.
[[ -f "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../lib/platform.sh" ]] && source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../lib/platform.sh" 2>/dev/null || true

if [[ "${SKIP_DOD_GATE:-}" == "true" ]]; then
  exit 0
fi

INPUT=$(cat)

# Extrai nome da ferramenta (VS Code envia tool_name; Copilot CLI envia toolName)
TOOL_NAME=""
if command -v jq &>/dev/null; then
  TOOL_NAME=$(printf '%s' "$INPUT" | jq -r '.tool_name // .toolName // empty' 2>/dev/null || echo "")
fi
if [[ -z "$TOOL_NAME" ]]; then
  TOOL_NAME=$(printf '%s' "$INPUT" | grep -oE '"(tool_name|toolName)"\s*:\s*"[^"]*"' | head -1 | sed 's/.*"[^"]*"[[:space:]]*:[[:space:]]*"//;s/"//')
fi

# Só rastreia ferramentas de edição de arquivos
if ! echo "$TOOL_NAME" | grep -qE '^(apply_patch|replace_string_in_file|multi_replace_string_in_file|create_file|insert_edit_into_file)$'; then
  exit 0
fi

# Só rastreia arquivos de código-fonte (não configs, yamls, markdowns)
if ! printf '%s' "$INPUT" | grep -qE '\.(java|ts|tsx|js|jsx|py|dart)("|,|[[:space:]])'; then
  exit 0
fi

# Marca que há DoD pendente para esta sessão
# Usa .git/ para não poluir o repositório rastreado
touch .git/.dod-pending 2>/dev/null || true

# Registra o arquivo editado para contexto do SubagentStart (subagent-reviewer-start.sh)
FILE_PATH=""
if command -v jq &>/dev/null; then
  FILE_PATH=$(printf '%s' "$INPUT" | jq -r '.tool_input.filePath // .tool_input.file_path // empty' 2>/dev/null || echo "")
fi
if [[ -z "$FILE_PATH" ]]; then
  FILE_PATH=$(printf '%s' "$INPUT" | grep -oE '"file[Pp]ath"[[:space:]]*:[[:space:]]*"[^"]*"' | head -1 | sed 's/.*"file[Pp]ath"[[:space:]]*:[[:space:]]*"//;s/"//')
fi
if [[ -n "$FILE_PATH" ]]; then
  echo "$FILE_PATH" >> .git/.dod-edited-files 2>/dev/null || true
fi

exit 0
