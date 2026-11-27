#!/bin/bash
# Governance Guard — preToolUse hook
# Warns when editing protected governance assets in .github/ directories.
# Changes require justification, peer review, and CHANGELOG entry.
#
# Environment variables:
#   SKIP_GOVERNANCE_GUARD - "true" to disable entirely (default: unset)

set -euo pipefail

# Biblioteca de portabilidade compartilhada (jq sem CRLF no Windows) — fail-open.
[[ -f "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../lib/platform.sh" ]] && source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../lib/platform.sh" 2>/dev/null || true

if [[ "${SKIP_GOVERNANCE_GUARD:-}" == "true" ]]; then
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

# Check if file is inside a protected .github governance directory
if ! printf '%s' "$INPUT" | grep -qE '\.github/(agents|instructions|skills|hooks)/.*\.(md|json)'; then
  exit 0
fi

cat << 'EOF'
⚠️  GOVERNANCE GUARD: Você está editando um asset de governança protegido.
    (.github/agents/ | .github/instructions/ | .github/skills/ | .github/hooks/)

Alterações em governance assets devem:
  1. Ter justificativa documentada — vincular à issue ou decisão técnica de governança
  2. Passar por peer review ANTES do merge (mínimo 1 aprovação de tech lead / arquiteto)
  3. Ser registradas no CHANGELOG.md com version bump

🚫 Proibido sem aprovação explícita de tech lead:
  - Remover guardrails de cobertura, lint, segurança ou performance
  - Enfraquecer thresholds (reduzir %, subir severidade, limitar escopo do applyTo)
  - Desabilitar pipelines de CI/CD como workaround para falhas de build
  - Expandir permissões de agente (ferramentas permitidas, acesso a recursos)

Se esta alteração é intencional, use o bypass abaixo e documente o motivo no commit:

  export SKIP_GOVERNANCE_GUARD=true

Referência: .github/instructions/guardrails.md, .github/instructions/branching-pr-policy.md
EOF

exit 1
