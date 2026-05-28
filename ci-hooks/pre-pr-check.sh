#!/usr/bin/env bash
set -euo pipefail

# ============================================================================
# pre-pr-check.sh — Validações obrigatórias antes de abrir PR
# Momento: pre-PR (executar manualmente ou via CI no evento merge_request)
# Referência: .github/instructions/quality-gates.md
# ============================================================================

echo "============================================"
echo "[hook] Executando verificações pre-PR"
echo "============================================"

FAILED=0

# 1. Compilação
echo ""
echo "[1/5] Compilação..."
if [ -f ./mvnw ]; then
  ./mvnw -q -DskipTests compile || { echo "FALHA: compilação Maven"; FAILED=1; }
elif [ -f ./gradlew ]; then
  ./gradlew -q classes || { echo "FALHA: compilação Gradle"; FAILED=1; }
elif [ -f package.json ]; then
  npm run build --if-present || { echo "FALHA: build Node.js"; FAILED=1; }
elif [ -f pyproject.toml ] || [ -f setup.py ]; then
  python -m py_compile "$(find src -name '*.py' -type f | head -5)" 2>/dev/null || echo "AVISO: verificação Python parcial"
else
  echo "AVISO: build tool não detectado"
fi

# 2. Lint check
echo ""
echo "[2/5] Lint..."
if [ -f ./mvnw ]; then
  ./mvnw -q checkstyle:check 2>/dev/null || echo "AVISO: Checkstyle não configurado ou com violações"
elif [ -f package.json ]; then
  npx eslint . --max-warnings 0 2>/dev/null || echo "AVISO: ESLint não configurado ou com violações"
elif [ -f pyproject.toml ]; then
  ruff check . 2>/dev/null || echo "AVISO: Ruff não configurado ou com violações"
fi

# 3. Testes
echo ""
echo "[3/5] Testes..."
if [ -f ./mvnw ]; then
  ./mvnw -q test || { echo "FALHA: testes Maven"; FAILED=1; }
elif [ -f ./gradlew ]; then
  ./gradlew -q test || { echo "FALHA: testes Gradle"; FAILED=1; }
elif [ -f package.json ]; then
  npm test 2>/dev/null || { echo "FALHA: testes Node.js"; FAILED=1; }
elif [ -f pyproject.toml ] || [ -f setup.py ]; then
  pytest 2>/dev/null || { echo "FALHA: testes Python"; FAILED=1; }
fi

# 4. Verificação de secrets (delega para validate-no-secrets.sh)
echo ""
echo "[4/5] Verificação de secrets..."
if [ -f "$(dirname "$0")/validate-no-secrets.sh" ]; then
  bash "$(dirname "$0")/validate-no-secrets.sh" || { echo "FALHA: secrets detectados"; FAILED=1; }
else
  echo "AVISO: validate-no-secrets.sh não encontrado"
fi

# 5. Verificação de README
echo ""
echo "[5/9] Documentação básica..."
[ -f README.md ] || { echo "FALHA: README.md não encontrado"; FAILED=1; }

# 6. Coverage gate
echo ""
echo "[6/9] Coverage gate (cobertura ≥ 90%)..."
if [ -f "$(dirname "$0")/coverage-gate.sh" ]; then
  bash "$(dirname "$0")/coverage-gate.sh" || { echo "FALHA: cobertura abaixo do mínimo (90%)"; FAILED=1; }
else
  echo "AVISO: coverage-gate.sh não encontrado — verifique manualmente"
fi

# 7. Logging standards check
echo ""
echo "[7/9] Logging standards (Splunk/Dynatrace)..."
if [ -f "$(dirname "$0")/logging-standards-check.sh" ]; then
  bash "$(dirname "$0")/logging-standards-check.sh" || { echo "FALHA: logging fora do padrão Splunk/Dynatrace"; FAILED=1; }
else
  echo "AVISO: logging-standards-check.sh não encontrado — verifique manualmente"
fi

# 8. OpenAPI validate (condicional — apenas se spec existir)
echo ""
echo "[8/9] Validação OpenAPI..."
OPENAPI_SPEC=""
for candidate in openapi.yaml openapi.yml src/main/resources/openapi.yaml docs/openapi.yaml; do
  if [ -f "$candidate" ]; then
    OPENAPI_SPEC="$candidate"
    break
  fi
done

if [ -n "$OPENAPI_SPEC" ]; then
  if [ -f "$(dirname "$0")/openapi-validate.sh" ]; then
    bash "$(dirname "$0")/openapi-validate.sh" "$OPENAPI_SPEC" || { echo "FALHA: OpenAPI spec inválida em $OPENAPI_SPEC"; FAILED=1; }
  else
    echo "AVISO: openapi-validate.sh não encontrado — verifique manualmente"
  fi
else
  echo "SKIP: nenhum arquivo openapi.yaml encontrado (N/A)"
fi

# 9. AI tool check
echo ""
echo "[9/9] Verificação de ferramentas AI aprovadas..."
if [ -f "$(dirname "$0")/ai-tool-check.sh" ]; then
  bash "$(dirname "$0")/ai-tool-check.sh" || { echo "AVISO: ai-tool-check reportou não conformidades"; }
else
  echo "AVISO: ai-tool-check.sh não encontrado — skip"
fi

echo ""
echo "============================================"
if [ $FAILED -ne 0 ]; then
  echo "[hook] Pre-PR checks FALHARAM — corrija antes de abrir PR"
  exit 1
else
  echo "[hook] Pre-PR checks PASSOU"
fi
