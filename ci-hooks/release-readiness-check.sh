#!/usr/bin/env bash
set -euo pipefail

# ============================================================================
# release-readiness-check.sh — Verificação de prontidão para release
# Momento: release-gate (executar antes de deploy para produção)
# Referência: .github/instructions/quality-gates.md, .github/instructions/guardrails.md
# ============================================================================

echo "============================================"
echo "[hook] Verificação de release readiness"
echo "============================================"

FAILED=0
WARNINGS=0

# 1. README obrigatório
echo ""
echo "[1/7] README.md..."
if [ -f README.md ]; then
  echo "OK: README.md encontrado"
else
  echo "FALHA: README.md não encontrado"
  FAILED=1
fi

# 2. Runbooks (recomendado, warning se ausente)
echo ""
echo "[2/7] Runbooks..."
if [ -d docs/runbooks ] && [ "$(ls -A docs/runbooks 2>/dev/null)" ]; then
  echo "OK: docs/runbooks/ encontrado com conteúdo"
else
  echo "AVISO: docs/runbooks/ não encontrado ou vazio — obrigatório para serviços em produção"
  WARNINGS=$((WARNINGS + 1))
fi

# 3. ADRs (recomendado, warning se ausente)
echo ""
echo "[3/7] Architecture Decision Records..."
if [ -d docs/adr ] && [ "$(ls -A docs/adr 2>/dev/null)" ]; then
  echo "OK: docs/adr/ encontrado com conteúdo"
else
  echo "AVISO: docs/adr/ não encontrado ou vazio"
  WARNINGS=$((WARNINGS + 1))
fi

# 4. OpenAPI spec (obrigatório para APIs REST)
echo ""
echo "[4/7] OpenAPI spec..."
OPENAPI_FOUND=0
for pattern in "openapi.yml" "openapi.yaml" "openapi.json" "swagger.yml" "swagger.yaml" "swagger.json"; do
  if find . -name "$pattern" -not -path "*/node_modules/*" -not -path "*/.git/*" 2>/dev/null | grep -q .; then
    OPENAPI_FOUND=1
    break
  fi
done
# Verificar também em src/main/resources
if find . -path "*/resources/openapi*" -o -path "*/resources/swagger*" -o -path "*/api-docs*" 2>/dev/null | grep -q .; then
  OPENAPI_FOUND=1
fi
if [ $OPENAPI_FOUND -eq 1 ]; then
  echo "OK: spec OpenAPI encontrada"
else
  echo "AVISO: spec OpenAPI não encontrada — obrigatório para APIs REST (GR-OPS-01)"
  WARNINGS=$((WARNINGS + 1))
fi

# 5. CHANGELOG atualizado
echo ""
echo "[5/7] Changelog..."
if [ -f CHANGELOG.md ]; then
  echo "OK: CHANGELOG.md encontrado"
else
  echo "AVISO: CHANGELOG.md não encontrado"
  WARNINGS=$((WARNINGS + 1))
fi

# 6. Relatório de cobertura
echo ""
echo "[6/7] Relatório de cobertura..."
COVERAGE_FOUND=0
# Java (JaCoCo)
[ -f target/site/jacoco/jacoco.xml ] && COVERAGE_FOUND=1
[ -f build/reports/jacoco/test/jacocoTestReport.xml ] && COVERAGE_FOUND=1
# Node.js (Istanbul)
[ -d coverage ] && COVERAGE_FOUND=1
# Python (coverage.py)
[ -f coverage.xml ] && COVERAGE_FOUND=1
[ -f htmlcov/index.html ] && COVERAGE_FOUND=1

if [ $COVERAGE_FOUND -eq 1 ]; then
  echo "OK: relatório de cobertura encontrado"
else
  echo "AVISO: relatório de cobertura não encontrado — cobertura ≥ 90% obrigatória"
  WARNINGS=$((WARNINGS + 1))
fi

# 7. Verificação de secrets
echo ""
echo "[7/7] Verificação de secrets..."
if [ -f "$(dirname "$0")/validate-no-secrets.sh" ]; then
  bash "$(dirname "$0")/validate-no-secrets.sh" || { echo "FALHA: secrets detectados"; FAILED=1; }
else
  echo "AVISO: validate-no-secrets.sh não encontrado"
  WARNINGS=$((WARNINGS + 1))
fi

echo ""
echo "============================================"
echo "Resultado: $WARNINGS aviso(s), $FAILED falha(s)"
if [ $FAILED -ne 0 ]; then
  echo "[hook] Release readiness FALHOU — corrija antes de release"
  exit 1
else
  if [ $WARNINGS -gt 0 ]; then
    echo "[hook] Release readiness PASSOU com avisos — revise antes de produção"
  else
    echo "[hook] Release readiness PASSOU"
  fi
fi
