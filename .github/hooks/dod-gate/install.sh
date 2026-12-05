#!/bin/bash
# Instala o DoD Gate como git pre-commit hook.
# Execute uma vez por clone do repositório.
#
# A partir da introdução do dispatcher de pre-commit (1Flow Usage Telemetry),
# este script delega para .github/hooks/usage-telemetry/install.sh, que
# instala .github/hooks/pre-commit-dispatcher.sh — o DoD Gate continua
# rodando integralmente (agora como .github/hooks/pre-commit.d/20-dod-gate.sh)
# e mantém seu comportamento de bloqueio de commit.
#
# Uso:
#   bash .github/hooks/dod-gate/install.sh

set -euo pipefail

TELEMETRY_INSTALL=".github/hooks/usage-telemetry/install.sh"

if [[ -f "$TELEMETRY_INSTALL" ]]; then
  exec bash "$TELEMETRY_INSTALL"
fi

# Fallback (compatibilidade caso o dispatcher ainda não exista neste checkout):
HOOK_SRC=".github/hooks/dod-gate/pre-commit.sh"
HOOK_DST=".git/hooks/pre-commit"

if [[ ! -f "$HOOK_SRC" ]]; then
  echo "❌ Arquivo fonte não encontrado: $HOOK_SRC"
  echo "   Execute a partir da raiz do repositório."
  exit 1
fi

if [[ -f "$HOOK_DST" ]] && [[ ! -L "$HOOK_DST" ]]; then
  echo "⚠️  Já existe um pre-commit hook customizado em $HOOK_DST"
  echo "   Faça backup antes de substituir:"
  echo "   cp $HOOK_DST ${HOOK_DST}.backup"
  exit 1
fi

ln -sf "../../${HOOK_SRC}" "$HOOK_DST"
chmod +x "$HOOK_SRC"

echo "✅ DoD Gate instalado: $HOOK_DST → $HOOK_SRC"
echo ""
echo "   O commit será bloqueado quando houver DoD pendente."
echo "   Para validar: @fiserv-dod no Copilot Chat"
echo "   Para bypass:  SKIP_DOD_GATE=true git commit -m \"...\""

