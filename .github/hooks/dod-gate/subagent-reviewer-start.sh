#!/bin/bash
# DoD Gate — SubagentStart hook
# Quando o @task-reviewer é invocado, injeta contexto adicional:
#   - Lista de arquivos editados nesta sessão
#   - Instrução explícita para emitir APROVADO ou REPROVADO no output
#
# Documentação: https://code.visualstudio.com/docs/copilot/customization/hooks#_subagentstart
#
# Output: JSON com hookSpecificOutput.additionalContext (string injetada no contexto do subagente)
#
# Environment variables:
#   SKIP_DOD_GATE - "true" para desabilitar (default: unset)

set -euo pipefail

if [[ "${SKIP_DOD_GATE:-}" == "true" ]]; then
  exit 0
fi

INPUT=$(cat)

# Extrai agent_type (VS Code envia snake_case)
AGENT_TYPE=""
if command -v jq &>/dev/null; then
  AGENT_TYPE=$(printf '%s' "$INPUT" | jq -r '.agent_type // empty' 2>/dev/null || echo "")
else
  AGENT_TYPE=$(printf '%s' "$INPUT" | grep -oE '"agent_type"[[:space:]]*:[[:space:]]*"[^"]*"' | head -1 | sed 's/.*"agent_type"[[:space:]]*:[[:space:]]*"//;s/"//')
fi

# Só intercepta o agente task-reviewer
if [[ "$AGENT_TYPE" != "task-reviewer" ]]; then
  exit 0
fi

# Coleta arquivos editados (registrados pelo track-edit.sh via PostToolUse)
EDITED_FILES=""
if [[ -f ".git/.dod-edited-files" ]]; then
  EDITED_FILES=$(sort -u ".git/.dod-edited-files" 2>/dev/null || echo "")
fi

# Monta contexto adicional a ser injetado na conversa do task-reviewer
CONTEXT="[DoD Gate — SubagentStart]
Você foi invocado como @task-reviewer para validar o Definition of Done.

OBRIGATÓRIO: Ao concluir a análise, emita explicitamente uma das seguintes saídas no seu output:
  - APROVADO ✅  — se todos os critérios do DoD forem atendidos
  - REPROVADO ❌ — se houver pendências (liste cada item em aberto)

O hook SubagentStop verificará a presença de 'APROVADO' no transcript.
Sem esse output explícito, o gate DoD permanecerá bloqueado e o encerramento será impedido."

if [[ -n "$EDITED_FILES" ]]; then
  CONTEXT="${CONTEXT}

Arquivos editados nesta sessão (confirme cobertura de testes para cada um):
${EDITED_FILES}"
fi

# Serializa contexto como JSON string com escaping correto
if command -v python3 &>/dev/null; then
  CONTEXT_JSON=$(printf '%s' "$CONTEXT" | python3 -c "import sys,json; print(json.dumps(sys.stdin.read()))")
elif command -v jq &>/dev/null; then
  CONTEXT_JSON=$(printf '%s' "$CONTEXT" | jq -Rs '.')
else
  # Fallback manual: escapa aspas e converte newlines em \n
  CONTEXT_ESCAPED=$(printf '%s' "$CONTEXT" | sed 's/\\/\\\\/g; s/"/\\"/g' | awk '{printf "%s\\n", $0}' | tr -d '\n' | sed 's/\\n$//')
  CONTEXT_JSON="\"${CONTEXT_ESCAPED}\""
fi

printf '{"hookSpecificOutput":{"hookEventName":"SubagentStart","additionalContext":%s}}\n' "$CONTEXT_JSON"
exit 0
