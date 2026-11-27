#!/bin/bash
# 1Flow — testes de regressão da biblioteca de portabilidade compartilhada
# (.github/hooks/lib/platform.sh). Simula o cenário Windows em macOS/Linux via
# stubs de PATH (uname/jq/python3 falsos) — nunca precisa de uma máquina
# Windows real para validar a lógica de detecção e dos wrappers.
#
# Uso:
#   bash .github/hooks/lib/test-platform.sh
#
# Exit code 0 se todos os cenários passarem, 1 caso contrário.

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLATFORM_SH="${SCRIPT_DIR}/platform.sh"

FAILURES=0
pass() { printf '  ✅ %s\n' "$1"; }
fail() { printf '  ❌ %s\n' "$1"; FAILURES=$((FAILURES + 1)); }

WORK_DIR=$(mktemp -d)
cleanup() { rm -rf "$WORK_DIR"; }
trap cleanup EXIT

# ---------------------------------------------------------------------------
# Cenário 1 — onef_is_windows: falso no SO real de CI (macOS/Linux), nunca
# deve quebrar quando uname não existir.
# ---------------------------------------------------------------------------
test_is_windows_false_on_native_os() {
  ( source "$PLATFORM_SH"
    if onef_is_windows; then
      exit 1
    fi
    exit 0
  )
  if [[ $? -eq 0 ]]; then
    pass "onef_is_windows: falso no SO nativo de CI"
  else
    fail "onef_is_windows: deveria ser falso no SO nativo de CI"
  fi
}

# ---------------------------------------------------------------------------
# Cenário 2 — onef_is_windows: verdadeiro com uname simulando MINGW/MSYS.
# ---------------------------------------------------------------------------
test_is_windows_true_with_stub() {
  local stub_dir="$WORK_DIR/stub-uname"
  mkdir -p "$stub_dir"
  cat > "$stub_dir/uname" <<'EOF'
#!/bin/sh
echo "MINGW64_NT-10.0"
EOF
  chmod +x "$stub_dir/uname"

  (
    export PATH="$stub_dir:$PATH"
    source "$PLATFORM_SH"
    onef_is_windows
  )
  if [[ $? -eq 0 ]]; then
    pass "onef_is_windows: verdadeiro com uname MINGW64_NT simulado"
  else
    fail "onef_is_windows: deveria ser verdadeiro com uname MINGW64_NT simulado"
  fi
}

# ---------------------------------------------------------------------------
# Cenário 3 — wrapper de jq: em SO nativo (não-Windows), a função jq não é
# definida — o binário real do PATH deve ser usado sem alteração.
# ---------------------------------------------------------------------------
test_jq_wrapper_not_defined_outside_windows() {
  if ! command -v jq &>/dev/null; then
    echo "  SKIP: jq ausente — pulando cenário 3"
    return 0
  fi
  (
    source "$PLATFORM_SH"
    if declare -f jq &>/dev/null; then
      exit 1
    fi
    exit 0
  )
  if [[ $? -eq 0 ]]; then
    pass "wrapper de jq: nao definido fora do Windows"
  else
    fail "wrapper de jq: nao deveria sombrear jq fora do Windows"
  fi
}

# ---------------------------------------------------------------------------
# Cenário 4 — wrapper de jq: no Windows simulado, remove CRLF da saída de um
# jq stub que emite \r\n (reproduz jq.exe sem suporte a -b).
# ---------------------------------------------------------------------------
test_jq_wrapper_strips_crlf_on_windows() {
  local stub_dir="$WORK_DIR/stub-jq-crlf"
  mkdir -p "$stub_dir"
  cat > "$stub_dir/uname" <<'EOF'
#!/bin/sh
echo "MINGW64_NT-10.0"
EOF
  chmod +x "$stub_dir/uname"
  # jq falso: nao aceita -b (simula versao < 1.6) e sempre emite CRLF.
  cat > "$stub_dir/jq" <<'EOF'
#!/bin/sh
for a in "$@"; do
  if [ "$a" = "-b" ]; then
    exit 2
  fi
done
printf 'valor\r\n'
EOF
  chmod +x "$stub_dir/jq"

  local out status
  out=$(
    export PATH="$stub_dir:$PATH"
    source "$PLATFORM_SH"
    jq -r '.x'
  )
  status=$?

  if [[ "$out" != *$'\r'* && $status -eq 0 ]]; then
    pass "wrapper de jq: remove CRLF quando -b nao e suportado"
  else
    fail "wrapper de jq: deveria remover CRLF (saida='$out' status=$status)"
  fi
}

# ---------------------------------------------------------------------------
# Cenário 5 — wrapper de jq: usa "-b" quando o jq stub o suporta, sem filtrar
# nada (o jq real resolve a codificação).
# ---------------------------------------------------------------------------
test_jq_wrapper_uses_binary_flag_when_supported() {
  local stub_dir="$WORK_DIR/stub-jq-binary"
  mkdir -p "$stub_dir"
  cat > "$stub_dir/uname" <<'EOF'
#!/bin/sh
echo "MINGW64_NT-10.0"
EOF
  chmod +x "$stub_dir/uname"
  cat > "$stub_dir/jq" <<'EOF'
#!/bin/sh
got_b=0
for a in "$@"; do
  if [ "$a" = "-b" ]; then
    got_b=1
  fi
done
if [ "$got_b" = "1" ]; then
  printf 'ok-binario'
else
  printf 'sem-binario'
fi
EOF
  chmod +x "$stub_dir/jq"

  local out
  out=$(
    export PATH="$stub_dir:$PATH"
    source "$PLATFORM_SH"
    jq '.'
  )

  if [[ "$out" == "ok-binario" ]]; then
    pass "wrapper de jq: usa -b quando suportado"
  else
    fail "wrapper de jq: deveria usar -b quando suportado (saida='$out')"
  fi
}

# ---------------------------------------------------------------------------
# Cenário 6 — onef_python: rejeita o stub "python3" (simula o stub da
# Microsoft Store, que existe no PATH mas falha ao executar) e resolve para
# "python".
# ---------------------------------------------------------------------------
test_onef_python_rejects_store_stub() {
  local stub_dir="$WORK_DIR/stub-python-store"
  mkdir -p "$stub_dir"
  cat > "$stub_dir/python3" <<'EOF'
#!/bin/sh
exit 9009
EOF
  chmod +x "$stub_dir/python3"
  cat > "$stub_dir/python" <<'EOF'
#!/bin/sh
exec python3-real "$@"
EOF
  chmod +x "$stub_dir/python"
  # "python" real precisa executar de fato para o probe funcional passar;
  # aqui simulamos com um interpretador de verdade se existir no sistema.
  local real_py
  real_py=$(command -v python3 2>/dev/null || command -v python 2>/dev/null || printf '')
  if [[ -z "$real_py" ]]; then
    echo "  SKIP: nenhum Python real disponivel neste ambiente de CI — pulando cenario 6"
    return 0
  fi
  cat > "$stub_dir/python" <<EOF
#!/bin/sh
exec "$real_py" "\$@"
EOF
  chmod +x "$stub_dir/python"

  local resolved
  resolved=$(
    export PATH="$stub_dir:$PATH"
    source "$PLATFORM_SH"
    onef_python
  )

  if [[ "$resolved" == "python" ]]; then
    pass "onef_python: rejeita stub quebrado de python3 e resolve para python"
  else
    fail "onef_python: deveria resolver para 'python' (resolvido='$resolved')"
  fi
}

# ---------------------------------------------------------------------------
# Cenário 7 — onef_python: retorna vazio (e falha) quando nada funciona.
# ---------------------------------------------------------------------------
test_onef_python_empty_when_nothing_works() {
  local stub_dir="$WORK_DIR/stub-python-none"
  mkdir -p "$stub_dir"
  cat > "$stub_dir/python3" <<'EOF'
#!/bin/sh
exit 9009
EOF
  chmod +x "$stub_dir/python3"

  local resolved status
  resolved=$(
    export PATH="$stub_dir"
    source "$PLATFORM_SH"
    onef_python
  )
  status=$?

  if [[ -z "$resolved" && $status -ne 0 ]]; then
    pass "onef_python: vazio e falha quando nenhum interpretador funciona"
  else
    fail "onef_python: deveria ser vazio e falhar (resolvido='$resolved' status=$status)"
  fi
}

# ---------------------------------------------------------------------------
# Cenário 8 — onef_sanitize_string: remove BOM inicial e todo CR de uma
# string em memória.
# ---------------------------------------------------------------------------
test_sanitize_string_removes_bom_and_cr() {
  (
    source "$PLATFORM_SH"
    input=$'\xef\xbb\xbf{"a":1}\r\n{"b":2}\r'
    out="$(onef_sanitize_string "$input")"
    case "$out" in
      $'\xef'*) exit 1 ;;
    esac
    case "$out" in
      *$'\r'*) exit 1 ;;
    esac
    exit 0
  )
  if [[ $? -eq 0 ]]; then
    pass "onef_sanitize_string: remove BOM e CR de string em memoria"
  else
    fail "onef_sanitize_string: deveria remover BOM e CR"
  fi
}

# ---------------------------------------------------------------------------
# Cenário 8b — onef_sanitize_string: acima do limiar de tamanho, usa o
# caminho via `tr` (nunca a expansão de parâmetro bash `${var//$'\r'/}`, que
# tem comportamento quadrático observado para strings grandes — ver
# adr/0013-canonicalizacao-branch-marcador-e-estado-via-arquivo.md no
# usage-telemetry). Verifica correção (BOM+CR removidos) E que a chamada
# conclui dentro de um teto de tempo generoso — nunca trava.
# ---------------------------------------------------------------------------
test_sanitize_string_large_input_uses_tr_path() {
  local result out elapsed
  result="$(
    source "$PLATFORM_SH"
    large_body=$(printf 'x%.0s' $(seq 1 60000))
    input=$'\xef\xbb\xbf'"${large_body}"$'\r\n''tail'$'\r'
    start=$(date +%s)
    sanitized="$(onef_sanitize_string "$input")"
    end=$(date +%s)
    printf '%s\n' "$((end - start))"
    printf '%s' "$sanitized"
  )"
  elapsed="${result%%$'\n'*}"
  out="${result#*$'\n'}"
  if [[ "$out" != $'\xef'* ]] && [[ "$out" != *$'\r'* ]] && [[ "$elapsed" -le 5 ]]; then
    pass "onef_sanitize_string: entrada grande (>50000 chars) usa caminho via tr, remove BOM/CR e conclui rapidamente (${elapsed}s)"
  else
    fail "onef_sanitize_string: entrada grande incorreta ou lenta — elapsed=${elapsed}s"
  fi
}

# ---------------------------------------------------------------------------
# Cenário 9 — onef_has_bom / onef_strip_bom_cr: detecta e remove BOM+CRLF de
# um arquivo em disco, preservando o conteúdo (só o encoding muda).
# ---------------------------------------------------------------------------
test_strip_bom_cr_from_file() {
  local f="$WORK_DIR/metrics-bom-crlf.json"
  printf '\xef\xbb\xbf{"a":1}\r\n' > "$f"

  (
    source "$PLATFORM_SH"
    onef_has_bom "$f" || exit 1
    onef_strip_bom_cr "$f" || exit 1
    onef_has_bom "$f" && exit 1
    onef_has_crlf "$f" && exit 1
    exit 0
  )
  local result=$?
  local content
  content=$(cat "$f")
  if [[ $result -eq 0 && "$content" == '{"a":1}' ]]; then
    pass "onef_strip_bom_cr: remove BOM+CRLF preservando o conteudo"
  else
    fail "onef_strip_bom_cr: falhou (result=$result conteudo='$content')"
  fi
}

# ---------------------------------------------------------------------------
# Cenário 10 — onef_strip_bom_cr: idempotente em arquivo já limpo.
# ---------------------------------------------------------------------------
test_strip_bom_cr_idempotent() {
  local f="$WORK_DIR/metrics-clean.json"
  printf '{"a":1}' > "$f"

  (
    source "$PLATFORM_SH"
    onef_strip_bom_cr "$f" || exit 1
    onef_strip_bom_cr "$f" || exit 1
    exit 0
  )
  local result=$?
  local content
  content=$(cat "$f")
  if [[ $result -eq 0 && "$content" == '{"a":1}' ]]; then
    pass "onef_strip_bom_cr: idempotente em arquivo ja limpo"
  else
    fail "onef_strip_bom_cr: nao deveria alterar arquivo ja limpo (conteudo='$content')"
  fi
}

# ---------------------------------------------------------------------------
# Cenário 11 — onef_file_mtime_human: retorna uma data formatada para um
# arquivo existente e vazio para um arquivo ausente.
# ---------------------------------------------------------------------------
test_file_mtime_human() {
  local f="$WORK_DIR/arquivo-com-mtime"
  touch "$f"

  (
    source "$PLATFORM_SH"
    out="$(onef_file_mtime_human "$f")"
    [[ -n "$out" ]] || exit 1
    out2="$(onef_file_mtime_human "$WORK_DIR/nao-existe")"
    [[ -z "$out2" ]] || exit 1
    exit 0
  )
  if [[ $? -eq 0 ]]; then
    pass "onef_file_mtime_human: formata mtime existente e retorna vazio para ausente"
  else
    fail "onef_file_mtime_human: comportamento inesperado"
  fi
}

# ---------------------------------------------------------------------------
# Cenário 17 — onef_file_mtime_epoch: caminho feliz, usando o "date -r" real
# do SO de CI (Fase 4 do plano LBCO-1452 — cache de telemetria).
# ---------------------------------------------------------------------------
test_file_mtime_epoch_happy_path() {
  local f="$WORK_DIR/arquivo-epoch"
  touch "$f"

  local out status
  out=$(
    source "$PLATFORM_SH"
    onef_file_mtime_epoch "$f"
  )
  status=$?

  if [[ "$out" =~ ^[0-9]+$ && $status -eq 0 ]]; then
    pass "onef_file_mtime_epoch: retorna epoch inteiro para arquivo existente (via date -r real)"
  else
    fail "onef_file_mtime_epoch: esperava epoch inteiro — obtido '$out' status=$status"
  fi
}

# ---------------------------------------------------------------------------
# Cenário 18 — onef_file_mtime_epoch: "date -r" falha (stub quebrado) — cai
# para "stat -c %Y" (GNU).
# ---------------------------------------------------------------------------
test_file_mtime_epoch_falls_back_to_stat_gnu() {
  local f="$WORK_DIR/arquivo-epoch-statgnu"
  touch "$f"

  local stub_dir="$WORK_DIR/stub-date-broken"
  mkdir -p "$stub_dir"
  cat > "$stub_dir/date" <<'EOF'
#!/bin/sh
exit 1
EOF
  chmod +x "$stub_dir/date"
  # stat falso: responde com um epoch FIXO e conhecido (nunca delega ao
  # "stat" real do SO) — torna o teste portável entre GNU/BSD sem depender
  # de qual formato de flag o "stat" nativo da máquina de CI aceita.
  cat > "$stub_dir/stat" <<'EOF'
#!/bin/sh
if [ "$1" = "-c" ] && [ "$2" = "%Y" ]; then
  echo "1700000001"
  exit 0
fi
exit 1
EOF
  chmod +x "$stub_dir/stat"

  local out status
  out=$(
    export PATH="$stub_dir:$PATH"
    source "$PLATFORM_SH"
    onef_file_mtime_epoch "$f"
  )
  status=$?

  if [[ "$out" == "1700000001" && $status -eq 0 ]]; then
    pass "onef_file_mtime_epoch: cai para 'stat -c %Y' (GNU) quando 'date -r' falha"
  else
    fail "onef_file_mtime_epoch: esperava fallback para stat -c (1700000001) — obtido '$out' status=$status"
  fi
}

# ---------------------------------------------------------------------------
# Cenário 19 — onef_file_mtime_epoch: "date -r" e "stat -c" falham — cai
# para "stat -f %m" (BSD/macOS).
# ---------------------------------------------------------------------------
test_file_mtime_epoch_falls_back_to_stat_bsd() {
  local f="$WORK_DIR/arquivo-epoch-statbsd"
  touch "$f"

  local stub_dir="$WORK_DIR/stub-date-stat-c-broken"
  mkdir -p "$stub_dir"
  cat > "$stub_dir/date" <<'EOF'
#!/bin/sh
exit 1
EOF
  chmod +x "$stub_dir/date"
  # stat falso: "-c" (GNU) falha, "-f %m" (BSD) responde com epoch FIXO —
  # mesmo raciocínio de portabilidade do cenário 18.
  cat > "$stub_dir/stat" <<'EOF'
#!/bin/sh
if [ "$1" = "-c" ]; then
  exit 1
fi
if [ "$1" = "-f" ] && [ "$2" = "%m" ]; then
  echo "1700000002"
  exit 0
fi
exit 1
EOF
  chmod +x "$stub_dir/stat"

  local out status
  out=$(
    export PATH="$stub_dir:$PATH"
    source "$PLATFORM_SH"
    onef_file_mtime_epoch "$f"
  )
  status=$?

  if [[ "$out" == "1700000002" && $status -eq 0 ]]; then
    pass "onef_file_mtime_epoch: cai para 'stat -f %m' (BSD/macOS) quando 'date -r' e 'stat -c' falham"
  else
    fail "onef_file_mtime_epoch: esperava fallback para stat -f (1700000002) — obtido '$out' status=$status"
  fi
}

# ---------------------------------------------------------------------------
# Cenário 20 — onef_file_mtime_epoch: todas as estratégias falham (ou
# arquivo ausente) — vazio e retorno 1 (nunca "miss" silencioso tratado
# como sucesso pelo chamador).
# ---------------------------------------------------------------------------
test_file_mtime_epoch_empty_when_nothing_works() {
  local f="$WORK_DIR/arquivo-epoch-tudo-falha"
  touch "$f"

  local stub_dir="$WORK_DIR/stub-mtime-none"
  mkdir -p "$stub_dir"
  cat > "$stub_dir/date" <<'EOF'
#!/bin/sh
exit 1
EOF
  chmod +x "$stub_dir/date"
  cat > "$stub_dir/stat" <<'EOF'
#!/bin/sh
exit 1
EOF
  chmod +x "$stub_dir/stat"

  local out status
  out=$(
    export PATH="$stub_dir:$PATH"
    source "$PLATFORM_SH"
    onef_file_mtime_epoch "$f"
  )
  status=$?

  local out_missing status_missing
  out_missing=$(
    source "$PLATFORM_SH"
    onef_file_mtime_epoch "$WORK_DIR/nao-existe-mtime-epoch"
  )
  status_missing=$?

  if [[ -z "$out" && $status -ne 0 && -z "$out_missing" && $status_missing -ne 0 ]]; then
    pass "onef_file_mtime_epoch: vazio e retorno != 0 quando nenhuma estratégia funciona, e quando o arquivo não existe"
  else
    fail "onef_file_mtime_epoch: esperava vazio/falha em ambos os casos — obtido (tudo-falha)='$out' status=$status; (ausente)='$out_missing' status=$status_missing"
  fi
}

# ---------------------------------------------------------------------------
# Cenário 12 — onef_precommit_status / onef_install_precommit_shim: instala o
# shim e o reconhece corretamente em chamadas subsequentes.
# ---------------------------------------------------------------------------
test_precommit_shim_lifecycle() {
  local repo="$WORK_DIR/repo-shim"
  mkdir -p "$repo"
  git init -q "$repo"
  git -C "$repo" config user.email "test@example.com"
  git -C "$repo" config user.name "Test"

  (
    cd "$repo" || exit 1
    source "$PLATFORM_SH"

    status_before="$(onef_precommit_status "pre-commit-dispatcher.sh")"
    [[ "$status_before" == "missing" ]] || exit 1

    onef_install_precommit_shim "$repo" || exit 1

    status_after="$(onef_precommit_status "pre-commit-dispatcher.sh")"
    [[ "$status_after" == "shim" ]] || exit 1

    hook_path="$(onef_precommit_hook_path)"
    [[ -x "$hook_path" ]] || exit 1
    grep -qF "exec bash" "$hook_path" || exit 1
    exit 0
  )
  if [[ $? -eq 0 ]]; then
    pass "onef_install_precommit_shim: instala e onef_precommit_status reconhece o shim"
  else
    fail "onef_install_precommit_shim/onef_precommit_status: ciclo de vida falhou"
  fi
}

# ---------------------------------------------------------------------------
# Cenário 13 — onef_precommit_status reconhece symlink legado/dispatcher e
# cópia gerenciada (efeito de "ln -s" sem privilégio no Windows/MSYS).
# ---------------------------------------------------------------------------
test_precommit_status_recognizes_legacy_states() {
  local repo="$WORK_DIR/repo-legacy"
  mkdir -p "$repo/.git/hooks"
  git init -q "$repo"

  (
    cd "$repo" || exit 1
    source "$PLATFORM_SH"

    ln -sf "../../.github/hooks/pre-commit-dispatcher.sh" ".git/hooks/pre-commit"
    status="$(onef_precommit_status "pre-commit-dispatcher.sh")"
    [[ "$status" == "symlink-dispatcher" ]] || exit 1

    rm -f ".git/hooks/pre-commit"
    printf '#!/bin/bash\nexec bash "$(dirname "$0")/pre-commit-dispatcher.sh"\n' > ".git/hooks/pre-commit"
    chmod +x ".git/hooks/pre-commit"
    status="$(onef_precommit_status "pre-commit-dispatcher.sh")"
    [[ "$status" == "copy-managed" ]] || exit 1

    exit 0
  )
  if [[ $? -eq 0 ]]; then
    pass "onef_precommit_status: reconhece symlink-dispatcher e copy-managed"
  else
    fail "onef_precommit_status: nao reconheceu os estados legados esperados"
  fi
}

# ---------------------------------------------------------------------------
# Cenário 14 — onef_path_mixed_list: sem cygpath (SO nativo de CI), identidade
# em ambas as colunas, preservando espaços no caminho.
# ---------------------------------------------------------------------------
test_path_mixed_list_identity_without_cygpath() {
  local input_file="$WORK_DIR/list-identity.txt"
  printf '/tmp/a b/one.jsonl\n/tmp/two.jsonl\n' > "$input_file"

  local out
  out="$(
    cd "$WORK_DIR" || exit 1
    source "$PLATFORM_SH"
    onef_path_mixed_list "$input_file"
  )"
  local expected
  expected=$'/tmp/a b/one.jsonl\t/tmp/a b/one.jsonl\n/tmp/two.jsonl\t/tmp/two.jsonl'
  if [[ "$out" == "$expected" ]]; then
    pass "onef_path_mixed_list: identidade sem cygpath, preservando espaço no caminho"
  else
    fail "onef_path_mixed_list: esperado '$expected', obtido '$out'"
  fi
}

# ---------------------------------------------------------------------------
# Cenário 15 — onef_path_mixed_list: com cygpath stub (simula Windows), UMA
# única invocação em lote ("cygpath -m -f") para N linhas, nunca N chamadas.
# ---------------------------------------------------------------------------
test_path_mixed_list_batch_with_cygpath_stub() {
  local stub_dir="$WORK_DIR/stub-cygpath-batch"
  local call_count_file="$WORK_DIR/cygpath-call-count.txt"
  mkdir -p "$stub_dir"
  : > "$call_count_file"
  cat > "$stub_dir/cygpath" <<EOF
#!/bin/sh
echo "x" >> "$call_count_file"
if [ "\$1" = "-m" ] && [ "\$2" = "-f" ]; then
  sed -E 's#^/([A-Za-z])/#\1:/#' "\$3"
  exit 0
fi
exit 1
EOF
  chmod +x "$stub_dir/cygpath"

  local input_file="$WORK_DIR/list-batch.txt"
  printf '/c/Users/dev/one.jsonl\n/c/Users/dev/two.jsonl\n' > "$input_file"

  local out call_count
  out="$(
    export PATH="$stub_dir:$PATH"
    source "$PLATFORM_SH"
    onef_path_mixed_list "$input_file"
  )"
  call_count="$(wc -l < "$call_count_file" | tr -d ' ')"

  local expected
  expected=$'/c/Users/dev/one.jsonl\tc:/Users/dev/one.jsonl\n/c/Users/dev/two.jsonl\tc:/Users/dev/two.jsonl'
  if [[ "$out" == "$expected" && "$call_count" == "1" ]]; then
    pass "onef_path_mixed_list: conversão em lote com cygpath stub, 1 única invocação para 2 linhas"
  else
    fail "onef_path_mixed_list (lote): esperado '$expected' com 1 chamada — obtido '$out' com $call_count chamada(s)"
  fi
}

# ---------------------------------------------------------------------------
# Cenário 16 — onef_path_mixed_list: entrada com CRLF — o CR é removido do
# "original" (coluna 1) antes do pareamento, nunca vaza para o chamador.
# ---------------------------------------------------------------------------
test_path_mixed_list_strips_crlf_from_input() {
  local input_file="$WORK_DIR/list-crlf.txt"
  printf '/tmp/a.jsonl\r\n/tmp/b.jsonl\r\n' > "$input_file"

  local out
  out="$(
    cd "$WORK_DIR" || exit 1
    source "$PLATFORM_SH"
    onef_path_mixed_list "$input_file"
  )"
  if [[ "$out" != *$'\r'* ]] && [[ "$out" == $'/tmp/a.jsonl\t/tmp/a.jsonl\n/tmp/b.jsonl\t/tmp/b.jsonl' ]]; then
    pass "onef_path_mixed_list: remove CR da entrada antes de parear"
  else
    fail "onef_path_mixed_list (CRLF): saída com CR residual ou pareamento incorreto — '$out'"
  fi
}

echo "=== Testes: hooks/lib/platform.sh ==="
test_is_windows_false_on_native_os
test_is_windows_true_with_stub
test_jq_wrapper_not_defined_outside_windows
test_jq_wrapper_strips_crlf_on_windows
test_jq_wrapper_uses_binary_flag_when_supported
test_onef_python_rejects_store_stub
test_onef_python_empty_when_nothing_works
test_sanitize_string_removes_bom_and_cr
test_sanitize_string_large_input_uses_tr_path
test_strip_bom_cr_from_file
test_strip_bom_cr_idempotent
test_file_mtime_human
test_file_mtime_epoch_happy_path
test_file_mtime_epoch_falls_back_to_stat_gnu
test_file_mtime_epoch_falls_back_to_stat_bsd
test_file_mtime_epoch_empty_when_nothing_works
test_precommit_shim_lifecycle
test_precommit_status_recognizes_legacy_states
test_path_mixed_list_identity_without_cygpath
test_path_mixed_list_batch_with_cygpath_stub
test_path_mixed_list_strips_crlf_from_input

echo ""
if [[ $FAILURES -eq 0 ]]; then
  echo "✅ Todos os testes de hooks/lib/platform.sh passaram."
  exit 0
else
  echo "❌ $FAILURES teste(s) falharam em hooks/lib/platform.sh."
  exit 1
fi
