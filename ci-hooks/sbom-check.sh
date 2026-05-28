#!/usr/bin/env bash
# sbom-check.sh — Verifica existência de SBOM e CVEs críticos/altos antes de release
# Enforcement: CI pipeline (bloqueante)
# Referência: .github/instructions/supply-chain-security.md, .github/instructions/guardrails.md GR-SEC-06

set -euo pipefail

EXIT_CODE=0
VIOLATIONS=0
WARNINGS=0

RED='\033[0;31m'
YELLOW='\033[1;33m'
GREEN='\033[0;32m'
NC='\033[0m'

# Caminhos configuráveis
SBOM_PATHS=(
  "target/bom.xml"          # Maven / CycloneDX
  "bom.xml"                 # raiz
  "bom.json"                # npm / CycloneDX JSON
  "target/bom.json"
  "build/bom.xml"           # Gradle
)

echo "📦 SBOM Check — verificando Software Bill of Materials..."
echo "---"

# ─────────────────────────────────────────────────────────────
# 1. Verificar existência do SBOM
# ─────────────────────────────────────────────────────────────
echo ""
echo "📌 Procurando arquivo SBOM..."

SBOM_FOUND=""
for path in "${SBOM_PATHS[@]}"; do
  if [ -f "$path" ]; then
    SBOM_FOUND="$path"
    break
  fi
done

if [ -z "$SBOM_FOUND" ]; then
  echo -e "${RED}❌ Nenhum SBOM encontrado${NC}"
  echo ""
  echo "   Caminhos verificados:"
  for path in "${SBOM_PATHS[@]}"; do
    echo "     - $path"
  done
  echo ""
  echo "🛠️  Para gerar SBOM:"
  echo "   Maven:  mvn org.cyclonedx:cyclonedx-maven-plugin:makeAggregateBom"
  echo "   npm:    npx @cyclonedx/cyclonedx-npm --output-file bom.json"
  echo "   Python: cyclonedx-py --output-format xml --output-file bom.xml"
  echo ""
  echo "📖 Ref: .github/instructions/supply-chain-security.md, .github/instructions/guardrails.md GR-SEC-06"
  VIOLATIONS=$((VIOLATIONS + 1))
else
  echo -e "${GREEN}✅ SBOM encontrado: $SBOM_FOUND${NC}"

  # ─────────────────────────────────────────────────────────────
  # 2. Validar idade do SBOM (deve ser gerado no pipeline atual)
  # ─────────────────────────────────────────────────────────────
  echo ""
  echo "📌 Verificando idade do SBOM..."

  SBOM_AGE_MINUTES=0
  if command -v find > /dev/null 2>&1; then
    # Checar se SBOM foi modificado nas últimas 2h (assume geração no pipeline)
    if ! find "$SBOM_FOUND" -mmin -120 2>/dev/null | grep -q "$SBOM_FOUND"; then
      echo -e "${YELLOW}⚠️  SBOM pode estar desatualizado (modificado há > 2h)${NC}"
      echo "   Recomendado: regenerar SBOM como parte do build pipeline"
      WARNINGS=$((WARNINGS + 1))
    else
      echo -e "${GREEN}✅ SBOM gerado recentemente${NC}"
    fi
  fi

  # ─────────────────────────────────────────────────────────────
  # 3. Verificar conteúdo do SBOM (básico)
  # ─────────────────────────────────────────────────────────────
  echo ""
  echo "📌 Verificando conteúdo do SBOM..."

  COMPONENT_COUNT=0
  if command -v python3 > /dev/null 2>&1; then
    if [[ "$SBOM_FOUND" == *.json ]]; then
      COMPONENT_COUNT=$(python3 -c "
import json, sys
try:
  with open('$SBOM_FOUND') as f:
    bom = json.load(f)
  components = bom.get('components', [])
  print(len(components))
except:
  print(0)
" 2>/dev/null || echo "0")
    elif [[ "$SBOM_FOUND" == *.xml ]]; then
      # Contar componentes no XML sem xmllint (pode não estar disponível)
      COMPONENT_COUNT=$(grep -c "<component " "$SBOM_FOUND" 2>/dev/null || echo "0")
    fi
  fi

  if [ "$COMPONENT_COUNT" -eq 0 ]; then
    echo -e "${YELLOW}⚠️  Não foi possível verificar conteúdo do SBOM ou SBOM está vazio${NC}"
    WARNINGS=$((WARNINGS + 1))
  else
    echo -e "${GREEN}✅ SBOM contém ${COMPONENT_COUNT} componente(s)${NC}"
  fi

  # ─────────────────────────────────────────────────────────────
  # 4. Verificar CVE report do Fortify SCA (se disponível)
  # ─────────────────────────────────────────────────────────────
  echo ""
  echo "📌 Verificando CVE report..."

  CVE_REPORT_PATHS=(
    "target/jobs/sonatype-lifecycle*.json"
    "target/jobs/fortify*.json"
    "vulnerabilities.json"
  )

  CVE_REPORT_FOUND=false
  for pattern in "${CVE_REPORT_PATHS[@]}"; do
    if ls $pattern > /dev/null 2>&1; then
      CVE_REPORT_FOUND=true
      echo -e "${GREEN}✅ CVE report encontrado: $(ls $pattern | head -1)${NC}"

      # Verificar severidades críticas/altas
      CRITICALS=0
      HIGHS=0
      FIRST_REPORT=$(ls $pattern | head -1)
      if command -v python3 > /dev/null 2>&1; then
        STATS=$(python3 -c "
import json, sys
try:
  with open('$FIRST_REPORT') as f:
    data = json.load(f)
  # Tentar estrutura Fortify / Sonatype
  components = data if isinstance(data, list) else data.get('components', data.get('issues', []))
  criticals = sum(1 for c in components if str(c.get('severity','') or c.get('threatLevel','')).lower() in ['critical','10'])
  highs = sum(1 for c in components if str(c.get('severity','') or c.get('threatLevel','')).lower() in ['high','8','9'])
  print(f'{criticals}|{highs}')
except:
  print('0|0')
" 2>/dev/null || echo "0|0")
        IFS='|' read -r CRITICALS HIGHS <<< "$STATS"
      fi

      if [ "$CRITICALS" -gt 0 ]; then
        echo -e "${RED}❌ ${CRITICALS} CVE(s) CRÍTICO(S) encontrado(s)${NC}"
        echo "   CVEs críticos bloqueiam release — remediar imediatamente"
        VIOLATIONS=$((VIOLATIONS + 1))
      fi
      if [ "$HIGHS" -gt 0 ]; then
        echo -e "${RED}❌ ${HIGHS} CVE(s) ALTO(S) encontrado(s)${NC}"
        echo "   CVEs altos bloqueiam release — prazo de remediação: 7 dias"
        VIOLATIONS=$((VIOLATIONS + 1))
      fi
      if [ "$CRITICALS" -eq 0 ] && [ "$HIGHS" -eq 0 ]; then
        echo -e "${GREEN}✅ Sem CVEs críticos ou altos${NC}"
      fi
      break
    fi
  done

  if [ "$CVE_REPORT_FOUND" = false ]; then
    echo -e "${YELLOW}⚠️  CVE report não encontrado — execute Fortify SCA antes de release${NC}"
    echo "   Ref: .github/instructions/guardrails.md GR-SEC-05"
    WARNINGS=$((WARNINGS + 1))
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
  echo -e "${RED}❌ Supply chain check falhou — release bloqueada${NC}"
  echo ""
  echo "📖 Ref: .github/instructions/supply-chain-security.md, .github/instructions/guardrails.md GR-SEC-06"
  exit 1
elif [ "$WARNINGS" -gt 0 ]; then
  echo -e "${YELLOW}⚠️  $WARNINGS aviso(s) — revisar antes de release${NC}"
  echo ""
  echo "📖 Ref: .github/instructions/supply-chain-security.md"
  exit 0
else
  echo -e "${GREEN}✅ Supply chain check aprovado${NC}"
  exit 0
fi
