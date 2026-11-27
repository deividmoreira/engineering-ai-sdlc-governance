#!/bin/bash
# Logging Guard — preToolUse hook
# Two checks:
#   A) Logging config files -> warn about Splunk CIM fields + Dynatrace context propagation
#   B) General source files -> warn about System.out / console.log prohibition
#
# Environment variables:
#   SKIP_LOGGING_GUARD - "true" to disable entirely (default: unset)

set -euo pipefail

# Biblioteca de portabilidade compartilhada (jq sem CRLF no Windows) — fail-open.
[[ -f "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../lib/platform.sh" ]] && source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../lib/platform.sh" 2>/dev/null || true

if [[ "${SKIP_LOGGING_GUARD:-}" == "true" ]]; then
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

# --- Check A: Logging config / logger implementation files ---
if printf '%s' "$INPUT" | grep -qE '(logback|log4j2|pino|structlog|logger|logging|LoggingService|AppLogger).*\.(xml|json|ts|py|dart|java|yml|yaml)'; then
  cat << 'EOF'
⚠️  LOGGING GUARD: Você está editando uma configuração de logging ou implementação de logger.

📋 Splunk CIM — Campos obrigatórios no JSON de saída:
  timestamp (ISO 8601 UTC) | level | service | environment
  traceId | spanId | dt.trace_id | message
  Recomendados: event.category | event.action (eventos de negócio)

🔗 Dynatrace — Context propagation:
  - dt.trace_id e dt.span_id via MDC / AsyncLocalStorage / contextvars
  - Nunca sobrescrever traceparent / tracestate injetados pelo OneAgent
  - W3C Trace Context ativo por padrão via OneAgent — não reimplementar

📏 Formato:
  - JSON single-line  (Universal Forwarder não suporta multi-line)
  - Tamanho máximo: 10 KB por evento
  - Log level em produção: INFO  (não DEBUG)

Guardrail: GR-OPS-07 | Referência: .github/instructions/observability.md
EOF
  exit 0
fi

# --- Check B: General source files — prohibit direct console/print output ---
if printf '%s' "$INPUT" | grep -qE '\.(java|ts|tsx|js|jsx|py|dart)("|,|[[:space:]])'; then
  cat << 'EOF'
⚠️  LOGGING GUARD: Verifique que este código NÃO utiliza output direto em produção.

🚫 Proibido em produção:
  Java         → System.out.println() / System.err.println() / e.printStackTrace()
  TypeScript   → console.log() / console.error() / console.warn() / console.debug()
  Python       → print() / logging.basicConfig() sem JSON formatter
  Dart/Flutter → print() / debugPrint()

✅ Usar logger estruturado:
  Java    → SLF4J (log.info / warn / error) + MDC + Logback JSON
  Node.js → Pino com campos Splunk CIM + AsyncLocalStorage
  Python  → structlog com JSONRenderer + contextvars
  Angular/React → LoggingService → backend collector

Guardrail: GR-OPS-07 — Logging padronizado Splunk / Dynatrace
EOF
  exit 0
fi

exit 0
