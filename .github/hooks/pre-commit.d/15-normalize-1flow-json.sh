#!/bin/bash
# 1Flow — pre-commit step (15 — Normalização de JSON do DoD/telemetria)
#
# Delega para .github/hooks/json-normalize/normalize.sh, que remove BOM/CRLF
# dos JSON staged do DoD (docs/reports/dod/*.json) e da telemetria
# (.1flow/metrics/*.json) — ver docs/adr/0011-normalizacao-utf8-sem-bom-e-lf.md.
#
# Roda DEPOIS da telemetria (10-usage-telemetry.sh, que já faz `git add` do
# próprio arquivo de métricas) e ANTES do DoD Gate (20-dod-gate.sh), para que
# o JSON do DoD gerado nesta mesma sessão já chegue normalizado antes de um
# eventual bloqueio.
#
# Nunca bloqueia o commit (fail-open), igual aos demais passos desta pasta.
#
# Executado pelo dispatcher: .github/hooks/pre-commit-dispatcher.sh

set -uo pipefail

REPO_ROOT=$(git rev-parse --show-toplevel 2>/dev/null || printf '')
[[ -z "$REPO_ROOT" ]] && exit 0

NORMALIZE_SCRIPT="${REPO_ROOT}/.github/hooks/json-normalize/normalize.sh"
[[ -f "$NORMALIZE_SCRIPT" ]] || exit 0

bash "$NORMALIZE_SCRIPT"
exit 0
