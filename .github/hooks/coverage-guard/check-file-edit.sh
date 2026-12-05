#!/bin/bash
# Coverage Guard — preToolUse hook
# Warns when editing source files without considering test coverage >= 90%.
#
# Environment variables:
#   SKIP_COVERAGE_GUARD - "true" to disable entirely (default: unset)

set -euo pipefail

# Biblioteca de portabilidade compartilhada (jq sem CRLF no Windows) — fail-open.
[[ -f "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../lib/platform.sh" ]] && source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../lib/platform.sh" 2>/dev/null || true

if [[ "${SKIP_COVERAGE_GUARD:-}" == "true" ]]; then
  exit 0
fi

INPUT=$(cat)

# Extract tool name (VS Code sends tool_name; Copilot CLI sends toolName — support both)
TOOL_NAME=""
if command -v jq &>/dev/null; then
  TOOL_NAME=$(printf '%s' "$INPUT" | jq -r '.tool_name // .toolName // empty' 2>/dev/null || echo "")
fi
if [[ -z "$TOOL_NAME" ]]; then
  TOOL_NAME=$(printf '%s' "$INPUT" | grep -oE '"(tool_name|toolName)"\s*:\s*"[^"]*"' | head -1 | sed 's/.*"[^"]*"[[:space:]]*:[[:space:]]*"//;s/"//')
fi

# Only act on file-editing tools
if ! echo "$TOOL_NAME" | grep -qE '^(apply_patch|replace_string_in_file|multi_replace_string_in_file|create_file|insert_edit_into_file)$'; then
  exit 0
fi

# Check file extension
if ! printf '%s' "$INPUT" | grep -qE '\.(java|ts|tsx|py|dart)("|,|[[:space:]])'; then
  exit 0
fi

cat << 'EOF'
⚠️  COVERAGE GUARD: Você está editando código-fonte. Verifique os requisitos de cobertura.

📊 Quality Gates (.github/instructions/quality-gates.md):
  Cobertura total       ≥ 90%  (bloqueante)
  Delta coverage        ≥ 90%  para código novo / alterado
  Distribuição mínima:  ≥ 70% unitários  |  ≥ 20% integração  |  ≥ 10% e2e/contrato

🔍 Antes de finalizar, verifique:
  1. Testes correspondentes existem para esta mudança
  2. Testes cobrem: cenário positivo, negativo e edge cases
  3. Sem @Disabled / xit / skip sem issue de rastreamento vinculada
  4. JaCoCo / Istanbul / coverage.py configurados no CI

Guardrail: GR-QUA-01 — Cobertura de testes ≥ 90% (.github/instructions/guardrails.md)
EOF

exit 0
