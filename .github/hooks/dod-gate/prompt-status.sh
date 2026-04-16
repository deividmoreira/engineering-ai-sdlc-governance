#!/bin/bash
# DoD Gate — UserPromptSubmit hook
# Injeta status do DoD no contexto a cada prompt enviado pelo usuário.
# Garante que o agente esteja sempre ciente do estado do gate.
#
# Output: JSON com systemMessage quando DoD estiver pendente.

set -euo pipefail

if [[ "${SKIP_DOD_GATE:-}" == "true" ]]; then
  exit 0
fi

# DoD não foi iniciado — nenhuma edição nesta sessão
if [[ ! -f ".git/.dod-pending" ]]; then
  exit 0
fi

# DoD aprovado após o último edit — gate limpo
if [[ -f ".git/.dod-approved" ]] && [[ ".git/.dod-approved" -nt ".git/.dod-pending" ]]; then
  exit 0
fi

PENDING_AT=$(stat -f "%Sm" -t "%Y-%m-%d %H:%M" .git/.dod-pending 2>/dev/null \
  || stat --format="%y" .git/.dod-pending 2>/dev/null | cut -c1-16 \
  || echo "recente")

printf '{"systemMessage":"⚠️ DOD GATE ATIVO: arquivos de código foram editados em %s sem validação de DoD. Antes de encerrar, execute o task-reviewer."}\n' "$PENDING_AT"
