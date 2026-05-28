#!/usr/bin/env bash
# frontend-performance-check.sh — Verifica bundle size e Lighthouse scores
# Enforcement: CI pipeline (bloqueante)
# Referência: .github/instructions/frontend-standards.md, guardrails GR-FDS-05

set -euo pipefail

EXIT_CODE=0

# Cores para output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

# Budgets (variáveis de ambiente com defaults)
BUDGET_INITIAL_KB="${BUDGET_INITIAL_KB:-200}"        # 200KB gzipped
BUDGET_CHUNK_KB="${BUDGET_CHUNK_KB:-100}"             # 100KB per chunk
LIGHTHOUSE_PERF="${LIGHTHOUSE_PERF:-90}"              # Performance score
LIGHTHOUSE_A11Y="${LIGHTHOUSE_A11Y:-90}"              # Accessibility score
LIGHTHOUSE_BP="${LIGHTHOUSE_BP:-90}"                  # Best Practices score

echo "⚡ Frontend Performance Check..."
echo "---"
echo "📏 Budgets:"
echo "   Initial bundle: ≤ ${BUDGET_INITIAL_KB}KB gzipped"
echo "   Lighthouse Performance: ≥ ${LIGHTHOUSE_PERF}"
echo "   Lighthouse Accessibility: ≥ ${LIGHTHOUSE_A11Y}"
echo ""

# ─────────────────────────────────────────────
# Detectar stack e build output
# ─────────────────────────────────────────────
BUILD_DIR=""

if [ -f "angular.json" ]; then
  echo "📦 Stack: Angular"
  # Extrair output path do angular.json
  BUILD_DIR=$(cat angular.json | grep -o '"outputPath":\s*"[^"]*"' | head -1 | cut -d'"' -f4 2>/dev/null || echo "dist")
elif [ -f "vite.config.ts" ] || [ -f "vite.config.js" ]; then
  echo "📦 Stack: React (Vite)"
  BUILD_DIR="dist"
elif [ -f "next.config.js" ] || [ -f "next.config.mjs" ]; then
  echo "📦 Stack: Next.js"
  BUILD_DIR=".next"
elif [ -f "package.json" ]; then
  echo "📦 Stack: Web (genérico)"
  BUILD_DIR="dist"
fi

# ─────────────────────────────────────────────
# 1. Bundle size check
# ─────────────────────────────────────────────
echo ""
echo "📌 Verificando bundle size..."

if [ -d "$BUILD_DIR" ]; then
  # Procurar arquivos JS no build output
  JS_FILES=$(find "$BUILD_DIR" -name "*.js" -not -name "*.map" 2>/dev/null || true)

  if [ -n "$JS_FILES" ]; then
    TOTAL_SIZE=0
    OVER_BUDGET=false

    echo ""
    echo "   Arquivo                                          Tamanho (gzip)"
    echo "   ──────────────────────────────────────────────── ───────────────"

    while IFS= read -r file; do
      [ -z "$file" ] && continue

      # Calcular tamanho gzipped
      if command -v gzip &>/dev/null; then
        GZIP_SIZE=$(gzip -c "$file" | wc -c | tr -d ' ')
      else
        GZIP_SIZE=$(wc -c < "$file" | tr -d ' ')
      fi

      GZIP_KB=$((GZIP_SIZE / 1024))
      TOTAL_SIZE=$((TOTAL_SIZE + GZIP_SIZE))
      FILENAME=$(basename "$file")

      # Verificar se é chunk principal ou lazy
      if echo "$FILENAME" | grep -qE "^(main|index|app|vendor|polyfills|runtime)"; then
        if [ "$GZIP_KB" -gt "$BUDGET_INITIAL_KB" ]; then
          echo -e "   ${RED}❌ $FILENAME: ${GZIP_KB}KB (budget: ${BUDGET_INITIAL_KB}KB)${NC}"
          OVER_BUDGET=true
        else
          echo -e "   ${GREEN}✅ $FILENAME: ${GZIP_KB}KB${NC}"
        fi
      else
        if [ "$GZIP_KB" -gt "$BUDGET_CHUNK_KB" ]; then
          echo -e "   ${YELLOW}⚠️  $FILENAME: ${GZIP_KB}KB (budget chunk: ${BUDGET_CHUNK_KB}KB)${NC}"
        else
          echo "   ✅ $FILENAME: ${GZIP_KB}KB"
        fi
      fi
    done <<< "$JS_FILES"

    TOTAL_KB=$((TOTAL_SIZE / 1024))
    echo ""
    echo "   Total JS (gzip): ${TOTAL_KB}KB"

    if [ "$OVER_BUDGET" = true ]; then
      echo -e "${RED}❌ Bundle principal excede o budget de ${BUDGET_INITIAL_KB}KB${NC}"
      EXIT_CODE=1
    else
      echo -e "${GREEN}✅ Bundle dentro do budget${NC}"
    fi
  else
    echo -e "${YELLOW}⚠️  Nenhum arquivo JS encontrado em $BUILD_DIR${NC}"
    echo "   Execute o build antes: npm run build"
  fi
else
  echo -e "${YELLOW}⚠️  Build não encontrado em $BUILD_DIR${NC}"
  echo "   Execute o build antes: npm run build"
fi

# ─────────────────────────────────────────────
# 2. Lighthouse CI (se disponível)
# ─────────────────────────────────────────────
echo ""
echo "📌 Verificando Lighthouse CI..."

APP_URL="${APP_URL:-}"
LHCI_AVAILABLE=false

if command -v lhci &>/dev/null; then
  LHCI_AVAILABLE=true
elif npx --yes @lhci/cli --version &>/dev/null 2>&1; then
  LHCI_AVAILABLE=true
fi

if [ "$LHCI_AVAILABLE" = true ] && [ -n "$APP_URL" ]; then
  echo "🔍 Executando Lighthouse em $APP_URL..."

  LHCI_OUTPUT=$(npx @lhci/cli collect --url="$APP_URL" --numberOfRuns=1 2>&1 || true)

  # Parsear scores (simplificado — em produção usar lhci assert)
  PERF_SCORE=$(echo "$LHCI_OUTPUT" | grep -o "performance: [0-9]*" | head -1 | grep -o "[0-9]*" || echo "")
  A11Y_SCORE=$(echo "$LHCI_OUTPUT" | grep -o "accessibility: [0-9]*" | head -1 | grep -o "[0-9]*" || echo "")

  if [ -n "$PERF_SCORE" ]; then
    if [ "$PERF_SCORE" -lt "$LIGHTHOUSE_PERF" ]; then
      echo -e "${RED}❌ Lighthouse Performance: ${PERF_SCORE} (mínimo: ${LIGHTHOUSE_PERF})${NC}"
      EXIT_CODE=1
    else
      echo -e "${GREEN}✅ Lighthouse Performance: ${PERF_SCORE}${NC}"
    fi
  fi

  if [ -n "$A11Y_SCORE" ]; then
    if [ "$A11Y_SCORE" -lt "$LIGHTHOUSE_A11Y" ]; then
      echo -e "${RED}❌ Lighthouse Accessibility: ${A11Y_SCORE} (mínimo: ${LIGHTHOUSE_A11Y})${NC}"
      EXIT_CODE=1
    else
      echo -e "${GREEN}✅ Lighthouse Accessibility: ${A11Y_SCORE}${NC}"
    fi
  fi
else
  if [ -z "$APP_URL" ]; then
    echo -e "${YELLOW}⚠️  APP_URL não definida — Lighthouse CI ignorado${NC}"
    echo "   Defina APP_URL para executar Lighthouse"
  else
    echo -e "${YELLOW}⚠️  @lhci/cli não disponível — instale com: npm i -g @lhci/cli${NC}"
  fi
fi

# ─────────────────────────────────────────────
# 3. Dependências não utilizadas
# ─────────────────────────────────────────────
echo ""
echo "📌 Verificando dependências não utilizadas..."

if command -v npx &>/dev/null && [ -f "package.json" ]; then
  UNUSED=$(npx depcheck --skip-missing 2>/dev/null | grep "Unused dependencies" -A 100 | grep "^\* " | head -10 || true)

  if [ -n "$UNUSED" ]; then
    echo -e "${YELLOW}⚠️  Dependências possivelmente não utilizadas:${NC}"
    echo "$UNUSED"
  else
    echo -e "${GREEN}✅ Nenhuma dependência não utilizada detectada${NC}"
  fi
fi

# ─────────────────────────────────────────────
# Resultado final
# ─────────────────────────────────────────────
echo ""
echo "---"
if [ "$EXIT_CODE" -ne 0 ]; then
  echo -e "${RED}❌ Verificação de performance falhou${NC}"
  echo ""
  echo "💡 Dicas:"
  echo "   - Code splitting: lazy load rotas e componentes pesados"
  echo "   - Tree shaking: imports nomeados, sem barrel re-exports com side effects"
  echo "   - Imagens: WebP/AVIF, lazy loading, srcset"
  echo "   - Fonts: font-display: swap, preload"
  echo ""
  echo "📖 Ref: .github/instructions/frontend-standards.md"
  exit 1
else
  echo -e "${GREEN}✅ Verificação de performance passou${NC}"
  exit 0
fi
