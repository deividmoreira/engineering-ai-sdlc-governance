#!/usr/bin/env bash
# slo-definition-check.sh — Verifica existência e completude de docs/slo.md antes de release
# Enforcement: Antes de release (alerta bloqueante para ausência de SLO)
# Referência: .github/instructions/slo-governance.md, .github/instructions/guardrails.md GR-OPS-06

set -euo pipefail

EXIT_CODE=0
VIOLATIONS=0
WARNINGS=0

RED='\033[0;31m'
YELLOW='\033[1;33m'
GREEN='\033[0;32m'
NC='\033[0m'

# Check se é fase pilot (bypass permitido por 60 dias)
IS_PILOT="${SLO_PILOT_MODE:-false}"
SLO_FILE="${SLO_FILE_PATH:-docs/slo.md}"

echo "📊 SLO Definition Check — verificando definição de SLO..."
echo "---"

# ─────────────────────────────────────────────────────────────
# 1. Verificar existência do arquivo SLO
# ─────────────────────────────────────────────────────────────
echo ""
echo "📌 Verificando existência de $SLO_FILE..."

if [ ! -f "$SLO_FILE" ]; then
  if [ "$IS_PILOT" = "true" ]; then
    echo -e "${YELLOW}⚠️  $SLO_FILE não encontrado — modo PILOT ativo, bloqueante desabilitado${NC}"
    echo "   ⚠️  Defina SLO antes de 60 dias em produção"
    WARNINGS=$((WARNINGS + 1))
  else
    echo -e "${RED}❌ $SLO_FILE não encontrado${NC}"
    echo "   Todo serviço em produção deve ter SLOs definidos"
    echo "   Ref: .github/instructions/slo-governance.md"
    VIOLATIONS=$((VIOLATIONS + 1))
  fi
else
  echo -e "${GREEN}✅ $SLO_FILE encontrado${NC}"

  # ─────────────────────────────────────────────────────────────
  # 2. Verificar seções obrigatórias no SLO
  # ─────────────────────────────────────────────────────────────
  echo ""
  echo "📌 Verificando seções obrigatórias no $SLO_FILE..."

  REQUIRED_SECTIONS=(
    "slo"
    "sli"
    "error.budget\|error_budget"
    "target\|meta\|objetivo"
    "alert\|alerta"
  )

  SECTION_VIOLATIONS=0
  for section in "${REQUIRED_SECTIONS[@]}"; do
    if ! grep -qi "$section" "$SLO_FILE" 2>/dev/null; then
      echo -e "${YELLOW}⚠️  Seção/campo '$section' não encontrado em $SLO_FILE${NC}"
      WARNINGS=$((WARNINGS + 1))
      SECTION_VIOLATIONS=$((SECTION_VIOLATIONS + 1))
    fi
  done

  if [ "$SECTION_VIOLATIONS" -eq 0 ]; then
    echo -e "${GREEN}✅ Seções obrigatórias presentes em $SLO_FILE${NC}"
  fi

  # ─────────────────────────────────────────────────────────────
  # 3. Verificar data de última atualização (SLO desatualizado)
  # ─────────────────────────────────────────────────────────────
  echo ""
  echo "📌 Verificando atualização de $SLO_FILE..."

  SLO_AGE_DAYS=0
  if command -v git > /dev/null 2>&1; then
    LAST_COMMIT=$(git log -1 --format="%ct" -- "$SLO_FILE" 2>/dev/null || echo "")
    if [ -n "$LAST_COMMIT" ]; then
      NOW=$(date +%s)
      SLO_AGE_DAYS=$(( (NOW - LAST_COMMIT) / 86400 ))
      if [ "$SLO_AGE_DAYS" -gt 90 ]; then
        echo -e "${YELLOW}⚠️  $SLO_FILE não atualizado há ${SLO_AGE_DAYS} dias (recomendado: revisão trimestral)${NC}"
        WARNINGS=$((WARNINGS + 1))
      else
        echo -e "${GREEN}✅ $SLO_FILE atualizado há ${SLO_AGE_DAYS} dias${NC}"
      fi
    fi
  fi

  # ─────────────────────────────────────────────────────────────
  # 4. Verificar runbooks referenciados
  # ─────────────────────────────────────────────────────────────
  echo ""
  echo "📌 Verificando runbooks..."

  if [ ! -d "docs/runbooks" ]; then
    echo -e "${YELLOW}⚠️  docs/runbooks/ não encontrado — runbooks são obrigatórios para serviços em produção${NC}"
    echo "   Ref: .github/instructions/guardrails.md GR-OPS-03"
    WARNINGS=$((WARNINGS + 1))
  else
    RUNBOOK_COUNT=$(find docs/runbooks -name "*.md" 2>/dev/null | wc -l)
    if [ "$RUNBOOK_COUNT" -eq 0 ]; then
      echo -e "${YELLOW}⚠️  docs/runbooks/ existe mas está vazio${NC}"
      WARNINGS=$((WARNINGS + 1))
    else
      echo -e "${GREEN}✅ ${RUNBOOK_COUNT} runbook(s) encontrado(s)${NC}"
    fi
  fi
fi

# ─────────────────────────────────────────────────────────────
# Resultado final
# ─────────────────────────────────────────────────────────────
echo ""
echo "---"
echo "📊 Resultado: $VIOLATIONS violações | $WARNINGS avisos"
echo ""

if [ "$VIOLATIONS" -gt 0 ]; then
  echo -e "${RED}❌ SLO não definido — release bloqueada${NC}"
  echo ""
  echo "🛠️  Ações necessárias:"
  echo "   1. Criar $SLO_FILE seguindo o template em .github/instructions/slo-governance.md"
  echo "   2. Definir SLIs, SLOs, error budget policy e alertas"
  echo "   3. Configurar alertas de burn rate na plataforma de observabilidade"
  echo ""
  echo "📖 Ref: .github/instructions/slo-governance.md, .github/instructions/guardrails.md GR-OPS-06"
  exit 1
elif [ "$WARNINGS" -gt 0 ]; then
  echo -e "${YELLOW}⚠️  $WARNINGS aviso(s) — SLO presente mas pode precisar de atenção${NC}"
  echo ""
  echo "📖 Ref: .github/instructions/slo-governance.md"
  exit 0
else
  echo -e "${GREEN}✅ SLO definido e completo${NC}"
  exit 0
fi
