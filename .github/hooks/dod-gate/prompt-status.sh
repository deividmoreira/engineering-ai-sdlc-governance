#!/bin/bash
# DoD Gate — UserPromptSubmit hook
# Injeta status do DoD no contexto a cada prompt enviado pelo usuário.
# Garante que o agente esteja sempre ciente do estado do gate.
#
# Output: JSON com systemMessage quando DoD estiver pendente.

set -euo pipefail

# Biblioteca de portabilidade compartilhada (mtime portável) — fail-open.
[[ -f "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../lib/platform.sh" ]] && source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../lib/platform.sh" 2>/dev/null || true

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

# onef_file_mtime_human (platform.sh): "date -r <arquivo> <fmt>" funciona em
# BSD (macOS), GNU e MSYS/Git Bash — evita a sintaxe exclusiva do BSD
# "stat -f ... -t ..." (ver docs/adr/0012-suporte-windows-hooks.md).
if declare -f onef_file_mtime_human &>/dev/null; then
  PENDING_AT=$(onef_file_mtime_human ".git/.dod-pending")
else
  PENDING_AT=$(date -r .git/.dod-pending "+%Y-%m-%d %H:%M" 2>/dev/null)
fi
[[ -z "$PENDING_AT" ]] && PENDING_AT="recente"

printf '{"systemMessage":"⚠️ DOD GATE ATIVO: arquivos de código foram editados em %s sem validação de DoD. Antes de encerrar, execute o @fiserv-dod."}\n' "$PENDING_AT"
