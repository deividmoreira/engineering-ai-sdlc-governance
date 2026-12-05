#!/bin/bash
# Logging Guard — sessionStart hook
# Injects structured logging standards (Splunk CIM + Dynatrace) at session start.

set -euo pipefail

if [[ "${SKIP_LOGGING_GUARD:-}" == "true" ]]; then
  exit 0
fi

cat << 'EOF'
LOGGING POLICY: All services must use structured JSON logging (single-line) compatible with
Splunk CIM and Dynatrace context propagation. Guardrail: GR-OPS-07.
Required JSON fields: timestamp (ISO 8601 UTC), level, service, environment,
traceId, spanId, dt.trace_id, message. Recommended: event.category, event.action.
Never use System.out / console.log / print() in production code — always use structured logger:
  Java       → SLF4J (log.info/warn/error) + MDC + Logback JSON encoder
  Node.js    → Pino with Splunk CIM fields + AsyncLocalStorage
  Python     → structlog with JSONRenderer + contextvars
  Angular/React → LoggingService utility → backend collector
Max log event size: 10 KB. Production log level: INFO (not DEBUG).
Propagate dt.trace_id and dt.span_id via MDC/AsyncLocalStorage — never override OneAgent traceparent.
Reference: .github/instructions/observability.md, .github/skills/structured-logging-.github/instructions/.
EOF

exit 0
