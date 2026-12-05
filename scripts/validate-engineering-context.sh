#!/usr/bin/env bash
# Valida o contexto de engenharia de um APM (docs/context/, AGENTS.md, catalog-info.yaml)
# contra o contrato definido em .github/skills/engineering-context/SKILL.md e,
# quando docs/context/journeys/ existir, .github/skills/business-rules-extraction/SKILL.md
# (ADR-0012: checagens C1-C5).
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
# Verifica apenas DEFINICOES de secao (linha "## RN-001: titulo", ou "# JRN-001: titulo"
# no H1 de docs/context/journeys/*.md), nunca referencias cruzadas em prosa
# (ex.: "ver RN-001") — essas sao esperadas e nao sao duplicacao.
ID_DEFINITION_PATTERN='^#{1,2} (RN|INT|TERM|DEC|JRN|DBT)-[0-9]+'
all_ids="$(grep -rhoE "$ID_DEFINITION_PATTERN" "$CONTEXT_DIR" 2>/dev/null | sed -E 's/^#+ //' || true)"
if [[ -n "$all_ids" ]]; then
  dup_ids="$(echo "$all_ids" | sort | uniq -d)"
  if [[ -n "$dup_ids" ]]; then
    log_error "IDs duplicados encontrados em docs/context/: $(echo "$dup_ids" | tr '\n' ' ')"
  fi
fi

# --- C1-C5: regras de negocio por jornada (ADR-0012) ---
# Aplicavel apenas quando docs/context/journeys/ existe. Repositorios no formato
# anterior (ADR-0011, sem journeys/) nao sao afetados por estas checagens.
JOURNEYS_DIR="$CONTEXT_DIR/journeys"
if [[ -d "$JOURNEYS_DIR" ]]; then
  BUSINESS_RULES_FILE="$CONTEXT_DIR/business-rules.md"
  JOURNEYS_INDEX_FILE="$CONTEXT_DIR/journeys.md"
  MKDOCS_FILE="$TARGET_DIR/mkdocs.yml"

  if [[ ! -s "$BUSINESS_RULES_FILE" ]]; then
    log_error "C2: docs/context/journeys/ existe mas docs/context/business-rules.md ausente ou vazio"
  fi

  TMP_DEFINED_RN="$(mktemp)"
  TMP_DEFINED_RN_ALL="$(mktemp)"
  TMP_REFERENCED_RN="$(mktemp)"
  trap 'rm -f "$TMP_DEFINED_RN" "$TMP_DEFINED_RN_ALL" "$TMP_REFERENCED_RN"' EXIT

  grep -rhoE '^## RN-[0-9]+' "$JOURNEYS_DIR" 2>/dev/null | sed -E 's/^## //' | sort -u > "$TMP_DEFINED_RN" || true
  # C2a usa o universo de definicoes de TODO o docs/context/ (formato novo em journeys/
  # + formato antigo remanescente em domains/*.md), para nao gerar falso-positivo durante
  # uma migracao incremental (lote a lote) entre o formato ADR-0011 e o ADR-0012.
  grep -rhoE '^## RN-[0-9]+' "$CONTEXT_DIR" 2>/dev/null | sed -E 's/^## //' | sort -u > "$TMP_DEFINED_RN_ALL" || true
  # Exige um caractere nao-letra (ou inicio de linha) imediatamente antes de "RN-" para
  # nao confundir uma mencao a "JRN-006" (jornada) com uma referencia a "RN-006" (regra).
  grep -rhoE '(^|[^A-Za-z])RN-[0-9]+' "$CONTEXT_DIR" 2>/dev/null | grep -oE 'RN-[0-9]+' | sort -u > "$TMP_REFERENCED_RN" || true

  # C2a: referencia pendente — RN mencionada em docs/context/ mas nunca definida em lugar nenhum
  while IFS= read -r ref_id; do
    [[ -z "$ref_id" ]] && continue
    if ! grep -qxF "$ref_id" "$TMP_DEFINED_RN_ALL"; then
      log_error "C2: $ref_id é referenciada em docs/context/ mas não tem definição em docs/context/ (nem journeys/, nem domains/)"
    fi
  done < "$TMP_REFERENCED_RN"

  # C2b: RN definida em journeys/ mas ausente do catalogo unico
  if [[ -s "$BUSINESS_RULES_FILE" ]]; then
    while IFS= read -r def_id; do
      [[ -z "$def_id" ]] && continue
      if ! grep -qF "$def_id" "$BUSINESS_RULES_FILE"; then
        log_error "C2: $def_id está definida em docs/context/journeys/ mas ausente de docs/context/business-rules.md"
      fi
    done < "$TMP_DEFINED_RN"
  fi

  # C1 (cartao de regra completo) e C5 (aviso de confianca [C] com uma unica fonte)
  while IFS= read -r -d '' jfile; do
    rn_line_numbers="$(grep -nE '^## RN-[0-9]+' "$jfile" | cut -d: -f1 || true)"
    [[ -z "$rn_line_numbers" ]] && continue
    total_lines="$(wc -l < "$jfile" | tr -d ' ')"
    rn_lines=($rn_line_numbers)
    count=${#rn_lines[@]}
    idx=0
    while [[ $idx -lt $count ]]; do
      start=${rn_lines[$idx]}
      next_idx=$((idx + 1))
      if [[ $next_idx -lt $count ]]; then
        end=$(( ${rn_lines[$next_idx]} - 1 ))
      else
        end=$total_lines
      fi
      rn_id="$(sed -n "${start}p" "$jfile" | grep -oE 'RN-[0-9]+' || true)"
      block="$(sed -n "${start},${end}p" "$jfile")"

      missing=""
      echo "$block" | grep -q '\*\*Confiança\*\*' || missing="$missing Confiança"
      echo "$block" | grep -q '\*\*Fonte\*\*' || missing="$missing Fonte"
      echo "$block" | grep -q '### Em linguagem de negócio' || missing="$missing \"Em linguagem de negócio\""
      echo "$block" | grep -q '### Rastreabilidade técnica' || missing="$missing \"Rastreabilidade técnica\""
      if [[ -n "$missing" ]]; then
        log_error "C1: $rn_id em ${jfile#"$TARGET_DIR"/} está incompleta — campos ausentes:$missing"
      fi

      conf_line="$(echo "$block" | grep -m1 '\*\*Confiança\*\*' || true)"
      if echo "$conf_line" | grep -q '\[C\]'; then
        fonte_line="$(echo "$block" | grep -m1 '\*\*Fonte\*\*' || true)"
        # Conta marcadores de fonte conhecidos (arquivo:linha, JIRA-NNN, Confluence:, SharePoint:,
        # APM (Dynatrace), UAT:, owner,) em vez de apenas procurar virgula — o formato de fonte
        # unica "owner, {data}" tem virgula mas e uma unica fonte (ver business-rules-extraction/SKILL.md).
        source_marker_count="$(echo "$fonte_line" | grep -oE '[A-Za-z0-9_./-]+\.[a-zA-Z]+:[0-9]+|JIRA-[0-9]+|Confluence:|SharePoint:|APM \(Dynatrace\)|UAT:|owner,' | wc -l | tr -d ' ' || true)"
        [[ -z "$source_marker_count" ]] && source_marker_count=0
        if [[ "$source_marker_count" -lt 2 ]]; then
          log_warn "C5: $rn_id em ${jfile#"$TARGET_DIR"/} está marcada [C] mas cita aparentemente uma única fonte"
        fi
      fi

      idx=$next_idx
    done
  done < <(find "$JOURNEYS_DIR" -type f -name '*.md' -print0)

  # C3: journey_id do frontmatter deve ser igual ao JRN-NNN do H1
  while IFS= read -r -d '' jfile; do
    h1_jrn="$(grep -m1 -E '^# JRN-[0-9]+' "$jfile" | grep -oE 'JRN-[0-9]+' || true)"
    fm_jrn="$(awk '/^---$/{c++; next} c==1 && /^journey_id:/{print; exit}' "$jfile" | grep -oE 'JRN-[0-9]+' || true)"
    if [[ -z "$h1_jrn" ]]; then
      log_error "C3: ${jfile#"$TARGET_DIR"/} não tem H1 no formato '# JRN-NNN: ...'"
    elif [[ -z "$fm_jrn" ]]; then
      log_error "C3: ${jfile#"$TARGET_DIR"/} não declara journey_id no frontmatter"
    elif [[ "$h1_jrn" != "$fm_jrn" ]]; then
      log_error "C3: journey_id do frontmatter ($fm_jrn) diverge do H1 ($h1_jrn) em ${jfile#"$TARGET_DIR"/}"
    fi
  done < <(find "$JOURNEYS_DIR" -type f -name '*.md' -print0)

  # C4: toda pagina journeys/*.md esta listada no indice journeys.md; aviso (nao bloqueia) se ausente do mkdocs.yml
  while IFS= read -r -d '' jfile; do
    base="$(basename "$jfile")"
    if [[ -s "$JOURNEYS_INDEX_FILE" ]] && ! grep -qF "$base" "$JOURNEYS_INDEX_FILE"; then
      log_error "C4: $base não está listada no índice docs/context/journeys.md"
    fi
    if [[ -s "$MKDOCS_FILE" ]] && ! grep -qF "$base" "$MKDOCS_FILE"; then
      log_warn "C4: $base não aparece na navegação do mkdocs.yml"
    fi
  done < <(find "$JOURNEYS_DIR" -type f -name '*.md' -print0)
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
