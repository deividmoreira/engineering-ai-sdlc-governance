#!/usr/bin/env bash
set -euo pipefail

# ============================================================================
# pr-description-check.sh — Valida que PR description segue template mínimo
# Momento: pre-PR / merge-gate (CI job no evento merge_request)
# Referência: .github/instructions/branching-pr-policy.md
# ============================================================================

echo "[hook] Verificando PR description"

# O conteúdo da PR description deve ser passado via variável de ambiente
# No GitLab CI: CI_MERGE_REQUEST_DESCRIPTION
# Ou via argumento: ./pr-description-check.sh "conteúdo da description"
PR_DESCRIPTION=${1:-${CI_MERGE_REQUEST_DESCRIPTION:-""}}

if [ -z "$PR_DESCRIPTION" ]; then
  echo "AVISO: PR description não disponível para validação"
  echo "Defina CI_MERGE_REQUEST_DESCRIPTION ou passe como argumento"
  exit 0
fi

FAILED=0

# Verificar seções obrigatórias
check_section() {
  local section="$1"
  if echo "$PR_DESCRIPTION" | grep -qi "$section"; then
    echo "OK: Seção '$section' encontrada"
  else
    echo "FALHA: Seção '$section' não encontrada na PR description"
    FAILED=1
  fi
}

echo ""
echo "Verificando seções obrigatórias..."
check_section "O que mudou"
check_section "Tipo de mudança"
check_section "Risco"
check_section "Evidência de testes"

# Verificar tamanho mínimo
CHAR_COUNT=${#PR_DESCRIPTION}
MIN_CHARS=100
if [ "$CHAR_COUNT" -lt "$MIN_CHARS" ]; then
  echo "FALHA: PR description muito curta ($CHAR_COUNT caracteres, mínimo $MIN_CHARS)"
  FAILED=1
else
  echo "OK: PR description com $CHAR_COUNT caracteres"
fi

echo ""
if [ $FAILED -ne 0 ]; then
  echo "[hook] PR description check FALHOU"
  echo ""
  echo "Template esperado (ref: .github/instructions/branching-pr-policy.md):"
  echo "  ## O que mudou"
  echo "  ## Tipo de mudança"
  echo "  ## Risco"
  echo "  ## Evidência de testes"
  exit 1
else
  echo "[hook] PR description check PASSOU"
fi
