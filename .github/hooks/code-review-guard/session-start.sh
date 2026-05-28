#!/bin/bash
# Code Review Guard — sessionStart hook
# Injects code review culture context at the start of each Copilot session.

set -euo pipefail

if [[ "${SKIP_CODE_REVIEW_GUARD:-}" == "true" ]]; then
  exit 0
fi

cat << 'EOF'
CODE REVIEW POLICY: All changes are subject to review across 6 dimensions:
design, security, tests, performance, readability, operability.
Classify findings as:
  [BLOCKING]   — must fix: security vulnerabilities, bugs, guardrail violations, missing tests
  [SUGGESTION] — recommended: simplification, design improvement, performance
  [NIT]        — style preference not covered by linter
Guardrails are inviolable — see .github/instructions/guardrails.md.
Approval requirements: >= 1 for normal changes, >= 2 for critical (PCI, auth, infra, core banking,
>500 lines, >3 services). SLA: <= 4h normal, <= 1h hotfix.
Reference: .github/instructions/code-review-standards.md, .github/instructions/branching-pr-policy.md.
EOF

exit 0
