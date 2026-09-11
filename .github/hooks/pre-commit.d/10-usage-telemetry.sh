#!/bin/bash
# 1Flow Usage Telemetry — pre-commit step (10 — roda antes do DoD Gate)
#
# Shim fino: toda a lógica vive em
# .github/hooks/usage-telemetry/pre-commit-step.sh, para que a feature inteira
# (código, doc, ADRs) permaneça portável em um único diretório — ver
# .github/hooks/usage-telemetry/README.md, seção "Portar para outro
# repositório". NUNCA bloqueia o commit — qualquer falha aqui é silenciosa
# (fail-open).
#
# Executado pelo dispatcher: .github/hooks/pre-commit-dispatcher.sh

set -uo pipefail

REPO_ROOT=$(git rev-parse --show-toplevel 2>/dev/null || printf '')
[[ -z "$REPO_ROOT" ]] && exit 0

STEP_SCRIPT="${REPO_ROOT}/.github/hooks/usage-telemetry/pre-commit-step.sh"
[[ -x "$STEP_SCRIPT" ]] || exit 0

"$STEP_SCRIPT" || true
exit 0
