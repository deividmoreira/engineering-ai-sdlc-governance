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
# O hook de pre-commit é um SHIM GERENCIADO (ver hooks/lib/platform.sh e
# .github/hooks/usage-telemetry/adr/0012-suporte-windows-e-lib-compartilhada.md),
# não mais um symlink: no Windows (Git Bash/MSYS sem modo desenvolvedor),
# "ln -s" é silenciosamente convertido em uma CÓPIA do arquivo-alvo, o que
# quebrava a verificação de instalação baseada em symlink. O shim é um script
# `sh` simples (`exec bash <dispatcher>`), portável em qualquer SO,
# identificado por um marcador de comentário. Idempotente e compatível com
# instalações anteriores:
#   - symlink apontando para o dispatcher (macOS/Linux): migrado para o shim
#   - symlink legado do DoD Gate (.github/hooks/dod-gate/pre-commit.sh): migrado
#   - cópia legada feita pelo MSYS (efeito de "ln -s" sem privilégio no
#     Windows, conteúdo referenciando o dispatcher): reconhecida e migrada
#   - hook de terceiro / core.hooksPath customizado: nunca alterado automaticamente
#
# O destino do hook é resolvido via `git rev-parse --git-path hooks/pre-commit`
# em vez de um caminho fixo ".git/hooks/pre-commit" — isso garante o caminho
# correto também em worktrees (hooks vivem no diretório comum, não por
# worktree).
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
PLATFORM_LIB_SRC=".github/hooks/lib/platform.sh"

# Biblioteca de portabilidade compartilhada (shim gerenciado, jq sem CRLF,
# resolver de Python). Fail-open: se ausente (instalação desatualizada), este
# instalador cai para o comportamento legado baseado em symlink.
# shellcheck source=../lib/platform.sh
# IMPORTANTE: sob "set -e", "source <arquivo-inexistente> || true" NÃO protege
# — o erro de source e fatal antes mesmo do "|| true" ser avaliado. A checagem
# de existência precisa vir ANTES do source (ver /memories/bash-set-e-source-gotcha.md).
[[ -f "$PLATFORM_LIB_SRC" ]] && source "$PLATFORM_LIB_SRC" 2>/dev/null || true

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
# portavel se o repositorio inteiro for movido de lugar depois. Usado apenas
# pelo fallback legado baseado em symlink (sem platform.sh).
DISPATCHER_TARGET="../../${DISPATCHER_SRC}"
if [[ "$HOOK_DST" != ".git/hooks/pre-commit" ]]; then
  DISPATCHER_TARGET="${REPO_ROOT}/${DISPATCHER_SRC}"
fi
LEGACY_TARGET="../../.github/hooks/dod-gate/pre-commit.sh"

POST_HOOK_DST=".git/hooks/post-commit"

# ---------------------------------------------------------------------------
# --check: somente leitura. Nunca cria/edita/remove nada; so reporta.
# ---------------------------------------------------------------------------
if [[ "$MODE" == "check" ]]; then
  PROBLEMS=0

  report_ok() { printf '✅ %s\n' "$1"; }
  report_fail() { printf '❌ %s\n' "$1"; PROBLEMS=$((PROBLEMS + 1)); }

  if declare -f onef_precommit_status &>/dev/null; then
    HOOK_STATUS=$(onef_precommit_status ".github/hooks/pre-commit-dispatcher.sh" ".github/hooks/dod-gate/pre-commit.sh")
    case "$HOOK_STATUS" in
      shim)
        report_ok "pre-commit resolvido pelo Git ($HOOK_DST) e o shim gerenciado do 1flow-sdlc"
        ;;
      symlink-dispatcher)
        report_ok "pre-commit resolvido pelo Git ($HOOK_DST) aponta para o dispatcher gerenciado (symlink)"
        ;;
      symlink-legacy)
        report_fail "pre-commit aponta para a instalacao legada do DoD Gate (precisa migrar: rode sem --check)"
        ;;
      copy-managed)
        report_fail "pre-commit e uma copia legada do dispatcher (efeito tipico de 'ln -s' sem privilegio no Windows) — rode sem --check para migrar para o shim gerenciado"
        ;;
      symlink-unknown|file-unknown)
        report_fail "pre-commit aponta para um destino nao reconhecido — hook de terceiro, nao sera alterado automaticamente"
        ;;
      missing)
        report_fail "pre-commit ausente em $HOOK_DST (telemetria e DoD Gate nunca executam neste clone)"
        ;;
      *)
        report_fail "nao foi possivel determinar o estado do hook pre-commit (${HOOK_STATUS})"
        ;;
    esac
  else
    # Fallback legado (platform.sh ausente): verificacao baseada em symlink.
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
  fi

  for src in "$DISPATCHER_SRC" "$SHIM_SRC" "$COLLECTOR_STEP_SRC" "$COLLECTOR_AGGREGATE_SRC"; do
    if [[ ! -f "$src" ]]; then
      report_fail "arquivo da cadeia ausente: $src"
      continue
    fi
    # bash -n (checagem de sintaxe) no lugar de "[[ -x ]]": o bit +x e um
    # no-op no Windows (NTFS/core.fileMode=false) e nao reflete se o arquivo
    # esta integro.
    if ! bash -n "$src" 2>/dev/null; then
      report_fail "arquivo da cadeia com erro de sintaxe: $src"
      continue
    fi
    if declare -f onef_has_crlf &>/dev/null && onef_has_crlf "$src"; then
      report_fail "arquivo da cadeia com CRLF (pode ter sido commitado por um clone com core.autocrlf=true): $src — rode 'git add --renormalize .'"
      continue
    fi
    report_ok "cadeia presente e integra: $src"
  done

  if ! command -v bash &>/dev/null; then
    report_fail "bash nao encontrado no PATH (necessario para toda a cadeia)"
  fi

  if command -v jq &>/dev/null; then
    report_ok "jq disponivel no PATH"
  else
    report_fail "jq ausente no PATH — coleta de telemetria inoperante (instale: 'winget install jqlang.jq' no Windows, ou o gerenciador de pacotes da sua distro)"
  fi

  if declare -f onef_python &>/dev/null; then
    PYTHON_RESOLVED=$(onef_python || printf '')
    if [[ -n "$PYTHON_RESOLVED" ]]; then
      report_ok "Python funcional resolvido para resolucao de workspaceStorage (${PYTHON_RESOLVED})"
    else
      report_fail "nenhum Python funcional encontrado (python3/python/py -3) — resolucao de workspaceStorage desabilitada (instale: 'winget install Python.Python.3.12' no Windows)"
    fi
  elif command -v python3 &>/dev/null; then
    report_ok "python3 disponivel no PATH"
  else
    report_fail "python3 ausente no PATH — resolucao de workspaceStorage desabilitada"
  fi

  if declare -f tel_ide_storage_root &>/dev/null; then
    IDE_STORAGE_ROOT=$(tel_ide_storage_root)
    if [[ -n "$IDE_STORAGE_ROOT" && -d "$IDE_STORAGE_ROOT" ]]; then
      report_ok "raiz de workspaceStorage do IDE localizada (${IDE_STORAGE_ROOT})"
    else
      printf 'ℹ️  raiz de workspaceStorage do IDE nao localizada (%s) — normal se o VS Code nunca foi aberto nesta maquina\n' "${IDE_STORAGE_ROOT:-desconhecida}"
    fi
  fi

  if [[ -f "${HOME:-/tmp}/.1flow/telemetry/disabled" ]]; then
    printf 'ℹ️  Opt-out permanente ativo nesta maquina (~/.1flow/telemetry/disabled) — instalacao valida, coleta desabilitada deliberadamente\n'
  fi

  if [[ "$PROBLEMS" -gt 0 ]]; then
    printf '\n❌ %d problema(s) encontrado(s). Rode sem --check para instalar/reparar.\n' "$PROBLEMS"
    exit 1
  fi

  printf '\n✅ Instalacao verificada: cadeia completa e integra, Git resolve o hook correto.\n'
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
# pre-commit (coleta) — shim gerenciado (ver platform.sh), com fallback para
# symlink quando a biblioteca de portabilidade nao estiver disponivel.
# ---------------------------------------------------------------------------
mkdir -p "$(dirname "$HOOK_DST")"

if declare -f onef_precommit_status &>/dev/null && declare -f onef_install_precommit_shim &>/dev/null; then
  HOOK_STATUS=$(onef_precommit_status ".github/hooks/pre-commit-dispatcher.sh" ".github/hooks/dod-gate/pre-commit.sh")

  case "$HOOK_STATUS" in
    shim)
      echo "✅ Shim de pre-commit já instalado: $HOOK_DST"
      exit 0
      ;;
    symlink-dispatcher)
      echo "🔄 Migrando symlink existente (dispatcher) para o shim gerenciado..."
      ;;
    symlink-legacy)
      echo "🔄 Migrando instalação anterior do DoD Gate (symlink) para o shim gerenciado..."
      ;;
    copy-managed)
      echo "🔄 Migrando cópia legada do dispatcher (efeito de 'ln -s' sem privilégio no Windows) para o shim gerenciado..."
      ;;
    missing)
      : # segue para instalar
      ;;
    symlink-unknown|file-unknown|*)
      echo "⚠️  Já existe um pre-commit customizado apontando para outro destino em $HOOK_DST"
      echo "   Faça backup antes de substituir:"
      echo "   cp $HOOK_DST ${HOOK_DST}.backup && rm $HOOK_DST"
      exit 1
      ;;
  esac

  if ! onef_install_precommit_shim "$REPO_ROOT"; then
    echo "❌ Falha ao instalar o shim de pre-commit em $HOOK_DST."
    exit 1
  fi
  echo "✅ Shim de pre-commit instalado: $HOOK_DST (exec bash ${DISPATCHER_SRC})"
else
  # Fallback legado (platform.sh ausente): symlink, como antes desta mudança.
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
fi

echo ""
echo "   Ordem de execução:"
echo "   pre-commit  10-usage-telemetry.sh       — nunca bloqueia; materializa .1flow/metrics/*.json"
echo "   pre-commit  15-normalize-1flow-json.sh  — nunca bloqueia; remove BOM/CRLF do DoD/telemetria"
echo "   pre-commit  20-dod-gate.sh              — pode bloquear o commit (Definition of Done)"
echo ""
echo "   A telemetria de uso de IA já está habilitada por padrão (ver README.md)."
echo "   Para desativar permanentemente nesta máquina:"
echo "     mkdir -p ~/.1flow/telemetry && touch ~/.1flow/telemetry/disabled"
echo "   Para desativar (ou pular o DoD Gate) em um único commit:"
echo "     SKIP_USAGE_TELEMETRY=true SKIP_DOD_GATE=true git commit -m \"...\""

