#!/usr/bin/env bash
# accessibility-check.sh — Executa axe-core para verificar conformidade WCAG 2.1 AA
# Enforcement: CI pipeline (bloqueante)
# Referência: .github/instructions/accessibility-standards.md, guardrails GR-FDS-02

set -euo pipefail

EXIT_CODE=0

# Cores para output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

echo "♿ Accessibility Check — WCAG 2.1 AA..."
echo "---"

# ─────────────────────────────────────────────
# Detectar stack
# ─────────────────────────────────────────────
STACK=""
if [ -f "pubspec.yaml" ]; then
  STACK="flutter"
elif [ -f "angular.json" ]; then
  STACK="angular"
elif [ -f "package.json" ]; then
  STACK="web"
fi

echo "📦 Stack detectada: ${STACK:-desconhecida}"

# ─────────────────────────────────────────────
# Web (React / Angular) — axe-core via Storybook
# ─────────────────────────────────────────────
if [ "$STACK" = "web" ] || [ "$STACK" = "angular" ]; then
  echo ""
  echo "📌 Verificando axe-core no projeto..."

  # Verificar se axe-core está disponível
  if ! command -v npx &>/dev/null; then
    echo -e "${RED}❌ npx não encontrado. Instale Node.js 18+${NC}"
    exit 1
  fi

  # Verificar se há Storybook buildado ou servidor para testar
  STORYBOOK_URL="${STORYBOOK_URL:-}"
  APP_URL="${APP_URL:-}"

  if [ -d "storybook-static" ]; then
    echo "📖 Storybook estático encontrado em storybook-static/"
    echo "   Iniciando servidor local para testes..."

    # Iniciar servidor HTTP temporário
    npx http-server storybook-static -p 6007 --silent &
    HTTP_PID=$!
    sleep 3
    TARGET_URL="http://localhost:6007"

    # Executar axe-core
    echo ""
    echo "🔍 Executando axe-core em Storybook..."

    if npx @axe-core/cli "$TARGET_URL" --exit --rules wcag2a,wcag2aa 2>&1; then
      echo -e "${GREEN}✅ axe-core: 0 violações WCAG 2.1 AA${NC}"
    else
      echo -e "${RED}❌ axe-core: violações WCAG encontradas${NC}"
      EXIT_CODE=1
    fi

    # Parar servidor
    kill $HTTP_PID 2>/dev/null || true

  elif [ -n "$STORYBOOK_URL" ]; then
    echo "🔍 Executando axe-core em Storybook ($STORYBOOK_URL)..."

    if npx @axe-core/cli "$STORYBOOK_URL" --exit --rules wcag2a,wcag2aa 2>&1; then
      echo -e "${GREEN}✅ axe-core: 0 violações WCAG 2.1 AA${NC}"
    else
      echo -e "${RED}❌ axe-core: violações WCAG encontradas${NC}"
      EXIT_CODE=1
    fi

  elif [ -n "$APP_URL" ]; then
    echo "🔍 Executando axe-core na aplicação ($APP_URL)..."

    if npx @axe-core/cli "$APP_URL" --exit --rules wcag2a,wcag2aa 2>&1; then
      echo -e "${GREEN}✅ axe-core: 0 violações WCAG 2.1 AA${NC}"
    else
      echo -e "${RED}❌ axe-core: violações WCAG encontradas${NC}"
      EXIT_CODE=1
    fi

  else
    echo -e "${YELLOW}⚠️  Nenhum Storybook buildado encontrado${NC}"
    echo "   Build Storybook antes: npx storybook build -o storybook-static"
    echo "   Ou defina STORYBOOK_URL ou APP_URL como variável de ambiente"
    EXIT_CODE=1
  fi

  # ─────────────────────────────────────────────
  # Verificar ESLint a11y plugin
  # ─────────────────────────────────────────────
  echo ""
  echo "📌 Verificando ESLint a11y plugin..."

  if [ -f "package.json" ]; then
    if grep -q "eslint-plugin-jsx-a11y\|@angular-eslint" package.json 2>/dev/null; then
      echo -e "${GREEN}✅ Plugin de a11y ESLint configurado${NC}"
    else
      echo -e "${YELLOW}⚠️  Plugin ESLint a11y não encontrado em package.json${NC}"
      echo "   React: npm install -D eslint-plugin-jsx-a11y"
      echo "   Angular: npm install -D @angular-eslint/eslint-plugin-template"
    fi
  fi
fi

# ─────────────────────────────────────────────
# Flutter — verificação de Semantics
# ─────────────────────────────────────────────
if [ "$STACK" = "flutter" ]; then
  echo ""
  echo "📌 Verificando uso de Semantics em widgets..."

  # Verificar se widgets têm Semantics
  WIDGET_COUNT=$(find lib -name "*.dart" -exec grep -l "StatelessWidget\|StatefulWidget" {} \; 2>/dev/null | wc -l | tr -d ' ')
  SEMANTICS_COUNT=$(find lib -name "*.dart" -exec grep -l "Semantics\|ExcludeSemantics\|MergeSemantics" {} \; 2>/dev/null | wc -l | tr -d ' ')

  echo "   Widgets encontrados: $WIDGET_COUNT"
  echo "   Widgets com Semantics: $SEMANTICS_COUNT"

  if [ "$WIDGET_COUNT" -gt 0 ] && [ "$SEMANTICS_COUNT" -eq 0 ]; then
    echo -e "${YELLOW}⚠️  Nenhum widget usa Semantics — avaliar acessibilidade${NC}"
  else
    echo -e "${GREEN}✅ Widgets com Semantics encontrados${NC}"
  fi

  # Verificar testes de acessibilidade
  echo ""
  echo "📌 Verificando testes de acessibilidade Flutter..."

  A11Y_TESTS=$(grep -rn "meetsGuideline\|androidTapTargetGuideline\|iOSTapTargetGuideline\|textContrastGuideline" test/ 2>/dev/null | wc -l | tr -d ' ')

  if [ "$A11Y_TESTS" -gt 0 ]; then
    echo -e "${GREEN}✅ $A11Y_TESTS testes de acessibilidade encontrados${NC}"
  else
    echo -e "${YELLOW}⚠️  Nenhum teste de acessibilidade Flutter encontrado${NC}"
    echo "   Adicione: expect(tester, meetsGuideline(androidTapTargetGuideline));"
  fi
fi

# ─────────────────────────────────────────────
# Resultado final
# ─────────────────────────────────────────────
echo ""
echo "---"
if [ "$EXIT_CODE" -ne 0 ]; then
  echo -e "${RED}❌ Verificação de acessibilidade falhou${NC}"
  echo ""
  echo "📖 Ref: .github/instructions/accessibility-standards.md"
  echo "📖 Ref: instructions/accessibility.instructions.md"
  exit 1
else
  echo -e "${GREEN}✅ Verificação de acessibilidade passou${NC}"
  exit 0
fi
