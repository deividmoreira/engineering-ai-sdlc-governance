#!/bin/bash
# API Docs Guard — preToolUse hook
# Warns when editing API controllers/routes/OpenAPI specs to ensure contract-first compliance.
#
# Environment variables:
#   SKIP_API_DOCS_GUARD - "true" to disable entirely (default: unset)

set -euo pipefail

# Biblioteca de portabilidade compartilhada (jq sem CRLF no Windows) — fail-open.
[[ -f "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../lib/platform.sh" ]] && source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../lib/platform.sh" 2>/dev/null || true

if [[ "${SKIP_API_DOCS_GUARD:-}" == "true" ]]; then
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

# Check if file matches controller / router / OpenAPI spec patterns
if ! printf '%s' "$INPUT" | grep -qE '(Controller|Resource|Router|router|controller|routes|endpoint|handler|openapi|swagger)\w*\.(java|ts|py|yaml|yml|json)'; then
  exit 0
fi

cat << 'EOF'
⚠️  API DOCS GUARD: Você está editando um arquivo de API. Garanta que a spec OpenAPI esteja atualizada.

📄 Quality Gate: Spec OpenAPI 3.0+ obrigatória para toda API REST (bloqueante — GR-QUA-05)

📋 Checklist contract-first:
  [ ] Spec OpenAPI 3.0+ existe e reflete 100% dos endpoints
  [ ] info.title, info.version, info.description preenchidos
  [ ] Endpoints em kebab-case, recursos no plural, versionamento /v1/
  [ ] ErrorResponse schema definido em components e reutilizado em todos os erros
  [ ] Paginação com page/size (máximo 100)
  [ ] Security scheme BearerAuth declarado + aplicado
  [ ] operationId único por endpoint (camelCase)
  [ ] Exemplos de request/response para endpoints críticos
  [ ] Schemas com required explícito

🔍 Se adicionando ou alterando endpoints:
  - Atualizar a spec OpenAPI PRIMEIRO (contract-first)
  - Garantir compatibilidade com consumidores existentes
  - Mudanças breaking: adicionar cabeçalhos Deprecation + Sunset, avisar com 2 sprints de antecedência

Referência: .github/instructions/api-standards.md, .github/instructions/quality-gates.md
EOF

exit 0
