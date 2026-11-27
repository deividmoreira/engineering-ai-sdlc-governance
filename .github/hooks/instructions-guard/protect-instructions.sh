#!/bin/bash
# Instructions Guard — preToolUse hook
#
# POLÍTICA: Arquivos existentes em .github/instructions/ são IMUTÁVEIS pelo agente.
#   ✅ Permitido: criar novos arquivos (create_file) em .github/instructions/
#   🚫 Bloqueado: editar, substituir ou modificar arquivos já existentes
#
# Isso garante que instruction files sejam alterados apenas por humanos via PR,
# preservando controle de qualidade e histórico de governança.
#
# Environment variables:
#   SKIP_INSTRUCTIONS_GUARD - "true" para desabilitar (default: unset)

set -euo pipefail

# Biblioteca de portabilidade compartilhada (jq sem CRLF no Windows) — fail-open.
[[ -f "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../lib/platform.sh" ]] && source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../lib/platform.sh" 2>/dev/null || true

if [[ "${SKIP_INSTRUCTIONS_GUARD:-}" == "true" ]]; then
  exit 0
fi

INPUT=$(cat)

# ─────────────────────────────────────────────────────────────
# 1. Extrair nome da ferramenta
# (VS Code envia tool_name; Copilot CLI envia toolName — suporta ambos)
# ─────────────────────────────────────────────────────────────
TOOL_NAME=""
if command -v jq &>/dev/null; then
  TOOL_NAME=$(printf '%s' "$INPUT" | jq -r '.tool_name // .toolName // empty' 2>/dev/null || true)
fi
if [[ -z "$TOOL_NAME" ]]; then
  TOOL_NAME=$(printf '%s' "$INPUT" \
    | grep -oE '"(tool_name|toolName)"\s*:\s*"[^"]*"' | head -1 \
    | sed 's/.*"[^"]*"[[:space:]]*:[[:space:]]*"//;s/"//')
fi

# ─────────────────────────────────────────────────────────────
# 2. create_file em .github/instructions/ → PERMITIDO (sai silenciosamente)
# ─────────────────────────────────────────────────────────────
if [[ "$TOOL_NAME" == "create_file" ]]; then
  exit 0
fi

# ─────────────────────────────────────────────────────────────
# 3. Ferramentas de edição — verificar se o alvo é .github/instructions/
# ─────────────────────────────────────────────────────────────
if ! echo "$TOOL_NAME" | grep -qE '^(apply_patch|replace_string_in_file|multi_replace_string_in_file|insert_edit_into_file)$'; then
  exit 0
fi

if ! printf '%s' "$INPUT" | grep -qE '\.github/instructions/[^"]*\.instructions\.md'; then
  exit 0
fi

# ─────────────────────────────────────────────────────────────
# 4. BLOQUEIO — emite decisão de deny + mensagem e sai com código 2
# ─────────────────────────────────────────────────────────────

# Extrair o caminho do arquivo para a mensagem
FILE_PATH=""
if command -v jq &>/dev/null; then
  FILE_PATH=$(printf '%s' "$INPUT" | jq -r '.filePath // .path // empty' 2>/dev/null || true)
fi
if [[ -z "$FILE_PATH" ]]; then
  FILE_PATH=$(printf '%s' "$INPUT" \
    | grep -oE '"(filePath|path)"\s*:\s*"[^"]*"' | head -1 \
    | sed 's/.*"[^"]*"[[:space:]]*:[[:space:]]*"//;s/"//')
fi

# Saída JSON com permissionDecision: deny (lida pelo Copilot para bloquear a tool)
printf '{"hookSpecificOutput":{"hookEventName":"PreToolUse","permissionDecision":"deny","permissionDecisionReason":"Instructions Guard: arquivos em .github/instructions/ são protegidos contra edição pelo agente. Faça a alteração manualmente via PR com aprovação de tech lead."}}\n'

cat >&2 << EOF
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
🚫 INSTRUCTIONS GUARD — Operação Bloqueada
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

Arquivo protegido: ${FILE_PATH:-".github/instructions/*.instructions.md"}

Arquivos em .github/instructions/ são IMUTÁVEIS pelo agente.
Toda alteração exige revisão humana via Pull Request.

✅ O que é permitido pelo agente:
   - Criar NOVOS arquivos .instructions.md em .github/instructions/

🚫 O que é bloqueado:
   - Editar, substituir ou inserir conteúdo em arquivos existentes

📋 Para alterar um instruction file existente:
   1. Edite o arquivo manualmente no editor
   2. Abra um PR com justificativa da mudança
   3. Obtenha aprovação de tech lead / arquiteto
   4. Registre no CHANGELOG se for alteração de guardrail

Para contornar pontualmente (use com responsabilidade):
   SKIP_INSTRUCTIONS_GUARD=true <seu comando>

Referência: .github/instructions/guardrails.md
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
EOF

exit 2
