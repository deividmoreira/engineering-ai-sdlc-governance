#!/bin/bash
# API Docs Guard — sessionStart hook
# Injects contract-first API documentation standards at the start of each Copilot session.

set -euo pipefail

if [[ "${SKIP_API_DOCS_GUARD:-}" == "true" ]]; then
  exit 0
fi

cat << 'EOF'
API DOCUMENTATION POLICY: Every REST API must have an OpenAPI 3.0+ spec that reflects
100% of endpoints. Guardrail: GR-QUA-05 (bloqueante).
Follow contract-first approach — update spec BEFORE implementation.
Conventions: endpoints in kebab-case, plural resources, /v1/ versioning.
Required in spec: ErrorResponse schema in components, pagination (page/size max 100),
security scheme (BearerAuth JWT), unique operationId per endpoint, examples for critical endpoints.
No breaking changes without deprecation (Deprecation + Sunset headers, min 2 sprints notice).
When creating or modifying API endpoints, always verify the OpenAPI spec is updated first.
Reference: .github/instructions/api-standards.md, .github/instructions/quality-gates.md.
EOF

exit 0
