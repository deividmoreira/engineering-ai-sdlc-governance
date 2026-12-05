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

echo "== Cenário 6: métrica com BOM -> REPROVADO reportado, mas ainda exit 0 (ADR-0009/0011) =="
REPO5="$WORKDIR/repo5"
make_repo_with_base "$REPO5"
mkdir -p "$REPO5/.1flow/metrics"
printf '\xef\xbb\xbf{"schemaVersion": "1.0", "blocks": [{"blockId": "b1", "sequence": 1}]}' > "$REPO5/.1flow/metrics/feature-test.json"
git -C "$REPO5" add .1flow/metrics/feature-test.json
git -C "$REPO5" commit -q -m "adiciona metrica com BOM"
OUTPUT6=$(run_check_in "$REPO5" 2>&1)
EXIT6=$?
if [[ "$EXIT6" -eq 0 ]] && [[ "$OUTPUT6" == *"REPROVADO"* ]]; then
  pass "metrica com BOM: REPROVADO reportado (sinal mais forte), mas exit 0 (nunca bloqueia por si só)"
else
  fail "esperava REPROVADO com exit 0 — exit=$EXIT6 output=$OUTPUT6"
fi

echo "== Cenário 7: métrica com CRLF (sem BOM) -> apenas AVISO, nunca REPROVADO =="
REPO6="$WORKDIR/repo6"
make_repo_with_base "$REPO6"
mkdir -p "$REPO6/.1flow/metrics"
printf '{"schemaVersion": "1.0", "blocks": [{"blockId": "b1", "sequence": 1}]}\r\n' > "$REPO6/.1flow/metrics/feature-test.json"
git -C "$REPO6" add .1flow/metrics/feature-test.json
git -C "$REPO6" commit -q -m "adiciona metrica com CRLF"
OUTPUT7=$(run_check_in "$REPO6" 2>&1)
EXIT7=$?
if [[ "$EXIT7" -eq 0 ]] && [[ "$OUTPUT7" == *"AVISO"* ]] && [[ "$OUTPUT7" != *"REPROVADO:"* ]]; then
  pass "metrica com CRLF (sem BOM): apenas AVISO, nunca REPROVADO"
else
  fail "esperava AVISO (sem REPROVADO:) com exit 0 — exit=$EXIT7 output=$OUTPUT7"
fi

echo "== Cenário 8: docs/reports/dod/*.json com BOM -> REPROVADO; limpo -> OK; sempre exit 0 =="
REPO7="$WORKDIR/repo7"
make_repo_with_base "$REPO7"
mkdir -p "$REPO7/docs/reports/dod"
printf '\xef\xbb\xbf{"finalDecision":"APPROVED"}' > "$REPO7/docs/reports/dod/feature-test.json"
git -C "$REPO7" add docs/reports/dod/feature-test.json
git -C "$REPO7" commit -q -m "adiciona relatorio DoD com BOM"
OUTPUT8=$(run_check_in "$REPO7" 2>&1)
EXIT8=$?
if [[ "$EXIT8" -eq 0 ]] && [[ "$OUTPUT8" == *"REPROVADO"* ]] && [[ "$OUTPUT8" == *"docs/reports/dod"* ]]; then
  pass "relatório do DoD com BOM: REPROVADO reportado, exit 0"
else
  fail "esperava REPROVADO para docs/reports/dod com exit 0 — exit=$EXIT8 output=$OUTPUT8"
fi

echo "== Cenário 9: docs/reports/dod/*.json limpo -> OK, sem REPROVADO/AVISO =="
REPO8="$WORKDIR/repo8"
make_repo_with_base "$REPO8"
mkdir -p "$REPO8/docs/reports/dod"
printf '{"finalDecision":"APPROVED"}' > "$REPO8/docs/reports/dod/feature-test.json"
git -C "$REPO8" add docs/reports/dod/feature-test.json
git -C "$REPO8" commit -q -m "adiciona relatorio DoD limpo"
OUTPUT9=$(run_check_in "$REPO8" 2>&1)
EXIT9=$?
if [[ "$EXIT9" -eq 0 ]] && [[ "$OUTPUT9" == *"OK:"* ]] && [[ "$OUTPUT9" != *"REPROVADO:"* ]] && [[ "$OUTPUT9" != *"AVISO:"* ]]; then
  pass "relatório do DoD limpo (sem BOM/CRLF): OK, exit 0"
else
  fail "esperava OK sem REPROVADO:/AVISO: com exit 0 — exit=$EXIT9 output=$OUTPUT9"
fi

echo ""
if [[ "$FAILURES" -eq 0 ]]; then
  echo "✅ Todos os cenários de test-telemetry-evidence-check.sh passaram."
  exit 0
fi
echo "❌ $FAILURES cenário(s) falharam em test-telemetry-evidence-check.sh."
exit 1
