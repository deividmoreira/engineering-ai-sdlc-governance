#!/bin/bash
# DoD Gate — preToolUse hook
# Bloqueia comandos de conclusão de tarefa (git commit/push/PR) se o DoD estiver pendente.
# O gate é liberado quando .git/.dod-approved for mais recente que .git/.dod-pending.
#
# Environment variables:
#   SKIP_DOD_GATE - "true" para desabilitar (default: unset)

set -euo pipefail

# Biblioteca de portabilidade compartilhada (jq sem CRLF no Windows) — fail-open.
[[ -f "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../lib/platform.sh" ]] && source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../lib/platform.sh" 2>/dev/null || true

if [[ "${SKIP_DOD_GATE:-}" == "true" ]]; then
  exit 0
fi

# Se não há edições pendentes, libera imediatamente
if [[ ! -f ".git/.dod-pending" ]]; then
  exit 0
fi

# Se a aprovação é mais recente que o último edit, gate está limpo
if [[ -f ".git/.dod-approved" ]] && [[ ".git/.dod-approved" -nt ".git/.dod-pending" ]]; then
  exit 0
fi

INPUT=$(cat)

# Extrai nome da ferramenta
TOOL_NAME=""
if command -v jq &>/dev/null; then
  TOOL_NAME=$(printf '%s' "$INPUT" | jq -r '.tool_name // .toolName // empty' 2>/dev/null || echo "")
fi
if [[ -z "$TOOL_NAME" ]]; then
  TOOL_NAME=$(printf '%s' "$INPUT" | grep -oE '"(tool_name|toolName)"\s*:\s*"[^"]*"' | head -1 | sed 's/.*"[^"]*"[[:space:]]*:[[:space:]]*"//;s/"//')
fi

# Só intercepta execução de terminal
if [[ "$TOOL_NAME" != "run_in_terminal" ]]; then
  exit 0
fi

# Extrai o comando sendo executado
COMMAND=""
if command -v jq &>/dev/null; then
  COMMAND=$(printf '%s' "$INPUT" | jq -r '.command // empty' 2>/dev/null || echo "")
fi
if [[ -z "$COMMAND" ]]; then
  COMMAND=$(printf '%s' "$INPUT" | grep -oE '"command"\s*:\s*"[^"]*"' | head -1 | sed 's/.*"command"[[:space:]]*:[[:space:]]*"//;s/"//')
fi

# Detecta comandos de conclusão de tarefa: commit, push, PR, merge, tag
if echo "$COMMAND" | grep -qE '(git (commit|push|tag|merge)|gh pr (create|merge|ready)|git-cz|cz commit)'; then
  printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"DOD GATE ATIVO: arquivos editados sem validacao de DoD. Execute: @fiserv-dod Valide o DoD desta tarefa. Apos o relatorio APROVADO o gate e liberado automaticamente."}}\n'
  exit 0
fi

exit 0
