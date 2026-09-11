#!/bin/bash
# Instala os git hooks do 1Flow:
#
#   pre-commit  -> .github/hooks/pre-commit-dispatcher.sh
#                  roda a telemetria de uso de IA (nunca bloqueia) seguida do
#                  DoD Gate existente (pode bloquear) — ver
#                  .github/hooks/pre-commit.d/
#   post-commit -> não utilizado por este instalador (telemetria sem carimbo
#                  de commit no bloco).
#
# Idempotente e compatível com uma instalação anterior direta do DoD Gate
# (symlink apontando para .github/hooks/dod-gate/pre-commit.sh): nesse caso,
# migra automaticamente o symlink para o dispatcher, preservando o
# comportamento de bloqueio do DoD Gate (agora executado como
# .github/hooks/pre-commit.d/20-dod-gate.sh).
#
# Uso:
#   bash .github/hooks/usage-telemetry/install.sh

set -euo pipefail

DISPATCHER_SRC=".github/hooks/pre-commit-dispatcher.sh"
HOOK_DST=".git/hooks/pre-commit"
LEGACY_TARGET="../../.github/hooks/dod-gate/pre-commit.sh"
DISPATCHER_TARGET="../../${DISPATCHER_SRC}"

POST_HOOK_DST=".git/hooks/post-commit"

if [[ ! -f "$DISPATCHER_SRC" ]]; then
  echo "❌ Arquivo fonte não encontrado: $DISPATCHER_SRC"
  echo "   Execute a partir da raiz do repositório."
  exit 1
fi
chmod +x "$DISPATCHER_SRC" 2>/dev/null || true
chmod +x .github/hooks/pre-commit.d/*.sh 2>/dev/null || true
chmod +x .github/hooks/usage-telemetry/*.sh 2>/dev/null || true

# Se a instalação antiga da telemetria deixou um post-commit apontando para
# o dispatcher padrão deste repositório, remove para evitar carimbo de SHA.
if [[ -L "$POST_HOOK_DST" ]]; then
  CURRENT_POST_TARGET=$(readlink "$POST_HOOK_DST" 2>/dev/null || printf '')
  if [[ "$CURRENT_POST_TARGET" == "../../.github/hooks/post-commit-dispatcher.sh" ]]; then
    rm -f "$POST_HOOK_DST"
    echo "✅ Symlink legado de post-commit removido: $POST_HOOK_DST"
  fi
fi

# ---------------------------------------------------------------------------
# pre-commit (coleta)
# ---------------------------------------------------------------------------
if [[ -L "$HOOK_DST" ]]; then
  CURRENT_TARGET=$(readlink "$HOOK_DST" 2>/dev/null || printf '')
  if [[ "$CURRENT_TARGET" == "$DISPATCHER_TARGET" ]]; then
    echo "✅ Dispatcher de pre-commit já instalado: $HOOK_DST → $DISPATCHER_SRC"
    exit 0
  fi
  if [[ "$CURRENT_TARGET" == "$LEGACY_TARGET" ]]; then
    echo "🔄 Migrando instalação anterior do DoD Gate para o dispatcher..."
    ln -sf "$DISPATCHER_TARGET" "$HOOK_DST"
    echo "✅ Migrado: $HOOK_DST → $DISPATCHER_SRC (DoD Gate preservado em pre-commit.d/20-dod-gate.sh)"
    exit 0
  fi
  echo "⚠️  Já existe um symlink de pre-commit apontando para outro destino ($CURRENT_TARGET)"
  echo "   Faça backup antes de substituir:"
  echo "   rm $HOOK_DST"
  exit 1
fi

if [[ -f "$HOOK_DST" ]]; then
  echo "⚠️  Já existe um pre-commit hook customizado em $HOOK_DST"
  echo "   Faça backup antes de substituir:"
  echo "   cp $HOOK_DST ${HOOK_DST}.backup"
  exit 1
fi

ln -sf "$DISPATCHER_TARGET" "$HOOK_DST"

echo "✅ Dispatcher de pre-commit instalado: $HOOK_DST → $DISPATCHER_SRC"
echo ""
echo "   Ordem de execução:"
echo "   pre-commit  10-usage-telemetry.sh       — nunca bloqueia; materializa .1flow/metrics/*.json"
echo "   pre-commit  20-dod-gate.sh              — pode bloquear o commit (Definition of Done)"
echo ""
echo "   A telemetria de uso de IA já está habilitada por padrão (ver README.md)."
echo "   Para desativar permanentemente nesta máquina:"
echo "     mkdir -p ~/.1flow/telemetry && touch ~/.1flow/telemetry/disabled"
echo "   Para desativar (ou pular o DoD Gate) em um único commit:"
echo "     SKIP_USAGE_TELEMETRY=true SKIP_DOD_GATE=true git commit -m \"...\""
