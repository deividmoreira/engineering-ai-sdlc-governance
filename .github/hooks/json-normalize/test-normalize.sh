#!/bin/bash
# 1Flow — testes de regressão do normalizador de JSON do DoD/telemetria
# (.github/hooks/json-normalize/normalize.sh). Cria um repositório git
# temporário (mktemp -d) e exercita o script real via commits reais —
# nunca toca o repositório onde os testes rodam.
#
# Uso:
#   bash .github/hooks/json-normalize/test-normalize.sh
#
# Exit code 0 se todos os cenários passarem, 1 caso contrário.

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
NORMALIZE_SH="${SCRIPT_DIR}/normalize.sh"

if ! command -v jq &>/dev/null; then
  echo "SKIP: jq ausente — alguns cenários de validação de JSON serão pulados"
fi

FAILURES=0
pass() { printf '  ✅ %s\n' "$1"; }
fail() { printf '  ❌ %s\n' "$1"; FAILURES=$((FAILURES + 1)); }

WORK_DIR=$(mktemp -d)
cleanup() { rm -rf "$WORK_DIR"; }
trap cleanup EXIT

make_repo() {
  local dir="$1"
  mkdir -p "$dir"
  git init -q "$dir"
  git -C "$dir" config user.email "test@example.com"
  git -C "$dir" config user.name "Test"
}

# Copia o script normalizador e a lib de portabilidade para dentro do repo de
# teste, no mesmo layout relativo de produção
# (.github/hooks/json-normalize/normalize.sh + .github/hooks/lib/platform.sh),
# para que ele resolva os caminhos exatamente como em um repositório real.
install_normalizer() {
  local repo="$1"
  mkdir -p "$repo/.github/hooks/json-normalize" "$repo/.github/hooks/lib"
  cp "$NORMALIZE_SH" "$repo/.github/hooks/json-normalize/normalize.sh"
  cp "${SCRIPT_DIR}/../lib/platform.sh" "$repo/.github/hooks/lib/platform.sh"
  chmod +x "$repo/.github/hooks/json-normalize/normalize.sh" "$repo/.github/hooks/lib/platform.sh"
}

run_normalizer() {
  local repo="$1"
  ( cd "$repo" && bash .github/hooks/json-normalize/normalize.sh )
}

echo "=== Testes: hooks/json-normalize/normalize.sh ==="

# ---------------------------------------------------------------------------
# Cenário 1 — BOM em .1flow/metrics/*.json staged é removido e re-stageado.
# ---------------------------------------------------------------------------
test_removes_bom_from_staged_metrics() {
  local repo="$WORK_DIR/repo1"
  make_repo "$repo"
  install_normalizer "$repo"
  mkdir -p "$repo/.1flow/metrics"
  printf '\xef\xbb\xbf{"a":1}' > "$repo/.1flow/metrics/feature-x.json"
  git -C "$repo" add .1flow/metrics/feature-x.json .github

  run_normalizer "$repo" >/dev/null 2>&1

  local staged_blob
  staged_blob=$(git -C "$repo" show ":.1flow/metrics/feature-x.json" 2>/dev/null)
  local head3
  head3=$(head -c 3 "$repo/.1flow/metrics/feature-x.json" | od -An -tx1 | tr -d ' \n')

  if [[ "$head3" != "efbbbf" ]] && [[ "$staged_blob" == '{"a":1}' ]]; then
    pass "BOM removido do arquivo de métricas e re-stageado no índice"
  else
    fail "BOM não removido/re-stageado corretamente (head3='$head3' staged='$staged_blob')"
  fi
}

# ---------------------------------------------------------------------------
# Cenário 2 — CRLF em docs/reports/dod/*.json staged é removido e re-stageado.
# ---------------------------------------------------------------------------
test_removes_crlf_from_staged_dod() {
  local repo="$WORK_DIR/repo2"
  make_repo "$repo"
  install_normalizer "$repo"
  mkdir -p "$repo/docs/reports/dod"
  printf '{"finalDecision":"APPROVED"}\r\n' > "$repo/docs/reports/dod/feature-y.json"
  git -C "$repo" add docs/reports/dod/feature-y.json .github

  run_normalizer "$repo" >/dev/null 2>&1

  local cr_count
  cr_count=$(LC_ALL=C grep -c $'\r' "$repo/docs/reports/dod/feature-y.json" 2>/dev/null)
  local staged_blob
  staged_blob=$(git -C "$repo" show ":docs/reports/dod/feature-y.json" 2>/dev/null)

  if [[ "$cr_count" == "0" ]] && [[ "$staged_blob" != *$'\r'* ]]; then
    pass "CRLF removido do JSON do DoD e re-stageado no índice"
  else
    fail "CRLF não removido/re-stageado corretamente (cr_count='$cr_count')"
  fi
}

# ---------------------------------------------------------------------------
# Cenário 3 — BOM + CRLF juntos no mesmo arquivo.
# ---------------------------------------------------------------------------
test_removes_bom_and_crlf_together() {
  local repo="$WORK_DIR/repo3"
  make_repo "$repo"
  install_normalizer "$repo"
  mkdir -p "$repo/.1flow/metrics"
  printf '\xef\xbb\xbf{"a":1}\r\n' > "$repo/.1flow/metrics/feature-z.json"
  git -C "$repo" add .1flow/metrics/feature-z.json .github

  run_normalizer "$repo" >/dev/null 2>&1

  local content
  content=$(cat "$repo/.1flow/metrics/feature-z.json")
  local head3
  head3=$(head -c 3 "$repo/.1flow/metrics/feature-z.json" | od -An -tx1 | tr -d ' \n')

  if [[ "$content" == '{"a":1}' ]] && [[ "$head3" != "efbbbf" ]]; then
    pass "BOM e CRLF removidos juntos, conteúdo preservado"
  else
    fail "falha ao remover BOM+CRLF juntos (conteudo='$content' head3='$head3')"
  fi
}

# ---------------------------------------------------------------------------
# Cenário 4 — arquivo já limpo não é tocado (sem re-stage desnecessário).
# ---------------------------------------------------------------------------
test_does_not_touch_clean_file() {
  local repo="$WORK_DIR/repo4"
  make_repo "$repo"
  install_normalizer "$repo"
  mkdir -p "$repo/.1flow/metrics"
  printf '{"a":1}' > "$repo/.1flow/metrics/feature-clean.json"
  git -C "$repo" add .1flow/metrics/feature-clean.json .github
  git -C "$repo" commit -q -m "init"

  local mtime_before
  mtime_before=$(date -r "$repo/.1flow/metrics/feature-clean.json" "+%s" 2>/dev/null)

  run_normalizer "$repo" >/dev/null 2>&1

  local mtime_after
  mtime_after=$(date -r "$repo/.1flow/metrics/feature-clean.json" "+%s" 2>/dev/null)

  if [[ "$mtime_before" == "$mtime_after" ]]; then
    pass "arquivo já limpo não é reescrito"
  else
    fail "arquivo já limpo foi reescrito desnecessariamente"
  fi
}

# ---------------------------------------------------------------------------
# Cenário 5 — arquivo com BOM mas alterações NÃO staged não é normalizado
# automaticamente (evita stagear uma edição em andamento do usuário).
# ---------------------------------------------------------------------------
test_skips_file_with_unstaged_changes() {
  local repo="$WORK_DIR/repo5"
  make_repo "$repo"
  install_normalizer "$repo"
  mkdir -p "$repo/.1flow/metrics"
  printf '{"a":1}' > "$repo/.1flow/metrics/feature-partial.json"
  git -C "$repo" add .1flow/metrics/feature-partial.json .github
  git -C "$repo" commit -q -m "init"

  # Introduz BOM + uma mudança NAO staged (working tree diverge do index).
  printf '\xef\xbb\xbf{"a":2}' > "$repo/.1flow/metrics/feature-partial.json"

  run_normalizer "$repo" >/dev/null 2>&1

  local head3
  head3=$(head -c 3 "$repo/.1flow/metrics/feature-partial.json" | od -An -tx1 | tr -d ' \n')
  local staged_blob
  staged_blob=$(git -C "$repo" show ":.1flow/metrics/feature-partial.json" 2>/dev/null)

  if [[ "$head3" == "efbbbf" ]] && [[ "$staged_blob" == '{"a":1}' ]]; then
    pass "arquivo com alteração não staged não foi normalizado nem re-stageado"
  else
    fail "normalizador mexeu em arquivo com alteração não staged (head3='$head3' staged='$staged_blob')"
  fi
}

# ---------------------------------------------------------------------------
# Cenário 6 — normalização que resultaria em JSON inválido é revertida.
# ---------------------------------------------------------------------------
test_reverts_when_result_is_invalid_json() {
  if ! command -v jq &>/dev/null; then
    echo "  SKIP: jq ausente — pulando cenário 6"
    return 0
  fi
  local repo="$WORK_DIR/repo6"
  make_repo "$repo"
  install_normalizer "$repo"
  mkdir -p "$repo/.1flow/metrics"
  # BOM seguido de um valor que NÃO é JSON válido — a remoção de BOM/CR não
  # torna isso válido; o normalizador deve reverter para o conteúdo original.
  printf '\xef\xbb\xbfnao e json valido\r\n' > "$repo/.1flow/metrics/feature-invalid.json"
  git -C "$repo" add .1flow/metrics/feature-invalid.json .github

  local original_blob
  original_blob=$(git -C "$repo" show ":.1flow/metrics/feature-invalid.json" 2>/dev/null)

  run_normalizer "$repo" >/dev/null 2>&1

  local staged_blob
  staged_blob=$(git -C "$repo" show ":.1flow/metrics/feature-invalid.json" 2>/dev/null)

  if [[ "$staged_blob" == "$original_blob" ]]; then
    pass "resultado inválido como JSON é revertido (índice permanece com o conteúdo original)"
  else
    fail "normalizador deveria ter revertido um resultado JSON inválido"
  fi
}

# ---------------------------------------------------------------------------
# Cenário 7 — arquivo fora dos globs monitorados é ignorado.
# ---------------------------------------------------------------------------
test_ignores_file_outside_globs() {
  local repo="$WORK_DIR/repo7"
  make_repo "$repo"
  install_normalizer "$repo"
  mkdir -p "$repo/src"
  printf '\xef\xbb\xbf{"a":1}\r\n' > "$repo/src/other.json"
  git -C "$repo" add src/other.json .github

  run_normalizer "$repo" >/dev/null 2>&1

  local head3
  head3=$(head -c 3 "$repo/src/other.json" | od -An -tx1 | tr -d ' \n')
  if [[ "$head3" == "efbbbf" ]]; then
    pass "arquivo fora dos globs monitorados não é alterado"
  else
    fail "normalizador alterou um arquivo fora do escopo monitorado"
  fi
}

# ---------------------------------------------------------------------------
# Cenário 8 — bypass via SKIP_1FLOW_JSON_NORMALIZE=true.
# ---------------------------------------------------------------------------
test_bypass_env_var() {
  local repo="$WORK_DIR/repo8"
  make_repo "$repo"
  install_normalizer "$repo"
  mkdir -p "$repo/.1flow/metrics"
  printf '\xef\xbb\xbf{"a":1}\r\n' > "$repo/.1flow/metrics/feature-bypass.json"
  git -C "$repo" add .1flow/metrics/feature-bypass.json .github

  ( cd "$repo" && SKIP_1FLOW_JSON_NORMALIZE=true bash .github/hooks/json-normalize/normalize.sh ) >/dev/null 2>&1

  local head3
  head3=$(head -c 3 "$repo/.1flow/metrics/feature-bypass.json" | od -An -tx1 | tr -d ' \n')
  if [[ "$head3" == "efbbbf" ]]; then
    pass "bypass SKIP_1FLOW_JSON_NORMALIZE=true desativa a normalização"
  else
    fail "bypass SKIP_1FLOW_JSON_NORMALIZE=true não foi respeitado"
  fi
}

# ---------------------------------------------------------------------------
# Cenário 9 — o script sempre termina com exit 0 (fail-open), mesmo após
# reverter um arquivo inválido.
# ---------------------------------------------------------------------------
test_always_exits_zero() {
  local repo="$WORK_DIR/repo9"
  make_repo "$repo"
  install_normalizer "$repo"
  mkdir -p "$repo/.1flow/metrics"
  printf '\xef\xbb\xbfnao e json valido' > "$repo/.1flow/metrics/feature-exit.json"
  git -C "$repo" add .1flow/metrics/feature-exit.json .github

  run_normalizer "$repo" >/dev/null 2>&1
  local status=$?

  if [[ "$status" -eq 0 ]]; then
    pass "normalizador sempre termina com exit 0 (fail-open)"
  else
    fail "normalizador deveria sempre terminar com exit 0 (status=$status)"
  fi
}

test_removes_bom_from_staged_metrics
test_removes_crlf_from_staged_dod
test_removes_bom_and_crlf_together
test_does_not_touch_clean_file
test_skips_file_with_unstaged_changes
test_reverts_when_result_is_invalid_json
test_ignores_file_outside_globs
test_bypass_env_var
test_always_exits_zero

echo ""
if [[ $FAILURES -eq 0 ]]; then
  echo "✅ Todos os testes de json-normalize/normalize.sh passaram."
  exit 0
else
  echo "❌ $FAILURES teste(s) falharam em json-normalize/normalize.sh."
  exit 1
fi
