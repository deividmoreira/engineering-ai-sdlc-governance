#!/bin/bash
# 1Flow — normalizador de JSON do DoD e da telemetria (pre-commit, passo 15)
#
# Varre os arquivos STAGED de ".1flow/metrics/*.json" e
# "docs/reports/dod/*.json" e remove BOM UTF-8 inicial e todo CR (\r),
# fazendo re-stage do resultado — ver docs/adr/0011-normalizacao-utf8-sem-bom-
# e-lf.md. Rede de segurança para o caso de um writer (agente ou instalação
# desatualizada) ainda gravar esses arquivos com encoding incorreto.
#
# Nunca bloqueia o commit (fail-open absoluto, igual aos demais passos de
# .github/hooks/pre-commit.d/): qualquer problema apenas gera um aviso em
# stderr e o script termina com exit 0.
#
# Regras de segurança:
#   - Só normaliza um arquivo quando ele NÃO tiver alterações não staged
#     (working tree == index para aquele arquivo) — evita fazer `git add` de
#     uma edição em andamento do usuário que ele ainda não decidiu stagear.
#   - Após remover BOM/CR, valida o resultado com `jq` (se disponível); se o
#     JSON ficar inválido, restaura o conteúdo original e avisa.
#
# Bypass: SKIP_1FLOW_JSON_NORMALIZE=true git commit -m "..."
#
# Executado pelo delegador: .github/hooks/pre-commit.d/15-normalize-1flow-json.sh

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../lib/platform.sh
source "${SCRIPT_DIR}/../lib/platform.sh" 2>/dev/null || true

[[ "${SKIP_1FLOW_JSON_NORMALIZE:-}" == "true" ]] && exit 0

REPO_ROOT=$(git rev-parse --show-toplevel 2>/dev/null || printf '')
[[ -z "$REPO_ROOT" ]] && exit 0
cd "$REPO_ROOT" || exit 0

# onef_strip_bom_cr/onef_has_bom/onef_has_crlf vêm de platform.sh. Sem ela
# (instalação desatualizada), não há como normalizar com segurança — apenas
# segue sem fazer nada (fail-open).
if ! declare -f onef_strip_bom_cr &>/dev/null; then
  exit 0
fi

normalize_one() {
  local file="$1"
  [[ -f "$file" ]] || return 0

  if ! onef_has_bom "$file" && ! onef_has_crlf "$file"; then
    return 0
  fi

  # Só mexe no arquivo se ele não tiver alteração não staged — caso
  # contrário, working tree != index e um `git add` aqui stagearia uma
  # edição do usuário que ele ainda não decidiu incluir no commit.
  if ! git diff --quiet -- "$file" 2>/dev/null; then
    printf '⚠️  1Flow json-normalize: %s tem BOM/CRLF mas possui alterações não staged — não normalizado automaticamente. Rode "1flow-sdlc doctor --fix" depois de resolver.\n' "$file" >&2
    return 0
  fi

  local backup
  backup=$(mktemp "${TMPDIR:-/tmp}/1flow-json-normalize.XXXXXX") || return 0
  cp "$file" "$backup" 2>/dev/null || { rm -f "$backup"; return 0; }

  if ! onef_strip_bom_cr "$file"; then
    cp "$backup" "$file" 2>/dev/null || true
    rm -f "$backup"
    return 0
  fi

  if command -v jq &>/dev/null; then
    if ! jq empty "$file" 2>/dev/null; then
      printf '⚠️  1Flow json-normalize: normalização de %s produziu JSON inválido — revertendo.\n' "$file" >&2
      cp "$backup" "$file" 2>/dev/null || true
      rm -f "$backup"
      return 0
    fi
  fi

  rm -f "$backup"
  git add -- "$file" 2>/dev/null || true
  printf 'ℹ️  1Flow json-normalize: %s normalizado (BOM/CRLF removidos).\n' "$file" >&2
  return 0
}

STAGED_FILES=$(git diff --cached --name-only --diff-filter=ACM -- '.1flow/metrics/*.json' 'docs/reports/dod/*.json' 2>/dev/null || printf '')

if [[ -n "$STAGED_FILES" ]]; then
  while IFS= read -r file; do
    [[ -z "$file" ]] && continue
    normalize_one "$file"
  done <<< "$STAGED_FILES"
fi

exit 0
