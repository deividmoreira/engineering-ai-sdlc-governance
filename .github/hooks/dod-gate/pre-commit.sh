#!/bin/bash
# DoD Gate — git pre-commit hook
# Bloqueia o commit se o DoD ainda não foi validado pelo agent task-reviewer.
#
# Instalação:
#   bash .github/hooks/dod-gate/install.sh
#
# Bypass pontual (apenas local, não commitar):
#   SKIP_DOD_GATE=true git commit -m "..."
#   git commit --no-verify  (bypass de todos os hooks)

set -euo pipefail

if [[ "${SKIP_DOD_GATE:-}" == "true" ]]; then
  exit 0
fi

# Se não há edições rastreadas pelo dod-gate, libera
if [[ ! -f ".git/.dod-pending" ]]; then
  exit 0
fi

# Gate limpo: aprovação mais recente que o último edit
if [[ -f ".git/.dod-approved" ]] && [[ ".git/.dod-approved" -nt ".git/.dod-pending" ]]; then
  exit 0
fi

PENDING_SINCE=$(date -r .git/.dod-pending "+%Y-%m-%d %H:%M" 2>/dev/null || echo "data desconhecida")

cat << EOF
╔══════════════════════════════════════════════════════════════╗
║  🚫  DOD GATE — Commit bloqueado                             ║
╚══════════════════════════════════════════════════════════════╝

  Arquivos de código foram editados (desde ${PENDING_SINCE})
  sem validação do Definition of Done.

  ▶  Para liberar, execute no Copilot Chat (modo Agent):

       @task-reviewer Valide o DoD desta tarefa: [descrição]

  O agent irá verificar em sequência:
    1. Cobertura ≥ 90%          → bloqueante imediato
    2. Segurança (CVEs, OWASP)  → bloqueante imediato
    3. Resiliência              → acumulado
    4. OpenAPI                  → acumulado
    5. Code review              → acumulado

  Após relatório APROVADO ✅, o gate é liberado automaticamente.

  ▶  Bypass temporário (apenas local):
       SKIP_DOD_GATE=true git commit -m "..."
       git commit --no-verify

  Referência: .github/instructions/task-definition-of-done.instructions.md
EOF

exit 1
