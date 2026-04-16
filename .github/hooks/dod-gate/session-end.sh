#!/bin/bash
# DoD Gate — Stop hook
# BLOQUEIA o encerramento do agente se houver DoD pendente.
# O agente é forçado a continuar e executar o task-reviewer automaticamente.
#
# Documentação: https://code.visualstudio.com/docs/copilot/customization/hooks#_stop
#
# Output: JSON com decision:"block" quando DoD pendente e stop_hook_active=false.
# O campo stop_hook_active evita loop infinito.
#
# Environment variables:
#   SKIP_DOD_GATE - "true" para desabilitar (default: unset)

set -euo pipefail

if [[ "${SKIP_DOD_GATE:-}" == "true" ]]; then
  exit 0
fi

# DoD não iniciado — nenhuma edição nesta sessão
if [[ ! -f ".git/.dod-pending" ]]; then
  exit 0
fi

# DoD aprovado após o último edit — gate limpo
if [[ -f ".git/.dod-approved" ]] && [[ ".git/.dod-approved" -nt ".git/.dod-pending" ]]; then
  exit 0
fi

# Lê stdin para verificar stop_hook_active
# Se true, o agente já está continuando por causa deste hook — não bloqueia novamente
INPUT=$(cat)
STOP_HOOK_ACTIVE="false"
if command -v jq &>/dev/null; then
  STOP_HOOK_ACTIVE=$(printf '%s' "$INPUT" | jq -r '.stop_hook_active // false' 2>/dev/null || echo "false")
else
  if printf '%s' "$INPUT" | grep -q '"stop_hook_active"[[:space:]]*:[[:space:]]*true'; then
    STOP_HOOK_ACTIVE="true"
  fi
fi

if [[ "$STOP_HOOK_ACTIVE" == "true" ]]; then
  # Já houve uma tentativa de continuação — não bloquear novamente para evitar loop
  exit 0
fi

# BLOQUEIA o encerramento: força o agente a continuar e executar o task-reviewer
printf '{"hookSpecificOutput":{"hookEventName":"Stop","decision":"block","reason":"Arquivos de codigo foram editados nesta sessao sem validacao de DoD. Execute: @task-reviewer Valide o DoD desta tarefa e emita o relatorio APROVADO para liberar o gate."}}\n'
