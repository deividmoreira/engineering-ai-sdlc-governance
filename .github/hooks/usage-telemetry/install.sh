#!/bin/bash
# Instala/verifica os git hooks do 1Flow:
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
# O destino do hook é resolvido via `git rev-parse --git-path hooks/pre-commit`
# em vez de um caminho fixo ".git/hooks/pre-commit" — isso garante o caminho
# correto também em worktrees (hooks vivem no diretório comum, não por
# worktree). Um `core.hooksPath` customizado (aponta para fora de
# `$GIT_DIR/hooks`) nunca é alterado automaticamente: a instalação recusa e
# orienta integração manual, em vez de escrever em um caminho que o Git
# efetivamente ignora.
#
# Uso:
#   bash .github/hooks/usage-telemetry/install.sh          # instala (idempotente)
#   bash .github/hooks/usage-telemetry/install.sh --check  # so verifica, nunca escreve; exit 0/1

set -euo pipefail

MODE="install"
if [[ "${1:-}" == "--check" ]]; then
  MODE="check"
elif [[ -n "${1:-}" ]]; then
  echo "❌ Argumento desconhecido: ${1}. Uso: install.sh [--check]"
  exit 2
fi

DISPATCHER_SRC=".github/hooks/pre-commit-dispatcher.sh"
SHIM_SRC=".github/hooks/pre-commit.d/10-usage-telemetry.sh"
COLLECTOR_STEP_SRC=".github/hooks/usage-telemetry/pre-commit-step.sh"
COLLECTOR_AGGREGATE_SRC=".github/hooks/usage-telemetry/aggregate.sh"
LEGACY_TARGET="../../.github/hooks/dod-gate/pre-commit.sh"

# ---------------------------------------------------------------------------
# Pre-requisitos: git disponivel e CWD dentro de um repositorio Git.
# ---------------------------------------------------------------------------
if ! command -v git &>/dev/null; then
  echo "❌ git nao encontrado no PATH."
  exit 1
fi

REPO_ROOT=$(git rev-parse --show-toplevel 2>/dev/null || printf '')
if [[ -z "$REPO_ROOT" ]]; then
  echo "❌ Nao e um repositorio Git (ou .git ausente). Execute a partir da raiz do repositorio."
  exit 1
fi

if [[ ! -f "$DISPATCHER_SRC" ]]; then
  echo "❌ Arquivo fonte não encontrado: $DISPATCHER_SRC"
  echo "   Execute a partir da raiz do repositório."
  exit 1
fi

# ---------------------------------------------------------------------------
# core.hooksPath customizado: fora do alcance desta instalacao. Nunca alterado
# automaticamente — o Git ignora .git/hooks/pre-commit quando isto esta
# definido, entao escrever la daria falsa sensacao de instalacao concluida.
# ---------------------------------------------------------------------------
HOOKS_PATH_CONFIG=$(git config --get core.hooksPath 2>/dev/null || printf '')
if [[ -n "$HOOKS_PATH_CONFIG" ]]; then
  echo "⚠️  core.hooksPath customizado detectado: '${HOOKS_PATH_CONFIG}'"
  echo "   O Git ignora .git/hooks/pre-commit enquanto core.hooksPath estiver definido."
  echo "   Esta instalacao nao altera configuracao global/compartilhada automaticamente."
  echo "   Integre manualmente: aponte um hook pre-commit em '${HOOKS_PATH_CONFIG}' para"
  echo "   chamar ${REPO_ROOT}/${DISPATCHER_SRC}"
  exit 1
fi

# Caminho do pre-commit resolvido pelo Git (honra worktrees: hooks vivem no
# diretorio comum, nao por worktree). Normalmente ".git/hooks/pre-commit".
HOOK_DST=$(git rev-parse --git-path hooks/pre-commit 2>/dev/null || printf '')
if [[ -z "$HOOK_DST" ]]; then
  echo "❌ Nao foi possivel resolver o caminho do hook pre-commit via git rev-parse --git-path."
  exit 1
fi

# Caminho padrao (2 niveis abaixo da raiz) permite symlink relativo legivel
# (".git/hooks/pre-commit" -> "../../.github/hooks/pre-commit-dispatcher.sh").
# Fora desse layout (ex.: worktree secundario cujo CWD nao e a raiz do
# repositorio principal), usamos alvo absoluto — ainda correto, apenas menos
# portavel se o repositorio inteiro for movido de lugar depois.
DISPATCHER_TARGET="../../${DISPATCHER_SRC}"
if [[ "$HOOK_DST" != ".git/hooks/pre-commit" ]]; then
  DISPATCHER_TARGET="${REPO_ROOT}/${DISPATCHER_SRC}"
fi

POST_HOOK_DST=".git/hooks/post-commit"

# ---------------------------------------------------------------------------
# --check: somente leitura. Nunca cria/edita/remove nada; so reporta.
# ---------------------------------------------------------------------------
if [[ "$MODE" == "check" ]]; then
  PROBLEMS=0

  report_ok() { printf '✅ %s\n' "$1"; }
  report_fail() { printf '❌ %s\n' "$1"; PROBLEMS=$((PROBLEMS + 1)); }

  if [[ -L "$HOOK_DST" ]]; then
    CURRENT_TARGET=$(readlink "$HOOK_DST" 2>/dev/null || printf '')
    if [[ "$CURRENT_TARGET" == "$DISPATCHER_TARGET" ]]; then
      report_ok "pre-commit resolvido pelo Git ($HOOK_DST) aponta para o dispatcher gerenciado"
    elif [[ "$CURRENT_TARGET" == "$LEGACY_TARGET" ]]; then
      report_fail "pre-commit aponta para a instalacao legada do DoD Gate (precisa migrar: rode sem --check)"
    else
      report_fail "pre-commit aponta para um destino nao reconhecido ($CURRENT_TARGET) — hook de terceiro, nao sera alterado automaticamente"
    fi
  elif [[ -f "$HOOK_DST" ]]; then
    report_fail "pre-commit existe como arquivo customizado (nao symlink gerenciado) em $HOOK_DST"
  else
    report_fail "pre-commit ausente em $HOOK_DST (telemetria e DoD Gate nunca executam neste clone)"
  fi

  for src in "$DISPATCHER_SRC" "$SHIM_SRC" "$COLLECTOR_STEP_SRC" "$COLLECTOR_AGGREGATE_SRC"; do
    if [[ ! -f "$src" ]]; then
      report_fail "arquivo da cadeia ausente: $src"
    elif [[ ! -x "$src" ]]; then
      report_fail "arquivo da cadeia sem permissao de execucao: $src"
    else
      report_ok "cadeia presente e executavel: $src"
    fi
  done

  if ! command -v bash &>/dev/null; then
    report_fail "bash nao encontrado no PATH (necessario para toda a cadeia)"
  fi
  if ! command -v jq &>/dev/null; then
    printf '⚠️  jq ausente no PATH — coleta roda em modo melhor-esforco (fail-open), mas com qualidade reduzida\n'
  fi

  if [[ -f "${HOME:-/tmp}/.1flow/telemetry/disabled" ]]; then
    printf 'ℹ️  Opt-out permanente ativo nesta maquina (~/.1flow/telemetry/disabled) — instalacao valida, coleta desabilitada deliberadamente\n'
  fi

  if [[ "$PROBLEMS" -gt 0 ]]; then
    printf '\n❌ %d problema(s) encontrado(s). Rode sem --check para instalar/reparar.\n' "$PROBLEMS"
    exit 1
  fi

  printf '\n✅ Instalacao verificada: cadeia completa e executavel, Git resolve o hook correto.\n'
  exit 0
fi

# ---------------------------------------------------------------------------
# install (modo padrao): idempotente, preserva hooks de terceiros.
# ---------------------------------------------------------------------------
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
mkdir -p "$(dirname "$HOOK_DST")"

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

