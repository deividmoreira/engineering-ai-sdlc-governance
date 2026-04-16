#!/bin/bash
# DoD Gate — sessionStart hook
# Lembra o desenvolvedor sobre DoD pendente de sessão anterior.
#
# Environment variables:
#   SKIP_DOD_GATE - "true" para desabilitar (default: unset)

set -euo pipefail

if [[ "${SKIP_DOD_GATE:-}" == "true" ]]; then
  exit 0
fi

if [[ ! -f ".git/.dod-pending" ]]; then
  exit 0
fi

# Gate já foi aprovado após o último edit
if [[ -f ".git/.dod-approved" ]] && [[ ".git/.dod-approved" -nt ".git/.dod-pending" ]]; then
  exit 0
fi

PENDING_SINCE=$(date -r .git/.dod-pending "+%Y-%m-%d %H:%M" 2>/dev/null || echo "data desconhecida")

cat << EOF
⚠️  DOD GATE: Há um Definition of Done pendente desde ${PENDING_SINCE}.

Código foi editado em uma sessão anterior sem validação do DoD.
O gate de commit/push está ativo até a validação ser concluída.

Para validar:
  @task-reviewer Valide o DoD desta tarefa: [descrição da mudança]

Para ignorar temporariamente (apenas desenvolvimento local):
  export SKIP_DOD_GATE=true
EOF

exit 0
