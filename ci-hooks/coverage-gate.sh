#!/usr/bin/env bash
set -euo pipefail

# ============================================================================
# coverage-gate.sh — Verifica se cobertura de testes atinge meta de 90%
# Momento: merge-gate (CI job após testes)
# Referência: .github/instructions/quality-gates.md, .github/instructions/guardrails.md (GR-QUA-01)
# ============================================================================

THRESHOLD=${COVERAGE_THRESHOLD:-90}

echo "[hook] Verificando cobertura de testes (meta: ≥ ${THRESHOLD}%)"

COVERAGE=""

# Java — JaCoCo XML
if [ -f target/site/jacoco/jacoco.xml ]; then
  COVERAGE=$(grep -o 'INSTRUCTION[^/]*' target/site/jacoco/jacoco.xml | tail -1 | grep -oE 'covered="[0-9]+"' | head -1 | grep -oE '[0-9]+')
  MISSED=$(grep -o 'INSTRUCTION[^/]*' target/site/jacoco/jacoco.xml | tail -1 | grep -oE 'missed="[0-9]+"' | head -1 | grep -oE '[0-9]+')
  if [ -n "$COVERAGE" ] && [ -n "$MISSED" ]; then
    TOTAL=$((COVERAGE + MISSED))
    if [ $TOTAL -gt 0 ]; then
      COVERAGE=$((COVERAGE * 100 / TOTAL))
    fi
  fi
fi

# Gradle JaCoCo
if [ -z "$COVERAGE" ] && [ -f build/reports/jacoco/test/jacocoTestReport.xml ]; then
  COVERAGE=$(grep -o 'INSTRUCTION[^/]*' build/reports/jacoco/test/jacocoTestReport.xml | tail -1 | grep -oE 'covered="[0-9]+"' | head -1 | grep -oE '[0-9]+')
  MISSED=$(grep -o 'INSTRUCTION[^/]*' build/reports/jacoco/test/jacocoTestReport.xml | tail -1 | grep -oE 'missed="[0-9]+"' | head -1 | grep -oE '[0-9]+')
  if [ -n "$COVERAGE" ] && [ -n "$MISSED" ]; then
    TOTAL=$((COVERAGE + MISSED))
    if [ $TOTAL -gt 0 ]; then
      COVERAGE=$((COVERAGE * 100 / TOTAL))
    fi
  fi
fi

# Node.js — Istanbul/nyc coverage-summary.json
if [ -z "$COVERAGE" ] && [ -f coverage/coverage-summary.json ]; then
  COVERAGE=$(grep -o '"pct":[0-9.]*' coverage/coverage-summary.json | head -1 | grep -oE '[0-9]+' | head -1)
fi

# Python — coverage.py XML
if [ -z "$COVERAGE" ] && [ -f coverage.xml ]; then
  COVERAGE=$(grep -o 'line-rate="[0-9.]*"' coverage.xml | head -1 | grep -oE '[0-9.]+')
  if [ -n "$COVERAGE" ]; then
    COVERAGE=$(echo "$COVERAGE" | awk '{printf "%d", $1 * 100}')
  fi
fi

if [ -z "$COVERAGE" ]; then
  echo "FALHA: Relatório de cobertura não encontrado"
  echo "Esperado: target/site/jacoco/jacoco.xml (Java), coverage/coverage-summary.json (Node.js), ou coverage.xml (Python)"
  exit 1
fi

echo "Cobertura encontrada: ${COVERAGE}%"

if [ "$COVERAGE" -ge "$THRESHOLD" ]; then
  echo "[hook] Coverage gate PASSOU (${COVERAGE}% ≥ ${THRESHOLD}%)"
else
  echo "[hook] Coverage gate FALHOU (${COVERAGE}% < ${THRESHOLD}%)"
  echo "Ação: adicione testes para atingir a meta de ${THRESHOLD}%"
  exit 1
fi
