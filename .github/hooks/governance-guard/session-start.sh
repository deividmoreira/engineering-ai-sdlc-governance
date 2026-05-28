#!/bin/bash
# Governance Guard — sessionStart hook
# Reminds Copilot of governance boundaries at session start.

set -euo pipefail

if [[ "${SKIP_GOVERNANCE_GUARD:-}" == "true" ]]; then
  exit 0
fi

cat << 'EOF'
GOVERNANCE POLICY: This workspace contains protected governance assets in
.github/agents/, .github/instructions/, .github/skills/, and .github/hooks/.
Treat these files with the same care as production infrastructure.
Any change to a governance asset must:
  1. Have a clear justification linked to a governance review or issue
  2. Be peer-reviewed by a tech lead before merging (>= 1 approval required)
  3. Be logged in CHANGELOG.md with a version bump
Never remove guardrails, weaken coverage thresholds, or expand agent permissions
without tech lead approval. Do not disable CI/CD workflows as a bug workaround.
Reference: .github/instructions/guardrails.md, .github/instructions/branching-pr-policy.md.
EOF

exit 0
