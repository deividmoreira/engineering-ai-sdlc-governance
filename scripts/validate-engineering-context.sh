#!/usr/bin/env bash
# Valida o contexto de engenharia de um APM (docs/context/, AGENTS.md, catalog-info.yaml)
# contra o contrato definido em .github/skills/engineering-context/SKILL.md.
#
# Uso:
#   scripts/validate-engineering-context.sh [caminho-do-repo-do-apm]
#
# Preparado na Fase 6 do plano docs/plans/apm-knowledge-base-techdocs.md.
# Pleno uso em CI ocorre no repositório dedicado do APM, criado no piloto (Fase 4);
# aqui o script já funciona standalone, contra qualquer checkout local com docs/context/.
set -euo pipefail

TARGET_DIR="${1:-.}"
CONTEXT_DIR="$TARGET_DIR/docs/context"
FAILED=0

log_error() {
  echo "[ERROR] $1"
  FAILED=1
}

log_warn() {
  echo "[WARN] $1"
}

if [[ ! -d "$CONTEXT_DIR" ]]; then
  echo "[INFO] $CONTEXT_DIR nao encontrado — nada a validar (nao aplicavel)."
  exit 0
fi

# --- V1: estrutura minima ---
REQUIRED_FILES=(
  "overview.md"
  "integrations.md"
  "data-model.md"
  "glossary.md"
  "doubts.md"
  "golden-questions.md"
  "sources.md"
  "_progress.md"
)

for f in "${REQUIRED_FILES[@]}"; do
  if [[ ! -s "$CONTEXT_DIR/$f" ]]; then
    log_error "Arquivo obrigatorio ausente ou vazio: docs/context/$f"
  fi
done

if [[ ! -s "$TARGET_DIR/AGENTS.md" ]]; then
  log_error "AGENTS.md ausente ou vazio na raiz do repositorio"
fi

if [[ ! -s "$TARGET_DIR/catalog-info.yaml" && ! -s "$TARGET_DIR/catalog-info.yml" ]]; then
  log_error "catalog-info.yaml/.yml ausente na raiz do repositorio"
fi

if compgen -G "$CONTEXT_DIR/domains/*.md" > /dev/null; then
  :
else
  log_warn "Nenhum docs/context/domains/*.md encontrado"
fi

# --- Frontmatter: chaves obrigatorias (exceto _progress.md e validation-report.md) ---
REQUIRED_FRONTMATTER_KEYS=("apm_id" "type" "owner" "last_reviewed" "validation_status")

while IFS= read -r -d '' file; do
  base="$(basename "$file")"
  case "$base" in
    _progress.md|validation-report.md) continue ;;
  esac

  if ! head -1 "$file" | grep -q '^---$'; then
    log_error "Frontmatter YAML ausente em $file"
    continue
  fi

  frontmatter="$(awk '/^---$/{c++; next} c==1' "$file")"
  for key in "${REQUIRED_FRONTMATTER_KEYS[@]}"; do
    if ! echo "$frontmatter" | grep -q "^${key}:"; then
      log_error "Chave de frontmatter '$key' ausente em $file"
    fi
  done
done < <(find "$CONTEXT_DIR" -type f -name '*.md' -print0)

# --- IDs unicos (RN-, INT-, TERM-, DEC-, JRN-, DBT-) ---
# Verifica apenas DEFINICOES de secao (linha "## RN-001: titulo"), nunca referencias
# cruzadas em prosa (ex.: "ver RN-001") — essas sao esperadas e nao sao duplicacao.
ID_DEFINITION_PATTERN='^## (RN|INT|TERM|DEC|JRN|DBT)-[0-9]+'
all_ids="$(grep -rhoE "$ID_DEFINITION_PATTERN" "$CONTEXT_DIR" 2>/dev/null | sed -E 's/^## //' || true)"
if [[ -n "$all_ids" ]]; then
  dup_ids="$(echo "$all_ids" | sort | uniq -d)"
  if [[ -n "$dup_ids" ]]; then
    log_error "IDs duplicados encontrados em docs/context/: $(echo "$dup_ids" | tr '\n' ' ')"
  fi
fi

# --- V8: seguranca ---
SECURITY_PATTERNS=(
  'password[[:space:]]*='
  'BEGIN (RSA|EC|OPENSSH) PRIVATE KEY'
  'AKIA[0-9A-Z]{16}'
  'SELECT[[:space:]]+\*[[:space:]]+FROM'
  'jdbc:[a-z]+://[^[:space:]]+:[^[:space:]]+@'
)

for pattern in "${SECURITY_PATTERNS[@]}"; do
  if grep -rEn "$pattern" "$CONTEXT_DIR" "$TARGET_DIR/AGENTS.md" 2>/dev/null; then
    log_error "Padrao de seguranca suspeito encontrado (ver acima): $pattern"
  fi
done

if [[ $FAILED -eq 0 ]]; then
  echo "Contexto de engenharia validado com sucesso: $CONTEXT_DIR"
else
  exit 1
fi
