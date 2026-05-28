#!/usr/bin/env bash
set -euo pipefail

# ============================================================================
# lint-check.sh — Executa verificação de lint por stack detectada
# Momento: pre-PR / merge-gate (CI job)
# Referência: .github/instructions/quality-gates.md
# ============================================================================

echo "[hook] Executando verificação de lint"

FAILED=0

# Java — Checkstyle / SpotBugs
if [ -f ./mvnw ]; then
  echo "Stack detectada: Java (Maven)"
  if ./mvnw -q help:evaluate -Dexpression=project.plugins -q 2>/dev/null | grep -q checkstyle; then
    ./mvnw -q checkstyle:check || { echo "FALHA: Checkstyle com violações"; FAILED=1; }
  else
    echo "AVISO: Checkstyle não configurado no pom.xml"
  fi
elif [ -f ./gradlew ]; then
  echo "Stack detectada: Java (Gradle)"
  ./gradlew checkstyleMain 2>/dev/null || echo "AVISO: Checkstyle não configurado"
fi

# Node.js — ESLint
if [ -f package.json ]; then
  echo "Stack detectada: Node.js"
  if [ -f .eslintrc.js ] || [ -f .eslintrc.json ] || [ -f .eslintrc.yml ] || grep -q '"eslintConfig"' package.json 2>/dev/null; then
    npx eslint . --max-warnings 0 || { echo "FALHA: ESLint com violações"; FAILED=1; }
  else
    echo "AVISO: ESLint não configurado"
  fi
fi

# Python — Ruff
if [ -f pyproject.toml ] || [ -f setup.py ]; then
  echo "Stack detectada: Python"
  if command -v ruff &>/dev/null; then
    ruff check . || { echo "FALHA: Ruff com violações"; FAILED=1; }
  elif command -v flake8 &>/dev/null; then
    flake8 . || { echo "FALHA: Flake8 com violações"; FAILED=1; }
  else
    echo "AVISO: Ruff ou Flake8 não disponível"
  fi
fi

if [ $FAILED -ne 0 ]; then
  echo "[hook] Lint check FALHOU"
  exit 1
else
  echo "[hook] Lint check PASSOU"
fi
