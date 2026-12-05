#!/usr/bin/env bash
# dependency-license-check.sh — Verifica licenças de dependências contra política corporativa
# Enforcement: CI pipeline (alerta — algumas licenças requerem aprovação jurídica)
# Referência: .github/instructions/supply-chain-security.md, .github/instructions/guardrails.md GR-SEC-07

set -euo pipefail

EXIT_CODE=0
VIOLATIONS=0
WARNINGS=0

RED='\033[0;31m'
YELLOW='\033[1;33m'
GREEN='\033[0;32m'
BLUE='\033[0;34m'
NC='\033[0m'

echo "⚖️  Dependency License Check — verificando licenças de dependências..."
echo "---"

# ─────────────────────────────────────────────────────────────
# Listas de licenças
# ─────────────────────────────────────────────────────────────

ALLOWED_LICENSES=(
  "Apache-2.0" "Apache 2.0" "Apache License 2.0"
  "MIT"
  "BSD-2-Clause" "BSD-3-Clause" "BSD 2-Clause" "BSD 3-Clause"
  "ISC"
  "CC0-1.0" "CC0"
  "Unlicense"
  "0BSD"
)

REVIEW_REQUIRED_LICENSES=(
  "LGPL-2.0" "LGPL-2.1" "LGPL-3.0"
  "MPL-2.0" "Mozilla Public License"
  "CDDL" "Common Development"
  "EPL-1.0" "EPL-2.0" "Eclipse Public License"
  "EUPL"
)

BLOCKED_LICENSES=(
  "GPL-2.0" "GPL-3.0" "GNU General Public License"
  "AGPL-3.0" "AGPL" "Affero"
  "SSPL"
  "CC-BY-SA" "Creative Commons Attribution Share"
  "BUSL" "Business Source License"
)

# ─────────────────────────────────────────────────────────────
# 1. Verificar dependências npm (se package.json existir)
# ─────────────────────────────────────────────────────────────
if [ -f "package.json" ]; then
  echo ""
  echo "📌 Verificando licenças npm..."

  if command -v npx > /dev/null 2>&1 && [ -d "node_modules" ]; then
    # Usar license-checker se disponível
    if npx license-checker --version > /dev/null 2>&1; then
      LICENSE_OUTPUT=$(npx license-checker --json --production 2>/dev/null || echo "{}")

      NPM_VIOLATIONS=0
      NPM_REVIEWS=0
      while IFS= read -r line; do
        PKG=$(echo "$line" | python3 -c "import sys,json; d=json.loads(sys.stdin.read()); print(list(d.keys())[0] if d else '')" 2>/dev/null || echo "")
        LICENSE=$(echo "$line" | python3 -c "import sys,json; d=json.loads(sys.stdin.read()); k=list(d.keys()); print(d[k[0]].get('licenses','') if k else '')" 2>/dev/null || echo "")

        for blocked in "${BLOCKED_LICENSES[@]}"; do
          if echo "$LICENSE" | grep -qi "$blocked" 2>/dev/null; then
            echo -e "${RED}❌ Licença proibida: $PKG — $LICENSE${NC}"
            VIOLATIONS=$((VIOLATIONS + 1))
            NPM_VIOLATIONS=$((NPM_VIOLATIONS + 1))
          fi
        done

        for review in "${REVIEW_REQUIRED_LICENSES[@]}"; do
          if echo "$LICENSE" | grep -qi "$review" 2>/dev/null; then
            echo -e "${YELLOW}⚠️  Revisão necessária: $PKG — $LICENSE${NC}"
            WARNINGS=$((WARNINGS + 1))
            NPM_REVIEWS=$((NPM_REVIEWS + 1))
          fi
        done
      done < <(echo "$LICENSE_OUTPUT" | python3 -c "
import sys, json
d = json.loads(sys.stdin.read())
for k, v in d.items():
  print(json.dumps({k: v}))
" 2>/dev/null)

      if [ "$NPM_VIOLATIONS" -eq 0 ] && [ "$NPM_REVIEWS" -eq 0 ]; then
        echo -e "${GREEN}✅ Licenças npm dentro da política corporativa${NC}"
      fi
    else
      echo -e "${YELLOW}⚠️  license-checker não disponível — instale com: npm install -g license-checker${NC}"
      WARNINGS=$((WARNINGS + 1))
    fi
  else
    echo -e "${YELLOW}⚠️  node_modules não encontrado — execute npm install antes de verificar licenças${NC}"
    WARNINGS=$((WARNINGS + 1))
  fi
fi

# ─────────────────────────────────────────────────────────────
# 2. Verificar SBOM (se disponível) para todas as stacks
# ─────────────────────────────────────────────────────────────
SBOM_FILES=()
for f in target/bom.xml bom.xml bom.json target/bom.json build/bom.xml; do
  if [ -f "$f" ]; then
    SBOM_FILES+=("$f")
  fi
done

if [ ${#SBOM_FILES[@]} -gt 0 ]; then
  echo ""
  echo "📌 Verificando licenças via SBOM..."

  for sbom_file in "${SBOM_FILES[@]}"; do
    echo -e "${BLUE}   Analisando: $sbom_file${NC}"

    if command -v python3 > /dev/null 2>&1; then
      python3 -c "
import sys

blocked = ['GPL-2.0','GPL-3.0','AGPL','Affero','SSPL','GPL-2','GPL-3']
review_needed = ['LGPL','MPL-2','EPL','CDDL','EUPL']

try:
  if '$sbom_file'.endswith('.json'):
    import json
    with open('$sbom_file') as f:
      data = json.load(f)
    components = data.get('components', [])
    for comp in components:
      licenses = comp.get('licenses', [])
      for lic in licenses:
        lic_id = lic.get('license', {}).get('id', '') or lic.get('license', {}).get('name', '')
        name = comp.get('name', 'unknown')
        for b in blocked:
          if b.lower() in lic_id.lower():
            print(f'BLOCKED|{name}|{lic_id}')
        for r in review_needed:
          if r.lower() in lic_id.lower():
            print(f'REVIEW|{name}|{lic_id}')
  else:
    # XML básico — grep por licenças conhecidas
    import re
    with open('$sbom_file') as f:
      content = f.read()
    for blocked_lic in blocked:
      if blocked_lic.lower() in content.lower():
        print(f'BLOCKED|unknown|{blocked_lic} (encontrado em XML — revisar manualmente)')
except Exception as e:
  print(f'INFO|parse_error|{e}')
" 2>/dev/null | while IFS='|' read -r status pkg license; do
        case "$status" in
          BLOCKED)
            echo -e "${RED}❌ Licença proibida no SBOM: $pkg — $license${NC}"
            VIOLATIONS=$((VIOLATIONS + 1))
            ;;
          REVIEW)
            echo -e "${YELLOW}⚠️  Requer revisão jurídica: $pkg — $license${NC}"
            WARNINGS=$((WARNINGS + 1))
            ;;
        esac
      done
    fi
  done
  echo -e "${GREEN}✅ Análise SBOM concluída${NC}"
else
  echo ""
  echo -e "${YELLOW}⚠️  SBOM não encontrado — análise de licenças limitada${NC}"
  echo "   Gere SBOM primeiro: ver .github/instructions/supply-chain-security.md"
  WARNINGS=$((WARNINGS + 1))
fi

# ─────────────────────────────────────────────────────────────
# Resultado final
# ─────────────────────────────────────────────────────────────
echo ""
echo "---"
echo "📊 Resultado: $VIOLATIONS violações | $WARNINGS avisos"
echo ""

if [ "$VIOLATIONS" -gt 0 ]; then
  echo -e "${RED}❌ $VIOLATIONS licença(s) proibida(s) detectada(s)${NC}"
  echo ""
  echo "🛠️  Ações necessárias:"
  echo "   1. Remover ou substituir dependências com licenças proibidas"
  echo "   2. Para licenças LGPL/MPL/EPL: abrir processo de aprovação jurídica"
  echo "   3. Consultar: .github/instructions/supply-chain-security.md#licenças-permitidas-e-proibidas"
  echo ""
  echo "📖 Ref: .github/instructions/guardrails.md GR-SEC-07"
  exit 1
elif [ "$WARNINGS" -gt 0 ]; then
  echo -e "${YELLOW}⚠️  $WARNINGS licença(s) requerem revisão jurídica — não bloqueante${NC}"
  echo ""
  echo "   Abrir issue de governança para aprovação antes de release"
  echo "📖 Ref: governance/exception-process.md"
  exit 0
else
  echo -e "${GREEN}✅ Todas as licenças estão dentro da política corporativa${NC}"
  exit 0
fi
