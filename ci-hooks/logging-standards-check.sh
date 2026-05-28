#!/usr/bin/env bash
# =============================================================================
# logging-standards-check.sh — Valida padrões de logging Splunk/Dynatrace
#
# Quality Gate: GR-OPS-07 — Logging padronizado Splunk/Dynatrace
# Referência: .github/instructions/observability.md, .github/instructions/guardrails.md
#
# Uso no GitLab CI:
#   script:
#     - chmod +x ci-hooks/logging-standards-check.sh
#     - ci-hooks/logging-standards-check.sh
#
# Uso local (pre-commit):
#   cp ci-hooks/logging-standards-check.sh .git/hooks/pre-commit
# =============================================================================
set -euo pipefail

VIOLATIONS=0
WARNINGS=0

echo "============================================"
echo "🪵 Logging Standards Check — Splunk/Dynatrace"
echo "============================================"
echo ""

# -------------------------------------------------------------------
# 1. Detectar System.out.println em Java
# -------------------------------------------------------------------
echo "🔍 [1/5] Detectando System.out/System.err em arquivos Java..."
JAVA_VIOLATIONS=$(grep -rn --include='*.java' -E 'System\.(out|err)\.(print|println)' src/ 2>/dev/null || true)
if [ -n "$JAVA_VIOLATIONS" ]; then
  echo "❌ BLOCKING — System.out/err encontrado em código Java:"
  echo "$JAVA_VIOLATIONS"
  echo ""
  VIOLATIONS=$((VIOLATIONS + 1))
else
  echo "✅ Nenhum System.out/err em Java"
fi

# -------------------------------------------------------------------
# 2. Detectar console.log em TypeScript/JavaScript
# -------------------------------------------------------------------
echo ""
echo "🔍 [2/5] Detectando console.log/error/warn em TypeScript/JavaScript..."
JS_VIOLATIONS=$(grep -rn --include='*.ts' --include='*.tsx' --include='*.js' --include='*.jsx' \
  -E 'console\.(log|error|warn|info|debug)\(' src/ 2>/dev/null || true)
if [ -n "$JS_VIOLATIONS" ]; then
  echo "❌ BLOCKING — console.log/error/warn encontrado em código TS/JS:"
  echo "$JS_VIOLATIONS"
  echo ""
  VIOLATIONS=$((VIOLATIONS + 1))
else
  echo "✅ Nenhum console.log em TypeScript/JavaScript"
fi

# -------------------------------------------------------------------
# 3. Detectar print() em Python
# -------------------------------------------------------------------
echo ""
echo "🔍 [3/5] Detectando print() em arquivos Python..."
PY_VIOLATIONS=$(grep -rn --include='*.py' -E '^\s*print\(' src/ 2>/dev/null || true)
if [ -n "$PY_VIOLATIONS" ]; then
  echo "❌ BLOCKING — print() encontrado em código Python:"
  echo "$PY_VIOLATIONS"
  echo ""
  VIOLATIONS=$((VIOLATIONS + 1))
else
  echo "✅ Nenhum print() em Python"
fi

# -------------------------------------------------------------------
# 4. Detectar print/debugPrint em Dart/Flutter
# -------------------------------------------------------------------
echo ""
echo "🔍 [4/5] Detectando print()/debugPrint() em arquivos Dart..."
DART_VIOLATIONS=$(grep -rn --include='*.dart' -E '^\s*(print|debugPrint)\(' lib/ 2>/dev/null || true)
if [ -n "$DART_VIOLATIONS" ]; then
  echo "❌ BLOCKING — print()/debugPrint() encontrado em código Dart:"
  echo "$DART_VIOLATIONS"
  echo ""
  VIOLATIONS=$((VIOLATIONS + 1))
else
  echo "✅ Nenhum print()/debugPrint() em Dart"
fi

# -------------------------------------------------------------------
# 5. Verificar configuração de logging JSON (logback, Pino, structlog)
# -------------------------------------------------------------------
echo ""
echo "🔍 [5/5] Verificando configuração de logging JSON..."

# Java: verificar logback com JSON encoder
if find src/ -name 'logback*.xml' -print -quit 2>/dev/null | grep -q .; then
  LOGBACK_JSON=$(grep -l 'JsonEncoder\|CompositeJsonEncoder\|LogstashEncoder\|JsonLayout' src/**/logback*.xml 2>/dev/null || true)
  if [ -z "$LOGBACK_JSON" ]; then
    echo "⚠️  WARNING — logback encontrado mas sem JSON encoder configurado"
    echo "   Esperado: LoggingEventCompositeJsonEncoder ou equivalente"
    WARNINGS=$((WARNINGS + 1))
  else
    echo "✅ Logback com JSON encoder configurado"
  fi
fi

# Node.js: verificar se Pino ou Winston está no package.json
if [ -f "package.json" ]; then
  if grep -qE '"pino"|"winston"' package.json 2>/dev/null; then
    echo "✅ Logger estruturado (Pino/Winston) encontrado no package.json"
  else
    echo "⚠️  WARNING — package.json sem Pino ou Winston — verifique se logger estruturado está configurado"
    WARNINGS=$((WARNINGS + 1))
  fi
fi

# Python: verificar structlog ou json formatter
if [ -f "pyproject.toml" ] || [ -f "requirements.txt" ]; then
  if grep -qE 'structlog|python-json-logger' pyproject.toml requirements.txt 2>/dev/null; then
    echo "✅ Logger estruturado (structlog/python-json-logger) encontrado nas dependências"
  elif [ -f "requirements.txt" ] || [ -f "pyproject.toml" ]; then
    echo "⚠️  WARNING — sem structlog ou python-json-logger nas dependências Python"
    WARNINGS=$((WARNINGS + 1))
  fi
fi

# -------------------------------------------------------------------
# Resultado
# -------------------------------------------------------------------
echo ""
echo "============================================"
echo "📊 Resultado"
echo "============================================"
echo "  Violações (BLOCKING): $VIOLATIONS"
echo "  Alertas (WARNING):    $WARNINGS"
echo ""

if [ "$VIOLATIONS" -gt 0 ]; then
  echo "❌ FALHOU — $VIOLATIONS violação(ões) de logging encontrada(s)"
  echo ""
  echo "📖 Referência: .github/instructions/observability.md"
  echo "📖 Guardrail: GR-OPS-07 — Logging padronizado Splunk/Dynatrace"
  echo "📖 Skill: .github/skills/structured-logging-.github/instructions/"
  exit 1
fi

if [ "$WARNINGS" -gt 0 ]; then
  echo "⚠️  PASSOU COM ALERTAS — $WARNINGS alerta(s) de configuração"
  echo "   Revise as configurações de logging para garantir compatibilidade Splunk/Dynatrace"
fi

echo "✅ PASSOU — Logging standards check completo"
exit 0
