#!/bin/bash
# 1Flow — testes de regressão dos agent hooks (guards/dod-gate) simulando o
# Windows em macOS/Linux: stub de `jq` que emite CRLF (sem suporte a `-b`,
# reproduzindo jq.exe < 1.6) e `uname` reportando MINGW. Confirma que, com
# .github/hooks/lib/platform.sh carregado, a extração de TOOL_NAME/filePath
# não quebra por causa do \r (ver docs/adr/0012-suporte-windows-hooks.md).
#
# Uso:
#   bash .github/hooks/test-guards.sh
#
# Exit code 0 se todos os cenários passarem, 1 caso contrário.

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

FAILURES=0
pass() { printf '  ✅ %s\n' "$1"; }
fail() { printf '  ❌ %s\n' "$1"; FAILURES=$((FAILURES + 1)); }

WORK_DIR=$(mktemp -d)
cleanup() { rm -rf "$WORK_DIR"; }
trap cleanup EXIT

# jq stub: nao aceita "-b" (simula jq < 1.6 no Windows) e sempre emite CRLF,
# reproduzindo o comportamento real do jq.exe sem o wrapper de platform.sh.
STUB_DIR="$WORK_DIR/stub-windows-jq"
mkdir -p "$STUB_DIR"
cat > "$STUB_DIR/uname" <<'EOF'
#!/bin/sh
echo "MINGW64_NT-10.0"
EOF
chmod +x "$STUB_DIR/uname"

cat > "$STUB_DIR/jq" <<'JQEOF'
#!/bin/sh
for a in "$@"; do
  if [ "$a" = "-b" ]; then
    exit 2
  fi
done
# jq real continua no PATH do sistema (procurado explicitamente, nunca via
# recursao do proprio stub) — delega a filtragem de verdade e so adiciona CRLF.
REAL_JQ="$(command -v jq.real 2>/dev/null)"
if [ -z "$REAL_JQ" ]; then
  exit 1
fi
out=$("$REAL_JQ" "$@")
status=$?
printf '%s\r\n' "$out"
exit $status
JQEOF
chmod +x "$STUB_DIR/jq"

REAL_JQ_PATH="$(command -v jq 2>/dev/null)"
if [[ -z "$REAL_JQ_PATH" ]]; then
  echo "SKIP: jq ausente no sistema — pulando test-guards.sh (stub depende do jq real)"
  exit 0
fi
ln -sf "$REAL_JQ_PATH" "$STUB_DIR/jq.real"

run_hook_with_windows_stub() {
  local script="$1"
  shift
  ( cd "$WORK_DIR" && PATH="$STUB_DIR:$PATH" bash "$script" "$@" )
}

echo "=== Testes: agent hooks com jq CRLF simulado (Windows) ==="

# ---------------------------------------------------------------------------
# Cenário 1 — dod-gate/track-edit.sh: marca .dod-pending e registra o arquivo
# editado SEM CR residual, mesmo com jq emitindo CRLF.
# ---------------------------------------------------------------------------
test_track_edit_sem_cr_residual() {
  git init -q "$WORK_DIR" >/dev/null 2>&1
  local input='{"toolName":"replace_string_in_file","tool_input":{"filePath":"src/Foo.java"}}'

  printf '%s' "$input" | run_hook_with_windows_stub "${SCRIPT_DIR}/dod-gate/track-edit.sh" >/dev/null 2>&1

  local pending_exists="false"
  [[ -f "$WORK_DIR/.git/.dod-pending" ]] && pending_exists="true"

  local edited_file=""
  [[ -f "$WORK_DIR/.git/.dod-edited-files" ]] && edited_file=$(cat "$WORK_DIR/.git/.dod-edited-files")

  if [[ "$pending_exists" == "true" ]] && [[ "$edited_file" == "src/Foo.java" ]]; then
    pass "track-edit.sh: .dod-pending marcado e filePath registrado sem CR residual (jq CRLF simulado)"
  else
    fail "track-edit.sh: pending=$pending_exists edited_file='$edited_file' (esperado 'src/Foo.java', sem \\r)"
  fi
}

# ---------------------------------------------------------------------------
# Cenário 2 — pre-tool-use-guard-dispatcher.sh: TOOL_NAME extraído via jq com
# CRLF simulado ainda casa com o filtro de ferramentas de edição.
# ---------------------------------------------------------------------------
test_dispatcher_tool_name_sem_cr_residual() {
  mkdir -p "$WORK_DIR/.github/hooks"
  cp "${SCRIPT_DIR}/pre-tool-use-guard-dispatcher.sh" "$WORK_DIR/.github/hooks/pre-tool-use-guard-dispatcher.sh"
  mkdir -p "$WORK_DIR/.github/hooks/lib"
  cp "${SCRIPT_DIR}/lib/platform.sh" "$WORK_DIR/.github/hooks/lib/platform.sh"
  mkdir -p "$WORK_DIR/.github/hooks/coverage-guard"
  cp "${SCRIPT_DIR}/coverage-guard/check-file-edit.sh" "$WORK_DIR/.github/hooks/coverage-guard/check-file-edit.sh"

  local input='{"toolName":"replace_string_in_file","filePath":"src/Foo.java"}'
  local output
  output=$(printf '%s' "$input" | run_hook_with_windows_stub "$WORK_DIR/.github/hooks/pre-tool-use-guard-dispatcher.sh")
  local status=$?

  if [[ $status -eq 0 ]] && [[ "$output" == *"COVERAGE GUARD"* ]]; then
    pass "pre-tool-use-guard-dispatcher.sh: guard dispara mesmo com jq CRLF simulado"
  else
    fail "pre-tool-use-guard-dispatcher.sh: guard deveria disparar com jq CRLF simulado (status=$status)"
  fi
}

test_track_edit_sem_cr_residual
test_dispatcher_tool_name_sem_cr_residual

echo ""
if [[ $FAILURES -eq 0 ]]; then
  echo "✅ Todos os testes de agent hooks (Windows simulado) passaram."
  exit 0
else
  echo "❌ $FAILURES teste(s) falharam em test-guards.sh."
  exit 1
fi
