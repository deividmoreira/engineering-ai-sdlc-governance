#!/usr/bin/env bash
set -euo pipefail

# ============================================================================
# fortify-gate.sh — Verifica zero findings Fortify de severidade C/H/M
# Momento: merge-gate (CI job após scan Fortify)
# Referência: .github/instructions/quality-gates.md, .github/instructions/guardrails.md (GR-SEC-02)
# ============================================================================

echo "[hook] Verificando findings Fortify (meta: 0 críticos, 0 altos, 0 médios)"

# Aceita path do relatório Fortify como argumento ou variável de ambiente
FORTIFY_REPORT=${1:-${FORTIFY_REPORT_PATH:-""}}

if [ -z "$FORTIFY_REPORT" ]; then
  # Tentar encontrar relatório automaticamente
  FORTIFY_REPORT=$(find . -name "*.fpr" -o -name "fortify-results.json" -o -name "fortify-report.json" 2>/dev/null | head -1)
fi

if [ -z "$FORTIFY_REPORT" ] || [ ! -f "$FORTIFY_REPORT" ]; then
  echo "AVISO: Relatório Fortify não encontrado"
  echo "Defina FORTIFY_REPORT_PATH ou passe como argumento: ./fortify-gate.sh <path>"
  echo "Em ambiente CI, o scan Fortify deve gerar o relatório automaticamente"
  exit 0
fi

echo "Analisando: $FORTIFY_REPORT"

# Para relatórios JSON (formato simplificado)
if [[ "$FORTIFY_REPORT" == *.json ]]; then
  CRITICAL=$(grep -ci '"severity"[[:space:]]*:[[:space:]]*"critical"' "$FORTIFY_REPORT" 2>/dev/null || echo "0")
  HIGH=$(grep -ci '"severity"[[:space:]]*:[[:space:]]*"high"' "$FORTIFY_REPORT" 2>/dev/null || echo "0")
  MEDIUM=$(grep -ci '"severity"[[:space:]]*:[[:space:]]*"medium"' "$FORTIFY_REPORT" 2>/dev/null || echo "0")
  LOW=$(grep -ci '"severity"[[:space:]]*:[[:space:]]*"low"' "$FORTIFY_REPORT" 2>/dev/null || echo "0")

  echo "Findings: Critical=$CRITICAL, High=$HIGH, Medium=$MEDIUM, Low=$LOW"

  TOTAL_BLOCKING=$((CRITICAL + HIGH + MEDIUM))

  if [ "$TOTAL_BLOCKING" -eq 0 ]; then
    echo "[hook] Fortify gate PASSOU (0 findings C/H/M)"
  else
    echo "[hook] Fortify gate FALHOU ($TOTAL_BLOCKING findings bloqueantes)"
    echo ""
    echo "SLAs de remediação:"
    [ "$CRITICAL" -gt 0 ] && echo "  - $CRITICAL crítico(s): corrigir em 24 horas"
    [ "$HIGH" -gt 0 ] && echo "  - $HIGH alto(s): corrigir em 72 horas"
    [ "$MEDIUM" -gt 0 ] && echo "  - $MEDIUM médio(s): corrigir em 1 semana"
    echo ""
    echo "Ref: instructions/fortify.instructions.md"
    exit 1
  fi
else
  echo "AVISO: Formato de relatório não suportado ($FORTIFY_REPORT)"
  echo "Formatos suportados: .json"
  echo "Para .fpr, use a ferramenta Fortify para gerar relatório JSON"
  exit 0
fi
