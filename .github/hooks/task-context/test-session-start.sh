#!/bin/bash
# Task Context Discovery — testes de regressão do hook session-start.sh
# Cobre: identidade multi-root (repo/worktree/HEAD), sinalizacao de checkpoint
# sibling, divergencia de branch e ausencia de contexto (ADR-0004).
#
# Cria repositorios git FALSOS via mktemp -d — nunca toca a maquina real do
# desenvolvedor. Segue o padrao de .github/hooks/usage-telemetry/test-aggregate.sh.
#
# Uso:
#   bash .github/hooks/task-context/test-session-start.sh
#
# Exit code 0 se todos os cenarios passarem, 1 caso contrario.

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HOOK="$SCRIPT_DIR/session-start.sh"

FAILURES=0
pass() { printf '  \xe2\x9c\x85 %s\n' "$1"; }
fail() { printf '  \xe2\x9d\x8c %s\n' "$1"; FAILURES=$((FAILURES + 1)); }

assert_contains() {
  local haystack="$1" needle="$2" label="$3"
  if [[ "$haystack" == *"$needle"* ]]; then
    pass "$label"
  else
    fail "$label (esperado conter: $needle)"
  fi
}

assert_not_contains() {
  local haystack="$1" needle="$2" label="$3"
  if [[ "$haystack" != *"$needle"* ]]; then
    pass "$label"
  else
    fail "$label (nao deveria conter: $needle)"
  fi
}

TMP_ROOT=$(mktemp -d)
cleanup() { rm -rf "$TMP_ROOT"; }
trap cleanup EXIT

# Isola de config git global do desenvolvedor (gpgsign, hooksPath corporativo,
# etc.) para que os commits sinteticos nunca dependam ou disparem nada real.
export HOME="$TMP_ROOT/fake-home"
mkdir -p "$HOME"
export GIT_CONFIG_GLOBAL="$TMP_ROOT/fake-home/.gitconfig-empty"
: > "$GIT_CONFIG_GLOBAL"

make_repo_with_context() {
  local dir="$1" jira_key="$2" branch="$3"
  mkdir -p "$dir"
  git init -q "$dir"
  git -C "$dir" config user.email "test@example.com"
  git -C "$dir" config user.name "Test"
  git -C "$dir" config commit.gpgsign false
  git -C "$dir" config core.hooksPath /dev/null
  git -C "$dir" checkout -q -b "$branch" 2>/dev/null || git -C "$dir" switch -q -c "$branch"
  mkdir -p "$dir/docs/contexts/task/FEATURE-KEY"
  cat > "$dir/docs/contexts/task/FEATURE-KEY/${jira_key}-task.context.md" << CTX
# [${jira_key}]
- **Branch:** \`${branch}\`
CTX
  git -C "$dir" add -A
  git -C "$dir" commit -q -m init
}

echo "== Cenario 1: contexto aprovado, sem checkpoint =="
REPO1="$TMP_ROOT/repo-one"
make_repo_with_context "$REPO1" "LBCO-927" "feature/LBCO-927"
OUTPUT1=$(cd "$REPO1" && bash "$HOOK")
assert_contains "$OUTPUT1" "CONTEXTO DA TASK DETECTADO" "cenario1: detecta contexto"
assert_contains "$OUTPUT1" "repo-one" "cenario1: emite nome do repo"
assert_contains "$OUTPUT1" "Checkpoint: nenhum" "cenario1: sinaliza ausencia de checkpoint"

echo "== Cenario 2: checkpoint sibling existente =="
echo "# checkpoint" > "$REPO1/docs/contexts/task/FEATURE-KEY/LBCO-927-checkpoint.md"
OUTPUT2=$(cd "$REPO1" && bash "$HOOK")
assert_contains "$OUTPUT2" "Checkpoint: existente" "cenario2: sinaliza checkpoint existente"
assert_contains "$OUTPUT2" "LBCO-927-checkpoint.md" "cenario2: caminho do checkpoint no output"

echo "== Cenario 3: dois repositorios com a mesma branch — isolamento de path por cwd =="
# NOTA: este cenario valida que o HOOK (shell puro, sem estado entre processos)
# nao vaza checkpoint entre repos via filesystem/cwd. A regra de invalidacao de
# cache por repo/worktree/head_sha do ADR-0004 e responsabilidade do AGENTE
# (leitura/escrita de /memories/session/task-context.md), nao deste script —
# nao ha teste de shell equivalente para essa parte (vive no protocolo do
# SKILL.md, seguido pelo LLM).
REPO2="$TMP_ROOT/repo-two"
make_repo_with_context "$REPO2" "LBCO-927" "feature/LBCO-927"
OUTPUT3=$(cd "$REPO2" && bash "$HOOK")
assert_contains "$OUTPUT3" "repo-two" "cenario3: repo2 emite seu proprio nome"
assert_not_contains "$OUTPUT3" "Checkpoint: existente" "cenario3: repo2 nao enxerga o checkpoint do repo1 (isolamento por cwd, nao por cache de agente)"

echo "== Cenario 4: branch sem contexto (fail-open, nenhum) =="
git -C "$REPO1" checkout -q -b feature/LBCO-999
OUTPUT4=$(cd "$REPO1" && bash "$HOOK")
assert_contains "$OUTPUT4" "Nenhum contexto de task encontrado" "cenario4: mensagem de fail-open"
assert_contains "$OUTPUT4" "repo-one" "cenario4: ainda emite identidade do repo mesmo sem contexto"

echo "== Cenario 5: HEAD_SHA muda entre commits (nao invalida nivel/status) =="
HEAD_BEFORE=$(git -C "$REPO1" rev-parse --short HEAD)
git -C "$REPO1" checkout -q feature/LBCO-927
echo "mudanca" >> "$REPO1/docs/contexts/task/FEATURE-KEY/LBCO-927-task.context.md"
git -C "$REPO1" add -A && git -C "$REPO1" commit -q -m "novo commit"
HEAD_AFTER=$(git -C "$REPO1" rev-parse --short HEAD)
OUTPUT5=$(cd "$REPO1" && bash "$HOOK")
assert_contains "$OUTPUT5" "$HEAD_AFTER" "cenario5: HEAD_SHA atualizado apos novo commit"
if [[ "$HEAD_BEFORE" != "$HEAD_AFTER" ]]; then
  pass "cenario5: HEAD mudou entre cenarios (pre-condicao valida)"
else
  fail "cenario5: HEAD nao mudou — cenario nao testa o que deveria"
fi

echo "== Cenario 6: fora de repo git (fail-open silencioso) =="
NO_GIT_DIR=$(mktemp -d)
OUTPUT6=$(cd "$NO_GIT_DIR" && bash "$HOOK")
rm -rf "$NO_GIT_DIR"
if [[ -z "$OUTPUT6" ]]; then
  pass "cenario6: nenhuma saida fora de repo git"
else
  fail "cenario6: deveria encerrar silenciosamente fora de um repo git"
fi

echo ""
if [[ "$FAILURES" -eq 0 ]]; then
  echo "TODOS OS CENARIOS PASSARAM"
  exit 0
else
  echo "$FAILURES cenario(s) falharam"
  exit 1
fi
