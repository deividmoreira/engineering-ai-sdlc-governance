#!/bin/bash
# Code Review Guard — preToolUse hook
# Enforces self-review across 6 quality dimensions before finalizing any file change.
#
# Environment variables:
#   SKIP_CODE_REVIEW_GUARD - "true" to disable entirely (default: unset)

set -euo pipefail

# Biblioteca de portabilidade compartilhada (jq sem CRLF no Windows) — fail-open.
[[ -f "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../lib/platform.sh" ]] && source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../lib/platform.sh" 2>/dev/null || true

if [[ "${SKIP_CODE_REVIEW_GUARD:-}" == "true" ]]; then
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

# Match broad set of source and config files
if ! printf '%s' "$INPUT" | grep -qE '\.(java|ts|tsx|js|jsx|py|dart|yml|yaml|json|xml|gradle|properties|toml|cfg)("|,|[[:space:]])'; then
  exit 0
fi

cat << 'EOF'
⚠️  CODE REVIEW GUARD: Antes de finalizar esta mudança, faça o auto-review nas 6 dimensões.

🔎 Dimensões de Review (.github/instructions/code-review-standards.md):
  1. 🏗️  DESIGN       — Solução simples? Segue padrões de arquitetura? Sem acoplamento desnecessário?
  2. 🔒  SEGURANÇA    — Sem secrets hardcoded? Validação de input? Auth explícita? PII sem logs?
  3. 🧪  TESTES       — Testes correspondentes? Positivos + negativos + edge cases? Delta ≥ 90%?
  4. ⚡  PERFORMANCE  — Sem N+1? Sem I/O em loop? Paginação presente? Cache aplicado onde relevante?
  5. 📖  LEGIBILIDADE — Naming claro? Complexidade ≤ 10? Sem duplicação? Comentários explicam "por quê"?
  6. ⚙️  OPERABILIDADE — Logs nos pontos críticos? Health checks? Config externalizada? Feature flag?

🚨 Critérios bloqueantes (impedem merge):
  - Vulnerabilidade de segurança (injection, auth bypass, data exposure)
  - Violação de guardrail documentado (.github/instructions/guardrails.md)
  - Bug evidente (null pointer, race condition, resource leak)
  - Ausência de testes para lógica de negócio crítica
  - Breaking change não documentada

Referência: .github/instructions/code-review-standards.md | Skill: .github/skills/pr-review-corporate/
EOF

exit 0
