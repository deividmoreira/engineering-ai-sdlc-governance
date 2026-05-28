#!/usr/bin/env bash
# storybook-check.sh — Verifica que componentes compartilhados têm Storybook stories
# Enforcement: Pre-PR / CI pipeline (bloqueante)
# Referência: .github/instructions/design-system-standards.md, guardrails GR-FDS-03

set -euo pipefail

EXIT_CODE=0
VIOLATIONS=0

# Cores para output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

echo "📖 Storybook Check — verificando cobertura de stories..."
echo "---"

# ─────────────────────────────────────────────
# Detectar stack e diretório de componentes
# ─────────────────────────────────────────────
COMPONENTS_DIR=""
STORY_EXT=""

if [ -f "angular.json" ]; then
  COMPONENTS_DIR="${COMPONENTS_DIR:-src/app/components}"
  STORY_EXT="stories.ts"
  echo "📦 Stack: Angular"
elif [ -f "package.json" ] && grep -q "react" package.json 2>/dev/null; then
  COMPONENTS_DIR="${COMPONENTS_DIR:-src/components}"
  STORY_EXT="stories.tsx"
  echo "📦 Stack: React"
else
  echo -e "${YELLOW}⚠️  Stack não detectada (React/Angular). Pulando verificação.${NC}"
  exit 0
fi

# Permitir override via variável de ambiente
COMPONENTS_DIR="${STORYBOOK_COMPONENTS_DIR:-$COMPONENTS_DIR}"

if [ ! -d "$COMPONENTS_DIR" ]; then
  echo -e "${YELLOW}⚠️  Diretório de componentes não encontrado: $COMPONENTS_DIR${NC}"
  echo "   Defina STORYBOOK_COMPONENTS_DIR se o caminho for diferente"
  exit 0
fi

echo "📁 Diretório de componentes: $COMPONENTS_DIR"
echo ""

# ─────────────────────────────────────────────
# 1. Verificar componentes sem stories
# ─────────────────────────────────────────────
echo "📌 Verificando componentes sem stories..."

TOTAL_COMPONENTS=0
MISSING_STORIES=0

# Buscar arquivos de componente
if [ "$STORY_EXT" = "stories.tsx" ]; then
  COMPONENT_FILES=$(find "$COMPONENTS_DIR" -name "*.tsx" \
    ! -name "*.stories.tsx" \
    ! -name "*.test.tsx" \
    ! -name "*.spec.tsx" \
    ! -name "index.tsx" \
    ! -path "*/node_modules/*" \
    2>/dev/null || true)
elif [ "$STORY_EXT" = "stories.ts" ]; then
  COMPONENT_FILES=$(find "$COMPONENTS_DIR" -name "*.component.ts" \
    ! -path "*/node_modules/*" \
    2>/dev/null || true)
fi

while IFS= read -r component; do
  [ -z "$component" ] && continue
  TOTAL_COMPONENTS=$((TOTAL_COMPONENTS + 1))

  # Determinar caminho esperado da story
  COMPONENT_DIR=$(dirname "$component")
  COMPONENT_NAME=$(basename "$component" .tsx)
  COMPONENT_NAME=$(basename "$COMPONENT_NAME" .component.ts)

  # Buscar story no mesmo diretório ou em stories/
  STORY_FOUND=false

  # Verificar stories co-locadas
  if ls "$COMPONENT_DIR"/*."$STORY_EXT" 2>/dev/null | grep -q "$COMPONENT_NAME"; then
    STORY_FOUND=true
  fi

  # Verificar stories em diretório separado
  if [ "$STORY_FOUND" = false ]; then
    if find . -name "${COMPONENT_NAME}.${STORY_EXT}" -not -path "*/node_modules/*" 2>/dev/null | grep -q .; then
      STORY_FOUND=true
    fi
  fi

  if [ "$STORY_FOUND" = false ]; then
    echo -e "  ${RED}❌ Sem story: $component${NC}"
    MISSING_STORIES=$((MISSING_STORIES + 1))
    VIOLATIONS=$((VIOLATIONS + 1))
  fi
done <<< "$COMPONENT_FILES"

if [ "$MISSING_STORIES" -eq 0 ] && [ "$TOTAL_COMPONENTS" -gt 0 ]; then
  echo -e "  ${GREEN}✅ Todos os $TOTAL_COMPONENTS componentes têm stories${NC}"
fi

# ─────────────────────────────────────────────
# 2. Verificar tag autodocs nos stories
# ─────────────────────────────────────────────
echo ""
echo "📌 Verificando tag 'autodocs' nos stories..."

STORIES_WITHOUT_AUTODOCS=0
STORY_FILES=$(find . -name "*.${STORY_EXT}" -not -path "*/node_modules/*" -not -path "*/.storybook/*" 2>/dev/null || true)

while IFS= read -r story; do
  [ -z "$story" ] && continue

  if ! grep -q "autodocs" "$story" 2>/dev/null; then
    echo -e "  ${YELLOW}⚠️  Sem autodocs: $story${NC}"
    STORIES_WITHOUT_AUTODOCS=$((STORIES_WITHOUT_AUTODOCS + 1))
    VIOLATIONS=$((VIOLATIONS + 1))
  fi
done <<< "$STORY_FILES"

TOTAL_STORIES=$(echo "$STORY_FILES" | grep -c '.' 2>/dev/null || echo 0)

if [ "$STORIES_WITHOUT_AUTODOCS" -eq 0 ] && [ "$TOTAL_STORIES" -gt 0 ]; then
  echo -e "  ${GREEN}✅ Todos os $TOTAL_STORIES stories têm autodocs${NC}"
fi

# ─────────────────────────────────────────────
# 3. Verificar mínimo de stories por componente
# ─────────────────────────────────────────────
echo ""
echo "📌 Verificando mínimo de stories por arquivo (≥ 3)..."

STORIES_LOW_COUNT=0

while IFS= read -r story; do
  [ -z "$story" ] && continue

  # Contar exports de story (padrão CSF3: export const XxxStory)
  EXPORT_COUNT=$(grep -c "^export const" "$story" 2>/dev/null || echo 0)

  if [ "$EXPORT_COUNT" -lt 3 ]; then
    echo -e "  ${YELLOW}⚠️  $story tem apenas $EXPORT_COUNT stories (mínimo: 3)${NC}"
    STORIES_LOW_COUNT=$((STORIES_LOW_COUNT + 1))
  fi
done <<< "$STORY_FILES"

if [ "$STORIES_LOW_COUNT" -eq 0 ] && [ "$TOTAL_STORIES" -gt 0 ]; then
  echo -e "  ${GREEN}✅ Todos os stories têm ≥ 3 variantes${NC}"
fi

# ─────────────────────────────────────────────
# Resultado final
# ─────────────────────────────────────────────
echo ""
echo "---"
echo "📊 Resumo: $TOTAL_COMPONENTS componentes, $TOTAL_STORIES stories"
echo "   Sem stories: $MISSING_STORIES"
echo "   Sem autodocs: $STORIES_WITHOUT_AUTODOCS"
echo "   Com < 3 variantes: $STORIES_LOW_COUNT"

if [ "$VIOLATIONS" -gt 0 ]; then
  echo ""
  echo -e "${RED}❌ $VIOLATIONS violações de Storybook encontradas${NC}"
  echo ""
  echo "📖 Ref: instructions/storybook.instructions.md"
  echo "📖 Ref: .github/instructions/design-system-standards.md"
  exit 1
else
  echo ""
  echo -e "${GREEN}✅ Verificação de Storybook passou${NC}"
  exit 0
fi
