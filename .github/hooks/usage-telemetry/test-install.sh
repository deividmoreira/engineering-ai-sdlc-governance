#!/bin/bash
# 1Flow Usage Telemetry — testes de regressão de install.sh (instalação e
# verificação dos Git hooks, ver docs/adr/0009-instalacao-verificavel-de-hooks.md).
#
# Cada cenário opera em um repositório Git temporário e sintético
# (mktemp -d), com uma cópia de .github/hooks copiada do checkout real — nunca
# toca o repositório deste checkout nem a máquina real do desenvolvedor.
#
# Uso:
#   bash .github/hooks/usage-telemetry/test-install.sh
#
# Exit code 0 se todos os cenários passarem, 1 caso contrário.

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HOOKS_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

FAILURES=0
pass() { printf '  ✅ %s\n' "$1"; }
fail() { printf '  ❌ %s\n' "$1"; FAILURES=$((FAILURES + 1)); }

WORKDIR=$(mktemp -d)
cleanup() { rm -rf "$WORKDIR"; }
trap cleanup EXIT

# make_repo <dir>: repo git real com a cadeia de hooks copiada do checkout atual.
make_repo() {
  local dir="$1"
  mkdir -p "$dir/.github/hooks"
  git init -q "$dir"
  git -C "$dir" config user.email "test@example.com"
  git -C "$dir" config user.name "Test"
  cp -R "$HOOKS_ROOT/usage-telemetry" "$dir/.github/hooks/usage-telemetry"
  cp "$HOOKS_ROOT/pre-commit-dispatcher.sh" "$dir/.github/hooks/pre-commit-dispatcher.sh"
  mkdir -p "$dir/.github/hooks/pre-commit.d"
  cp "$HOOKS_ROOT/pre-commit.d/10-usage-telemetry.sh" "$dir/.github/hooks/pre-commit.d/10-usage-telemetry.sh"
  cp "$HOOKS_ROOT/dod-gate/pre-commit.sh" "$dir/.github/hooks/pre-commit.d/20-dod-gate.sh" 2>/dev/null || true
  echo init > "$dir/README.md"
  git -C "$dir" add README.md .github
  git -C "$dir" commit -q -m init
}

install_in() { ( cd "$1" && bash .github/hooks/usage-telemetry/install.sh ); }
check_in() { ( cd "$1" && bash .github/hooks/usage-telemetry/install.sh --check ); }

echo "== Cenário 1: --check antes de instalar reporta ausência e exit 1, sem escrever nada =="
REPO1="$WORKDIR/repo1"
make_repo "$REPO1"
check_in "$REPO1" >/tmp/t-install-c1.log 2>&1
CHECK1_EXIT=$?
if [[ "$CHECK1_EXIT" -eq 1 ]] && [[ ! -e "$REPO1/.git/hooks/pre-commit" ]]; then
  pass "--check sem instalação prévia: exit 1 e nenhum hook criado"
else
  fail "esperava exit 1 e ausência de .git/hooks/pre-commit — exit=$CHECK1_EXIT $(cat /tmp/t-install-c1.log)"
fi

echo "== Cenário 2: instalação limpa cria o symlink correto, exit 0 =="
install_in "$REPO1" >/tmp/t-install-c2.log 2>&1
INSTALL1_EXIT=$?
HOOK_TARGET=$(readlink "$REPO1/.git/hooks/pre-commit" 2>/dev/null || printf '')
if [[ "$INSTALL1_EXIT" -eq 0 ]] && [[ "$HOOK_TARGET" == "../../.github/hooks/pre-commit-dispatcher.sh" ]]; then
  pass "instalação limpa: exit 0, symlink aponta para o dispatcher"
else
  fail "instalação limpa falhou — exit=$INSTALL1_EXIT target='$HOOK_TARGET'"
fi

echo "== Cenário 3: --check após instalar reporta sucesso, exit 0 =="
check_in "$REPO1" >/tmp/t-install-c3.log 2>&1
CHECK2_EXIT=$?
if [[ "$CHECK2_EXIT" -eq 0 ]]; then
  pass "--check após instalação válida: exit 0"
else
  fail "esperava exit 0 após instalação válida — exit=$CHECK2_EXIT $(cat /tmp/t-install-c3.log)"
fi

echo "== Cenário 4: reinstalar é idempotente (não duplica, não altera o alvo) =="
install_in "$REPO1" >/tmp/t-install-c4.log 2>&1
INSTALL2_EXIT=$?
HOOK_TARGET_AFTER=$(readlink "$REPO1/.git/hooks/pre-commit" 2>/dev/null || printf '')
if [[ "$INSTALL2_EXIT" -eq 0 ]] && [[ "$HOOK_TARGET_AFTER" == "$HOOK_TARGET" ]]; then
  pass "segunda instalação é idempotente (mesmo alvo, exit 0)"
else
  fail "segunda instalação não foi idempotente — exit=$INSTALL2_EXIT target='$HOOK_TARGET_AFTER'"
fi

echo "== Cenário 5: hook de terceiro (arquivo customizado) nunca é sobrescrito =="
REPO2="$WORKDIR/repo2"
make_repo "$REPO2"
cat > "$REPO2/.git/hooks/pre-commit" <<'EOF'
#!/bin/bash
echo "hook de terceiro"
EOF
chmod +x "$REPO2/.git/hooks/pre-commit"
CUSTOM_HOOK_BEFORE=$(cat "$REPO2/.git/hooks/pre-commit")
install_in "$REPO2" >/tmp/t-install-c5.log 2>&1
INSTALL3_EXIT=$?
CUSTOM_HOOK_AFTER=$(cat "$REPO2/.git/hooks/pre-commit")
if [[ "$INSTALL3_EXIT" -ne 0 ]] && [[ "$CUSTOM_HOOK_BEFORE" == "$CUSTOM_HOOK_AFTER" ]]; then
  pass "hook de terceiro (arquivo customizado) preservado — instalação recusa com exit != 0"
else
  fail "hook de terceiro foi alterado ou a instalação não recusou — exit=$INSTALL3_EXIT"
fi
check_in "$REPO2" >/tmp/t-install-c5b.log 2>&1
CHECK3_EXIT=$?
if [[ "$CHECK3_EXIT" -ne 0 ]]; then
  pass "--check também reporta o conflito do hook de terceiro (exit != 0)"
else
  fail "--check deveria reportar falha para hook de terceiro customizado"
fi

echo "== Cenário 6: symlink apontando para destino desconhecido (não gerenciado) é preservado =="
REPO3="$WORKDIR/repo3"
make_repo "$REPO3"
ln -sf "../../some/other/foreign-hook.sh" "$REPO3/.git/hooks/pre-commit"
install_in "$REPO3" >/tmp/t-install-c6.log 2>&1
INSTALL4_EXIT=$?
FOREIGN_TARGET_AFTER=$(readlink "$REPO3/.git/hooks/pre-commit" 2>/dev/null || printf '')
if [[ "$INSTALL4_EXIT" -ne 0 ]] && [[ "$FOREIGN_TARGET_AFTER" == "../../some/other/foreign-hook.sh" ]]; then
  pass "symlink de terceiro (destino desconhecido) preservado — instalação recusa com exit != 0"
else
  fail "symlink de terceiro foi alterado ou a instalação não recusou — exit=$INSTALL4_EXIT target='$FOREIGN_TARGET_AFTER'"
fi

echo "== Cenário 7: migração do hook legado do DoD Gate preserva o bloqueio (exit 0) =="
REPO4="$WORKDIR/repo4"
make_repo "$REPO4"
ln -sf "../../.github/hooks/dod-gate/pre-commit.sh" "$REPO4/.git/hooks/pre-commit"
install_in "$REPO4" >/tmp/t-install-c7.log 2>&1
INSTALL5_EXIT=$?
MIGRATED_TARGET=$(readlink "$REPO4/.git/hooks/pre-commit" 2>/dev/null || printf '')
if [[ "$INSTALL5_EXIT" -eq 0 ]] && [[ "$MIGRATED_TARGET" == "../../.github/hooks/pre-commit-dispatcher.sh" ]]; then
  pass "symlink legado do DoD Gate migrado para o dispatcher, exit 0"
else
  fail "migração do hook legado falhou — exit=$INSTALL5_EXIT target='$MIGRATED_TARGET'"
fi

echo "== Cenário 8: core.hooksPath customizado — instalação recusa e nunca escreve em .git/hooks =="
REPO5="$WORKDIR/repo5"
make_repo "$REPO5"
mkdir -p "$WORKDIR/custom-hooks-dir"
git -C "$REPO5" config core.hooksPath "$WORKDIR/custom-hooks-dir"
install_in "$REPO5" >/tmp/t-install-c8.log 2>&1
INSTALL6_EXIT=$?
if [[ "$INSTALL6_EXIT" -ne 0 ]] && [[ ! -e "$REPO5/.git/hooks/pre-commit" ]] && [[ -z "$(ls -A "$WORKDIR/custom-hooks-dir" 2>/dev/null)" ]]; then
  pass "core.hooksPath customizado: instalação recusa (exit != 0) e não escreve em .git/hooks nem no diretório customizado"
else
  fail "core.hooksPath customizado deveria recusar sem escrever nada — exit=$INSTALL6_EXIT $(cat /tmp/t-install-c8.log)"
fi
check_in "$REPO5" >/tmp/t-install-c8b.log 2>&1
CHECK4_EXIT=$?
if [[ "$CHECK4_EXIT" -ne 0 ]]; then
  pass "--check também reporta core.hooksPath customizado como não suportado (exit != 0)"
else
  fail "--check deveria reportar falha para core.hooksPath customizado"
fi

echo "== Cenário 9: dispatcher ausente (checkout corrompido/parcial) falha de forma explícita, sem escrever =="
REPO6="$WORKDIR/repo6"
make_repo "$REPO6"
rm -f "$REPO6/.github/hooks/pre-commit-dispatcher.sh"
install_in "$REPO6" >/tmp/t-install-c9.log 2>&1
INSTALL7_EXIT=$?
if [[ "$INSTALL7_EXIT" -ne 0 ]] && [[ ! -e "$REPO6/.git/hooks/pre-commit" ]]; then
  pass "dispatcher ausente: instalação falha explicitamente sem criar hook parcial"
else
  fail "instalação deveria falhar com dispatcher ausente — exit=$INSTALL7_EXIT"
fi

echo "== Cenário 10: worktree — hooks são compartilhados com o repositório principal =="
REPO7="$WORKDIR/repo7"
make_repo "$REPO7"
WORKTREE_DIR="$WORKDIR/repo7-worktree"
if git -C "$REPO7" worktree add -q -b feature/worktree-check "$WORKTREE_DIR" >/tmp/t-install-c10-setup.log 2>&1; then
  install_in "$WORKTREE_DIR" >/tmp/t-install-c10.log 2>&1
  INSTALL8_EXIT=$?
  SHARED_TARGET=$(readlink "$REPO7/.git/hooks/pre-commit" 2>/dev/null || printf '')
  if [[ "$INSTALL8_EXIT" -eq 0 ]] && [[ -n "$SHARED_TARGET" ]]; then
    pass "instalação a partir de um worktree escreve no diretório de hooks compartilhado do repositório principal"
  else
    fail "instalação a partir de worktree não escreveu no hooks compartilhado — exit=$INSTALL8_EXIT target='$SHARED_TARGET' $(cat /tmp/t-install-c10.log)"
  fi
  check_in "$WORKTREE_DIR" >/tmp/t-install-c10b.log 2>&1
  CHECK5_EXIT=$?
  if [[ "$CHECK5_EXIT" -eq 0 ]]; then
    pass "--check a partir do worktree enxerga a mesma instalação compartilhada (exit 0)"
  else
    fail "--check a partir do worktree deveria enxergar a instalação compartilhada — exit=$CHECK5_EXIT $(cat /tmp/t-install-c10b.log)"
  fi
else
  echo "  SKIP: git worktree não suportado neste ambiente"
fi

echo ""
if [[ "$FAILURES" -eq 0 ]]; then
  echo "✅ Todos os cenários de test-install.sh passaram."
  exit 0
fi
echo "❌ $FAILURES cenário(s) falharam em test-install.sh."
exit 1
