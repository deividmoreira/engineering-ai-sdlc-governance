#!/bin/bash
# Resilience Guard — preToolUse hook
# Warns when editing service integration code to ensure resilience patterns are applied.
#
# Environment variables:
#   SKIP_RESILIENCE_GUARD - "true" to disable entirely (default: unset)

set -euo pipefail

# Biblioteca de portabilidade compartilhada (jq sem CRLF no Windows) — fail-open.
[[ -f "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../lib/platform.sh" ]] && source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../lib/platform.sh" 2>/dev/null || true

if [[ "${SKIP_RESILIENCE_GUARD:-}" == "true" ]]; then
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

# Check if file name matches service integration patterns
if ! printf '%s' "$INPUT" | grep -qE '(Client|Gateway|Adapter|Integration|Feign|RestTemplate|WebClient|HttpClient|fetch|axios|httpx|requests|grpc|producer|consumer|Publisher|Subscriber).*\.(java|ts|py|dart)'; then
  exit 0
fi

cat << 'EOF'
⚠️  RESILIENCE GUARD: Você está editando código de integração com serviços externos.
    Garanta que os padrões de resiliência estejam aplicados.

🛡️ Padrões obrigatórios para dependências externas:
  1. ⏱️  TIMEOUT         — Explícito em toda chamada externa (padrão: 5s, ajustar por SLA)
  2. 🔄  RETRY           — Backoff exponencial + jitter (3 tentativas: 100ms / 200ms / 400ms)
  3. ⚡  CIRCUIT BREAKER — Threshold 50% erros em janela de 10 req (Closed → Open → Half-Open)
  4. 🔀  FALLBACK        — Cache local, valor default ou resposta degradada (dependências críticas)
  5. 🧱  BULKHEAD        — Pools de conexão separados por dependência

🔍 Checklist:
  [ ] Timeout configurado (não usar defaults do framework)
  [ ] Retry apenas para falhas transitórias (nunca para 4xx)
  [ ] Circuit breaker previne cascade failure
  [ ] Fallback definido e coberto por testes
  [ ] Health check diferencia liveness de readiness
  [ ] Métricas de resiliência expostas (circuit open rate, retry count, timeout rate)

📏 Stack:
  Java    → Resilience4j (circuit breaker, retry, timeout, bulkhead)
  Node.js → opossum + axios-retry
  Python  → tenacity + pybreaker

Referência: .github/instructions/observability.md | Skill: .github/skills/resilience-pattern-checker/
EOF

exit 0
