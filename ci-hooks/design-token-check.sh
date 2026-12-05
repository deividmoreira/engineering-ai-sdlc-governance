#!/usr/bin/env bash
# design-token-check.sh — Detecta valores visuais hardcoded que deveriam usar design tokens
# Enforcement: Pre-commit / Pre-PR / CI pipeline (bloqueante)
# Referência: .github/instructions/design-system-standards.md, guardrails GR-FDS-01

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
EXIT_CODE=0
VIOLATIONS=0

# Cores para output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

echo "🎨 Design Token Check — verificando valores hardcoded..."
echo "---"

# Padrões de arquivos frontend
FILE_PATTERNS=()
# Web (React/Angular)
FILE_PATTERNS+=("*.tsx" "*.jsx" "*.ts" "*.scss" "*.css" "*.html")
# Flutter
FILE_PATTERNS+=("*.dart")

# Construir argumento de include para grep
INCLUDE_ARGS=""
for pattern in "${FILE_PATTERNS[@]}"; do
  INCLUDE_ARGS="$INCLUDE_ARGS --include=$pattern"
done

# Diretórios a ignorar
EXCLUDE_DIRS="node_modules|dist|build|coverage|.storybook|storybook-static|.angular|.dart_tool|.pub-cache"

# ─────────────────────────────────────────────
# 1. Cores hex hardcoded (#XXXXXX ou #XXX)
# ─────────────────────────────────────────────
# Whitelist: SVG fills, comentários, strings de teste, variáveis CSS (onde se define o token)
HEX_PATTERN='#[0-9a-fA-F]{3,8}\b'

echo ""
echo "📌 Verificando cores hex hardcoded..."

RESULTS=$(grep -rn $INCLUDE_ARGS -E "$HEX_PATTERN" . \
  --exclude-dir="{${EXCLUDE_DIRS}}" \
  2>/dev/null | \
  grep -v -E '(\.svg:|//.*#|/\*.*#|\*.*#|<!--.*#|test\.|spec\.|\.test\.|\.spec\.|stories\.|\.stories\.|_variables\.|variables\.|tokens\.|preset\.|palette\.|colors\.)' | \
  grep -v -E '(sourceMappingURL|--fiserv-|var\(--|Color\(0x|generateColorShades)' || true)

if [ -n "$RESULTS" ]; then
  echo -e "${RED}❌ Cores hex hardcoded encontradas:${NC}"
  echo "$RESULTS" | head -30
  VIOLATIONS=$((VIOLATIONS + $(echo "$RESULTS" | wc -l)))
else
  echo -e "${GREEN}✅ Nenhuma cor hex hardcoded encontrada${NC}"
fi

# ─────────────────────────────────────────────
# 2. Pixel values para propriedades tokenizáveis
# ─────────────────────────────────────────────
echo ""
echo "📌 Verificando pixel values hardcoded (padding, margin, font-size, border-radius, gap)..."

PIXEL_PATTERN='(padding|margin|font-size|border-radius|gap|border-width):\s*[0-9]+px'

RESULTS=$(grep -rn $INCLUDE_ARGS -E "$PIXEL_PATTERN" . \
  --exclude-dir="{${EXCLUDE_DIRS}}" \
  2>/dev/null | \
  grep -v -E '(\.svg:|test\.|spec\.|stories\.|tokens\.|preset\.|_variables\.|variables\.|//.*px|/\*.*px)' | \
  grep -v -E '(0px|1px)' || true)  # 0px e 1px (bordas) são aceitáveis

if [ -n "$RESULTS" ]; then
  echo -e "${YELLOW}⚠️  Pixel values hardcoded encontrados (avaliar uso de token):${NC}"
  echo "$RESULTS" | head -20
  VIOLATIONS=$((VIOLATIONS + $(echo "$RESULTS" | wc -l)))
else
  echo -e "${GREEN}✅ Nenhum pixel value hardcoded encontrado${NC}"
fi

# ─────────────────────────────────────────────
# 3. Font-family hardcoded (web)
# ─────────────────────────────────────────────
echo ""
echo "📌 Verificando font-family hardcoded..."

FONT_PATTERN='font-family:\s*["\x27]'

RESULTS=$(grep -rn --include="*.scss" --include="*.css" --include="*.tsx" --include="*.html" \
  -E "$FONT_PATTERN" . \
  --exclude-dir="{${EXCLUDE_DIRS}}" \
  2>/dev/null | \
  grep -v -E '(fonts\.|fontface|@font-face|variables\.|tokens\.|preset\.)' || true)

if [ -n "$RESULTS" ]; then
  echo -e "${YELLOW}⚠️  Font-family hardcoded encontrado:${NC}"
  echo "$RESULTS" | head -10
  VIOLATIONS=$((VIOLATIONS + $(echo "$RESULTS" | wc -l)))
else
  echo -e "${GREEN}✅ Nenhum font-family hardcoded encontrado${NC}"
fi

# ─────────────────────────────────────────────
# 4. !important em propriedades tokenizáveis (web)
# ─────────────────────────────────────────────
echo ""
echo "📌 Verificando !important em propriedades tokenizáveis..."

IMPORTANT_PATTERN='(color|background|padding|margin|font-size|border-radius|border-color).*!important'

RESULTS=$(grep -rn --include="*.scss" --include="*.css" \
  -E "$IMPORTANT_PATTERN" . \
  --exclude-dir="{${EXCLUDE_DIRS}}" \
  2>/dev/null | \
  grep -v -E '(prefers-reduced-motion|sr-only|skip-link)' || true)

if [ -n "$RESULTS" ]; then
  echo -e "${RED}❌ !important em propriedades tokenizáveis:${NC}"
  echo "$RESULTS" | head -10
  VIOLATIONS=$((VIOLATIONS + $(echo "$RESULTS" | wc -l)))
else
  echo -e "${GREEN}✅ Nenhum !important em propriedades tokenizáveis${NC}"
fi

# ─────────────────────────────────────────────
# 5. Flutter — Color() e EdgeInsets com literal (Dart)
# ─────────────────────────────────────────────
echo ""
echo "📌 Verificando valores hardcoded em Dart (Color, EdgeInsets, TextStyle)..."

DART_PATTERN='(Color\(0x|EdgeInsets\.(all|symmetric|only|fromLTRB)\([0-9]|TextStyle\(fontSize:\s*[0-9])'

RESULTS=$(grep -rn --include="*.dart" -E "$DART_PATTERN" . \
  --exclude-dir="{${EXCLUDE_DIRS}}" \
  2>/dev/null | \
  grep -v -E '(test/|_test\.dart|theme\.|fiserv_|tokens\.|colors\.|spacing\.|radius\.)' || true)

if [ -n "$RESULTS" ]; then
  echo -e "${YELLOW}⚠️  Valores hardcoded em Dart encontrados:${NC}"
  echo "$RESULTS" | head -20
  VIOLATIONS=$((VIOLATIONS + $(echo "$RESULTS" | wc -l)))
else
  echo -e "${GREEN}✅ Nenhum valor hardcoded em Dart encontrado${NC}"
fi

# ─────────────────────────────────────────────
# Resultado final
# ─────────────────────────────────────────────
echo ""
echo "---"
if [ "$VIOLATIONS" -gt 0 ]; then
  echo -e "${RED}❌ $VIOLATIONS violações de design token encontradas${NC}"
  echo ""
  echo "💡 Use design tokens em vez de valores hardcoded:"
  echo "   CSS:     var(--fiserv-color-primary-500)"
  echo "   Tailwind: bg-primary-500 p-4 rounded-md"
  echo "   Flutter:  Theme.of(context).colorScheme.primary"
  echo "   Flutter:  FiservSpacing.md, FiservRadius.lg"
  echo ""
  echo "📖 Ref: .github/instructions/design-system-standards.md"
  exit 1
else
  echo -e "${GREEN}✅ Nenhuma violação de design token encontrada${NC}"
  exit 0
fi
