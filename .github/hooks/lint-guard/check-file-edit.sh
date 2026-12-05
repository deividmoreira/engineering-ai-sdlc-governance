#!/bin/bash
# Lint Guard — preToolUse hook
# Warns when editing source files to ensure lint compliance (0 violations).
#
# Environment variables:
#   SKIP_LINT_GUARD - "true" to disable entirely (default: unset)

set -euo pipefail

# Biblioteca de portabilidade compartilhada (jq sem CRLF no Windows) — fail-open.
[[ -f "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../lib/platform.sh" ]] && source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../lib/platform.sh" 2>/dev/null || true

if [[ "${SKIP_LINT_GUARD:-}" == "true" ]]; then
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

# Check if the file path matches source code extensions
if ! printf '%s' "$INPUT" | grep -qE '\.(java|ts|tsx|js|jsx|py|dart|scss|css)("|,|[[:space:]])'; then
  exit 0
fi

cat << 'EOF'
⚠️  LINT GUARD: Você está editando código-fonte. Garanta conformidade com lint.

🧹 Quality Gate: 0 violações de lint (bloqueante)

📏 Padrões por stack:
  Java         → Checkstyle / SpotBugs  (.github/instructions/secure-coding.md)
  TypeScript   → ESLint + Prettier      (configurações do projeto)
  Python       → Ruff / Flake8 + Black  (PEP 8 + type hints obrigatórios)
  Dart/Flutter → dart analyze + format  (effective Dart)
  SCSS/CSS     → Stylelint              (design tokens do sistema)

🔍 Antes de finalizar, verifique:
  1. Naming conventions seguidas
  2. Imports organizados (sem imports não utilizados)
  3. Sem lint suppressions sem justificativa
  4. Formatação compatível com config do projeto (Prettier / Black / dart format)

Referência: .github/instructions/quality-gates.md
EOF

exit 0
