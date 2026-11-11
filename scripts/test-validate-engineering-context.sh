#!/usr/bin/env bash
# Teste de regressao de scripts/validate-engineering-context.sh contra fixtures sinteticas.
# Cobre o formato anterior (ADR-0011, sem journeys/) e o formato novo (ADR-0012, com
# journeys/), incluindo os cenarios de falha das checagens C1-C5 e V8.
#
# Uso:
#   bash scripts/test-validate-engineering-context.sh
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
VALIDATOR="$SCRIPT_DIR/validate-engineering-context.sh"
ROOT_TMP="$(mktemp -d)"
trap 'rm -rf "$ROOT_TMP"' EXIT

PASS=0
FAIL=0

assert_exit() {
  local description="$1"
  local expected="$2"
  local repo_dir="$3"
  local output
  output="$(bash "$VALIDATOR" "$repo_dir" 2>&1)"
  local actual=$?
  if [[ "$actual" -eq "$expected" ]]; then
    echo "[PASS] $description"
    PASS=$((PASS + 1))
  else
    echo "[FAIL] $description (esperado exit=$expected, obtido exit=$actual)"
    echo "$output" | sed 's/^/    /'
    FAIL=$((FAIL + 1))
  fi
}

# --- fixture base: formato ADR-0011 (sem docs/context/journeys/) ---
make_base_context() {
  local dir="$1"
  mkdir -p "$dir/docs/context/domains"
  cat > "$dir/AGENTS.md" << 'EOF'
# APM de teste
EOF
  cat > "$dir/catalog-info.yaml" << 'EOF'
apiVersion: backstage.io/v1alpha1
kind: System
EOF
  for f in overview integrations data-model glossary doubts golden-questions sources; do
    cat > "$dir/docs/context/$f.md" << EOF
---
apm_id: APM0000000
type: $f
owner: squad-teste
last_reviewed: 2026-11-10
validation_status: pendente
---

# Conteudo de teste ($f)
EOF
  done
  cat > "$dir/docs/context/_progress.md" << 'EOF'
# Progresso do levantamento — APM0000000
EOF
  cat > "$dir/docs/context/domains/dominio-teste.md" << 'EOF'
---
apm_id: APM0000000
type: domain
owner: squad-teste
last_reviewed: 2026-11-10
validation_status: pendente
---

# Dominio: Teste
EOF
}

# --- cenario 1: formato antigo, sem journeys/ — deve passar ---
s1="$ROOT_TMP/s1-formato-antigo"
mkdir -p "$s1"
make_base_context "$s1"
assert_exit "Cenário 1 — formato antigo (sem journeys/) passa" 0 "$s1"

# --- cenario 2: formato novo, valido — deve passar ---
make_valid_journey() {
  local dir="$1"
  mkdir -p "$dir/docs/context/journeys"
  cat > "$dir/docs/context/journeys/JRN-001-teste.md" << 'EOF'
---
apm_id: APM0000000
type: journey
journey_id: JRN-001
domain: teste
rule_ids: [RN-001]
components: [componente-teste]
owner: squad-teste
last_reviewed: 2026-11-10
validation_status: pendente
---

# JRN-001: Jornada de teste

## Resumo executivo
Jornada ficticia usada apenas para teste do validador.

## RN-001: Regra de teste
**Confiança**: `[I]` — **Fonte**: `arquivo:10`
**Tipo**: validação de entrada — **Criticidade**: operacional

### Em linguagem de negócio
Regra ficticia para fins de teste.

### Quando se aplica
Sempre, neste cenario de teste.

### Condições e resultado
| Condição | Resultado | Código/mensagem |
|---|---|---|
| condição fictícia | resultado fictício | N/A |

### Rastreabilidade técnica
`ClasseTeste#metodoTeste — arquivo.java:10`
EOF
  cat > "$dir/docs/context/business-rules.md" << 'EOF'
---
apm_id: APM0000000
type: business-rules
owner: squad-teste
last_reviewed: 2026-11-10
validation_status: pendente
---

# Catálogo de regras de negócio

## Índice por jornada

| JRN | RN | Nome | Tipo | Criticidade | Confiança |
|---|---|---|---|---|---|
| JRN-001 | RN-001 | Regra de teste | validação de entrada | operacional | `[I]` |
EOF
  cat > "$dir/docs/context/journeys.md" << 'EOF'
---
apm_id: APM0000000
type: journey
owner: squad-teste
last_reviewed: 2026-11-10
validation_status: pendente
---

# Jornadas ponta a ponta — índice

| JRN | Nome | Link |
|---|---|---|
| JRN-001 | Jornada de teste | [journeys/JRN-001-teste.md](journeys/JRN-001-teste.md) |
EOF
  cat > "$dir/mkdocs.yml" << 'EOF'
nav:
  - Jornadas:
      - JRN-001: context/journeys/JRN-001-teste.md
EOF
}

s2="$ROOT_TMP/s2-formato-novo-valido"
mkdir -p "$s2"
make_base_context "$s2"
make_valid_journey "$s2"
assert_exit "Cenário 2 — formato novo válido (journeys/ + business-rules.md) passa" 0 "$s2"

# --- cenario 3: RN sem "Rastreabilidade tecnica" — falha C1 ---
s3="$ROOT_TMP/s3-sem-rastreabilidade"
mkdir -p "$s3"
make_base_context "$s3"
make_valid_journey "$s3"
# remove a secao de rastreabilidade tecnica do cartao
python3 - "$s3/docs/context/journeys/JRN-001-teste.md" << 'PYEOF'
import sys
path = sys.argv[1]
with open(path) as f:
    content = f.read()
content = content.replace(
    "### Rastreabilidade técnica\n`ClasseTeste#metodoTeste — arquivo.java:10`\n",
    ""
)
with open(path, "w") as f:
    f.write(content)
PYEOF
assert_exit "Cenário 3 — RN sem Rastreabilidade técnica falha (C1)" 1 "$s3"

# --- cenario 4: RN definida mas fora do catalogo — falha C2 ---
s4="$ROOT_TMP/s4-fora-do-catalogo"
mkdir -p "$s4"
make_base_context "$s4"
make_valid_journey "$s4"
cat > "$s4/docs/context/business-rules.md" << 'EOF'
---
apm_id: APM0000000
type: business-rules
owner: squad-teste
last_reviewed: 2026-11-10
validation_status: pendente
---

# Catálogo de regras de negócio

## Índice por jornada

(catálogo vazio de propósito — a regra definida em journeys/ não foi indexada aqui)
EOF
assert_exit "Cenário 4 — RN definida fora do catálogo falha (C2)" 1 "$s4"

# --- cenario 5: referencia pendente (RN mencionada mas nunca definida) — falha C2 ---
s5="$ROOT_TMP/s5-referencia-pendente"
mkdir -p "$s5"
make_base_context "$s5"
make_valid_journey "$s5"
cat >> "$s5/docs/context/domains/dominio-teste.md" << 'EOF'

Ver RN-999 para detalhes (nunca definida em journeys/).
EOF
assert_exit "Cenário 5 — referência a RN-999 nunca definida falha (C2)" 1 "$s5"

# --- cenario 5b: mencao a "JRN-042" (jornada inexistente) nao deve ser confundida com "RN-042" ---
s5b="$ROOT_TMP/s5b-jrn-nao-confunde-rn"
mkdir -p "$s5b"
make_base_context "$s5b"
make_valid_journey "$s5b"
cat >> "$s5b/docs/context/domains/dominio-teste.md" << 'EOF'

Ver JRN-042 para o fluxo completo (jornada ainda nao migrada para journeys/, mencao valida em prosa).
EOF
assert_exit "Cenário 5b — menção a JRN-042 não é confundida com referência a RN-042 (C2)" 0 "$s5b"

# --- cenario 6: journey_id divergente do H1 — falha C3 ---
s6="$ROOT_TMP/s6-journey-id-divergente"
mkdir -p "$s6"
make_base_context "$s6"
make_valid_journey "$s6"
sed -i.bak 's/^journey_id: JRN-001/journey_id: JRN-002/' "$s6/docs/context/journeys/JRN-001-teste.md"
assert_exit "Cenário 6 — journey_id do frontmatter diverge do H1 falha (C3)" 1 "$s6"

# --- cenario 7: RN duplicada em duas jornadas — falha (unicidade de IDs) ---
s7="$ROOT_TMP/s7-rn-duplicada"
mkdir -p "$s7"
make_base_context "$s7"
make_valid_journey "$s7"
cat > "$s7/docs/context/journeys/JRN-002-outra.md" << 'EOF'
---
apm_id: APM0000000
type: journey
journey_id: JRN-002
domain: teste
rule_ids: [RN-001]
components: [componente-teste]
owner: squad-teste
last_reviewed: 2026-11-10
validation_status: pendente
---

# JRN-002: Outra jornada de teste

## RN-001: Regra de teste duplicada
**Confiança**: `[I]` — **Fonte**: `arquivo:20`
**Tipo**: validação de entrada — **Criticidade**: operacional

### Em linguagem de negócio
Mesma regra, redefinida indevidamente em outra jornada.

### Rastreabilidade técnica
`ClasseTeste#metodoTeste — arquivo.java:20`
EOF
assert_exit "Cenário 7 — RN-001 duplicada em duas jornadas falha (unicidade de IDs)" 1 "$s7"

# --- cenario 8: credencial no cartao de regra — falha V8 ---
s8="$ROOT_TMP/s8-credencial"
mkdir -p "$s8"
make_base_context "$s8"
make_valid_journey "$s8"
cat >> "$s8/docs/context/journeys/JRN-001-teste.md" << 'EOF'

### Parâmetros configuráveis (exemplo inseguro de propósito)
password = supersecret123
EOF
assert_exit "Cenário 8 — credencial literal no cartão falha (V8)" 1 "$s8"

echo ""
echo "Resumo: $PASS passaram, $FAIL falharam."
if [[ "$FAIL" -gt 0 ]]; then
  exit 1
fi
exit 0
