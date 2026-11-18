#!/bin/bash
# DoD Gate — Stop hook
# BLOQUEIA o encerramento do agente se houver DoD pendente.
# O agente é forçado a continuar e executar o fiserv-dod automaticamente.
#
# Documentação: https://code.visualstudio.com/docs/copilot/customization/hooks#_stop
#
# Output: JSON com decision:"block" quando DoD pendente e stop_hook_active=false.
# O campo stop_hook_active evita loop infinito.
#
# Environment variables:
#   SKIP_DOD_GATE - "true" para desabilitar (default: unset)

set -euo pipefail

# Biblioteca de portabilidade compartilhada (jq sem CRLF no Windows) — fail-open.
[[ -f "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../lib/platform.sh" ]] && source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../lib/platform.sh" 2>/dev/null || true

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

# BLOQUEIA o encerramento: força o agente a continuar e executar o fiserv-dod
printf '{"hookSpecificOutput":{"hookEventName":"Stop","decision":"block","reason":"Arquivos de codigo foram editados nesta sessao sem validacao de DoD. Execute: @fiserv-dod Valide o DoD desta tarefa e emita o relatorio APROVADO para liberar o gate."}}\n'
