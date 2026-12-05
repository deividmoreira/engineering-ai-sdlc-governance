#!/bin/bash
# Lint Guard — sessionStart hook
# Injects lint standards context at the start of each Copilot session.

set -euo pipefail

if [[ "${SKIP_LINT_GUARD:-}" == "true" ]]; then
  exit 0
fi

cat << 'EOF'
LINT POLICY: All code must pass lint with zero violations (quality gate: bloqueante).
- Java: Checkstyle / SpotBugs — follow conventions in .github/instructions/secure-coding.md
- TypeScript/JS: ESLint + Prettier — project configuration
- Python: Ruff / Flake8 + Black — PEP 8 + type hints mandatory
- Dart/Flutter: dart analyze + dart format — effective Dart
- SCSS/CSS: Stylelint — system design tokens
When writing code, always produce lint-clean output: correct naming, organized imports,
proper formatting, no unused variables, no lint suppressions without justification.
Reference: .github/instructions/quality-gates.md — Pipeline gate: lint → 0 violations.
EOF

exit 0
