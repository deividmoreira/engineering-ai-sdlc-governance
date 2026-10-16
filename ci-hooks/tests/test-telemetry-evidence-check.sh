#!/bin/bash
# Testes de regressao de ci-hooks/telemetry-evidence-check.sh — sempre
# informativo (exit 0), nunca le fora do diff versionado de um repositorio
# git sintetico e temporario (mktemp -d).
#
# Uso:
#   bash ci-hooks/tests/test-telemetry-evidence-check.sh
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CHECK_SCRIPT="${SCRIPT_DIR}/../telemetry-evidence-check.sh"

FAILURES=0
pass() { printf '  ✅ %s\n' "$1"; }
fail() { printf '  ❌ %s\n' "$1"; FAILURES=$((FAILURES + 1)); }

WORKDIR=$(mktemp -d)
cleanup() { rm -rf "$WORKDIR"; }
trap cleanup EXIT

make_repo_with_base() {
  local dir="$1"
  mkdir -p "$dir"
  git init -q "$dir"
  git -C "$dir" config user.email "test@example.com"
  git -C "$dir" config user.name "Test"
  echo init > "$dir/README.md"
  git -C "$dir" add README.md
  git -C "$dir" commit -q -m init
  # Simula uma branch base "develop" acessivel via origin/develop, igual ao CI real.
  git -C "$dir" branch -q develop
  git -C "$dir" remote add origin "$dir" 2>/dev/null || true
  git -C "$dir" fetch -q origin develop:refs/remotes/origin/develop 2>/dev/null || \
    git -C "$dir" update-ref refs/remotes/origin/develop refs/heads/develop
  git -C "$dir" checkout -q -b feature/test
}

run_check_in() {
  ( cd "$1" && bash "$CHECK_SCRIPT" )
}

echo "== Cenário 1: fora de um repositório Git -> INDETERMINADO, exit 0 =="
NON_GIT_DIR="$WORKDIR/non-git"
mkdir -p "$NON_GIT_DIR"
OUTPUT1=$(cd "$NON_GIT_DIR" && bash "$CHECK_SCRIPT" 2>&1)
EXIT1=$?
if [[ "$EXIT1" -eq 0 ]] && [[ "$OUTPUT1" == *"INDETERMINADO"* ]]; then
  pass "fora de um repositorio git: INDETERMINADO, exit 0"
else
  fail "esperava INDETERMINADO com exit 0 — exit=$EXIT1 output=$OUTPUT1"
fi

echo "== Cenário 2: sem base de diff resolvível -> INDETERMINADO, exit 0 =="
REPO1="$WORKDIR/repo1"
mkdir -p "$REPO1"
git init -q "$REPO1"
git -C "$REPO1" config user.email "test@example.com"
git -C "$REPO1" config user.name "Test"
echo init > "$REPO1/README.md"
git -C "$REPO1" add README.md
git -C "$REPO1" commit -q -m init
OUTPUT2=$(run_check_in "$REPO1" 2>&1)
EXIT2=$?
if [[ "$EXIT2" -eq 0 ]] && [[ "$OUTPUT2" == *"INDETERMINADO"* ]]; then
  pass "sem branch base resolvivel: INDETERMINADO, exit 0"
else
  fail "esperava INDETERMINADO com exit 0 — exit=$EXIT2 output=$OUTPUT2"
fi

echo "== Cenário 3: diff sem arquivo de métricas -> AUSENTE, exit 0 =="
REPO2="$WORKDIR/repo2"
make_repo_with_base "$REPO2"
echo "mudanca qualquer" >> "$REPO2/README.md"
git -C "$REPO2" add README.md
git -C "$REPO2" commit -q -m "mudanca sem telemetria"
OUTPUT3=$(run_check_in "$REPO2" 2>&1)
EXIT3=$?
if [[ "$EXIT3" -eq 0 ]] && [[ "$OUTPUT3" == *"AUSENTE"* ]]; then
  pass "diff sem metrica: AUSENTE, exit 0 (nao infere ausencia de uso de IA)"
else
  fail "esperava AUSENTE com exit 0 — exit=$EXIT3 output=$OUTPUT3"
fi

echo "== Cenário 4: diff com métrica válida (schema 1.0 com blocks) -> VALIDO, exit 0 =="
REPO3="$WORKDIR/repo3"
make_repo_with_base "$REPO3"
mkdir -p "$REPO3/.1flow/metrics"
cat > "$REPO3/.1flow/metrics/feature-test.json" <<'EOF'
{"schemaVersion": "1.0", "blocks": [{"blockId": "b1", "sequence": 1}]}
EOF
git -C "$REPO3" add .1flow/metrics/feature-test.json
git -C "$REPO3" commit -q -m "adiciona metrica valida"
OUTPUT4=$(run_check_in "$REPO3" 2>&1)
EXIT4=$?
if [[ "$EXIT4" -eq 0 ]] && [[ "$OUTPUT4" == *"VALIDO"* ]] && [[ "$OUTPUT4" != *"INVALIDO"* ]]; then
  pass "metrica valida (schema 1.0, com blocks): VALIDO, exit 0"
else
  fail "esperava VALIDO com exit 0 — exit=$EXIT4 output=$OUTPUT4"
fi

echo "== Cenário 5: diff com métrica inválida (schema incompatível) -> INVALIDO, mas ainda exit 0 (nunca bloqueia) =="
REPO4="$WORKDIR/repo4"
make_repo_with_base "$REPO4"
mkdir -p "$REPO4/.1flow/metrics"
cat > "$REPO4/.1flow/metrics/feature-test.json" <<'EOF'
{"schemaVersion": "5.0", "blocks": []}
EOF
git -C "$REPO4" add .1flow/metrics/feature-test.json
git -C "$REPO4" commit -q -m "adiciona metrica de schema antigo"
OUTPUT5=$(run_check_in "$REPO4" 2>&1)
EXIT5=$?
if [[ "$EXIT5" -eq 0 ]] && [[ "$OUTPUT5" == *"INVALIDO"* ]]; then
  pass "metrica invalida (schema incompativel): INVALIDO reportado, mas exit 0 (informativo, nunca bloqueia)"
else
  fail "esperava INVALIDO com exit 0 — exit=$EXIT5 output=$OUTPUT5"
fi

echo ""
if [[ "$FAILURES" -eq 0 ]]; then
  echo "✅ Todos os cenários de test-telemetry-evidence-check.sh passaram."
  exit 0
fi
echo "❌ $FAILURES cenário(s) falharam em test-telemetry-evidence-check.sh."
exit 1
