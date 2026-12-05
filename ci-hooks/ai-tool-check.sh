#!/usr/bin/env bash
# ai-tool-check.sh — Verifica que ferramentas de AI em uso são do catálogo corporativo aprovado
# Enforcement: Pre-PR / CI pipeline (alerta bloqueante para ferramentas proibidas)
# Referência: governance/ai-governance.md, .github/instructions/guardrails.md GR-AI-03

set -euo pipefail

EXIT_CODE=0
VIOLATIONS=0
WARNINGS=0

RED='\033[0;31m'
YELLOW='\033[1;33m'
GREEN='\033[0;32m'
NC='\033[0m'

echo "🤖 AI Tool Check — verificando ferramentas de IA aprovadas..."
echo "---"

# ─────────────────────────────────────────────────────────────
# Catálogo de ferramentas APROVADAS
# ─────────────────────────────────────────────────────────────
APPROVED_EXTENSIONS=(
  "github.copilot"
  "github.copilot-chat"
  "github.copilot-labs"
)

APPROVED_NPM_PACKAGES=(
  "@github-copilot"
)

# ─────────────────────────────────────────────────────────────
# Ferramentas NÃO aprovadas (lista explícita de proibidos conhecidos)
# Qualquer ferramenta fora do catálogo aprovado também é bloqueada
# ─────────────────────────────────────────────────────────────
BLOCKED_EXTENSIONS=(
  "continue.continue"
  "codeium.codeium"
  "tabnine.tabnine-vscode"
  "amazonwebservices.codewhisperer-for-command-line-companion"
  "anysphere.cursor-vscode"
  "sourcegraph.cody-ai"
  "bito.bito"
  "aixi.aicursor"
)

BLOCKED_NPM_PACKAGES=(
  "codeium"
  "tabnine"
  "@aws/codewhisperer"
)

BLOCKED_CONFIG_DIRS=(
  ".cursor"
  ".aider"
  ".codeium"
  ".tabnine"
  ".continue"
  ".sourcegraph"
)

# ─────────────────────────────────────────────────────────────
# 1. Verificar extensões VS Code bloqueadas no workspace
# ─────────────────────────────────────────────────────────────
echo ""
echo "📌 Verificando extensões VS Code no workspace..."

EXTENSIONS_FILE=".vscode/extensions.json"
if [ -f "$EXTENSIONS_FILE" ]; then
  for ext in "${BLOCKED_EXTENSIONS[@]}"; do
    if grep -qi "$ext" "$EXTENSIONS_FILE" 2>/dev/null; then
      echo -e "${RED}❌ Extensão de AI não aprovada em $EXTENSIONS_FILE: $ext${NC}"
      VIOLATIONS=$((VIOLATIONS + 1))
    fi
  done
  if [ "$VIOLATIONS" -eq 0 ]; then
    echo -e "${GREEN}✅ Nenhuma extensão AI não aprovada no workspace${NC}"
  fi
else
  echo -e "${YELLOW}⚠️  .vscode/extensions.json não encontrado — recomendado para configuração de workspace${NC}"
  WARNINGS=$((WARNINGS + 1))
fi

# ─────────────────────────────────────────────────────────────
# 2. Verificar dependências npm bloqueadas
# ─────────────────────────────────────────────────────────────
echo ""
echo "📌 Verificando dependências npm com AI tools não aprovadas..."

PKG_FILES=()
while IFS= read -r -d '' f; do
  PKG_FILES+=("$f")
done < <(find . -name "package.json" -not -path "*/node_modules/*" -not -path "*/.git/*" -print0 2>/dev/null)

PKG_VIOLATIONS=0
for pkg_file in "${PKG_FILES[@]}"; do
  for blocked in "${BLOCKED_NPM_PACKAGES[@]}"; do
    if grep -qi "\"$blocked\"" "$pkg_file" 2>/dev/null; then
      echo -e "${RED}❌ Pacote de AI não aprovado em $pkg_file: $blocked${NC}"
      VIOLATIONS=$((VIOLATIONS + 1))
      PKG_VIOLATIONS=$((PKG_VIOLATIONS + 1))
    fi
  done
done

if [ "$PKG_VIOLATIONS" -eq 0 ]; then
  echo -e "${GREEN}✅ Nenhuma dependência npm de AI não aprovada encontrada${NC}"
fi

# ─────────────────────────────────────────────────────────────
# 3. Verificar diretórios de configuração de AI tools não aprovadas
# ─────────────────────────────────────────────────────────────
echo ""
echo "📌 Verificando diretórios de configuração de AI tools não aprovadas..."

DIR_VIOLATIONS=0
for dir in "${BLOCKED_CONFIG_DIRS[@]}"; do
  if [ -d "$dir" ]; then
    echo -e "${YELLOW}⚠️  Diretório de AI tool não aprovada encontrado: $dir/${NC}"
    echo "   Remova ou adicione ao .gitignore se for uso pessoal local"
    WARNINGS=$((WARNINGS + 1))
    DIR_VIOLATIONS=$((DIR_VIOLATIONS + 1))
  fi
done

# Checar se algum config dir bloqueado está sendo trackeado pelo git
for dir in "${BLOCKED_CONFIG_DIRS[@]}"; do
  if git ls-files --error-unmatch "$dir/" > /dev/null 2>&1; then
    echo -e "${RED}❌ Diretório de AI tool não aprovada trackeado no git: $dir/${NC}"
    echo "   Execute: git rm -r --cached $dir/"
    VIOLATIONS=$((VIOLATIONS + 1))
  fi
done

if [ "$DIR_VIOLATIONS" -eq 0 ]; then
  echo -e "${GREEN}✅ Nenhum diretório de AI tool não aprovada encontrado${NC}"
fi

# ─────────────────────────────────────────────────────────────
# 4. Verificar .gitignore para diretórios de AI tools
# ─────────────────────────────────────────────────────────────
echo ""
echo "📌 Verificando .gitignore para exclusão de configs de AI tools locais..."

GITIGNORE_MISSING=()
if [ -f ".gitignore" ]; then
  for dir in "${BLOCKED_CONFIG_DIRS[@]}"; do
    if ! grep -q "$dir" ".gitignore" 2>/dev/null; then
      GITIGNORE_MISSING+=("$dir")
    fi
  done
  if [ ${#GITIGNORE_MISSING[@]} -gt 0 ]; then
    echo -e "${YELLOW}⚠️  Recomendado adicionar ao .gitignore (configs de AI tools locais):${NC}"
    for dir in "${GITIGNORE_MISSING[@]}"; do
      echo "     $dir/"
    done
    WARNINGS=$((WARNINGS + 1))
  else
    echo -e "${GREEN}✅ .gitignore cobre diretórios de AI tools locais${NC}"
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
  echo -e "${RED}❌ $VIOLATIONS ferramenta(s) de AI não aprovada(s) detectada(s)${NC}"
  echo ""
  echo "🛠️  Ações necessárias:"
  echo "   1. Remover ferramentas não aprovadas do workspace"
  echo "   2. Para aprovação de nova ferramenta: abrir issue de governança"
  echo "   3. Consultar catálogo aprovado: governance/ai-governance.md"
  echo ""
  echo "📖 Ref: .github/instructions/guardrails.md GR-AI-03"
  exit 1
elif [ "$WARNINGS" -gt 0 ]; then
  echo -e "${YELLOW}⚠️  $WARNINGS aviso(s) — revisar mas não bloqueante${NC}"
  echo ""
  echo "📖 Ref: governance/ai-governance.md"
  exit 0
else
  echo -e "${GREEN}✅ Todas as ferramentas de AI são do catálogo aprovado${NC}"
  exit 0
fi
