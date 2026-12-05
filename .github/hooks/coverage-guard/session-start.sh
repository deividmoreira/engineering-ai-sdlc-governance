#!/bin/bash
# Coverage Guard — sessionStart hook
# Injects test coverage standards context at the start of each Copilot session.

set -euo pipefail

if [[ "${SKIP_COVERAGE_GUARD:-}" == "true" ]]; then
  exit 0
fi

cat << 'EOF'
COVERAGE POLICY: All source code changes must maintain test coverage >= 90% (GR-QUA-01).
Delta coverage for new/modified code must also be >= 90%.
Distribution: >= 70% unit tests, >= 20% integration tests, >= 10% e2e/contract tests.
Valid exclusions: pure DTOs, config classes, main class, generated code.
When generating or modifying code, always consider whether tests need to be created or updated.
Never use @Disabled / xit / skip without a linked tracking issue.
Reference: .github/instructions/quality-gates.md, .github/instructions/guardrails.md.
EOF

exit 0
