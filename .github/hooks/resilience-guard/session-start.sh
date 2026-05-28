#!/bin/bash
# Resilience Guard — sessionStart hook
# Injects resilience pattern standards at the start of each Copilot session.

set -euo pipefail

if [[ "${SKIP_RESILIENCE_GUARD:-}" == "true" ]]; then
  exit 0
fi

cat << 'EOF'
RESILIENCE POLICY: Every external dependency (API, database, queue, cache) must have:
- Explicit timeout (default 5s — adjust per SLA)
- Retry with exponential backoff + jitter (max 3 attempts: 100ms/200ms/400ms)
- Circuit breaker (50% error threshold in window of 10 requests: Closed -> Open -> Half-Open)
- Fallback for critical dependencies (local cache, default value, degraded response)
- Bulkhead isolation (separate connection pools per dependency)
Health checks must differentiate liveness from readiness — an unavailable dependency
affects readiness, not liveness.
Stack: Java → Resilience4j | Node.js → opossum + axios-retry | Python → tenacity + pybreaker.
Reference: .github/instructions/observability.md. Skill: .github/skills/resilience-pattern-checker/.
EOF

exit 0
