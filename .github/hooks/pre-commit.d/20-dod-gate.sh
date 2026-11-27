#!/bin/bash
# 1Flow — pre-commit step (20 — DoD Gate)
#
# Delega para o DoD Gate existente (.github/hooks/dod-gate/pre-commit.sh),
# preservando integralmente seu comportamento de bloqueio de commit. Roda
# DEPOIS da telemetria (10-usage-telemetry.sh) para garantir que a métrica
# seja registrada mesmo quando o DoD bloqueia o commit.
#
# Executado pelo dispatcher: .github/hooks/pre-commit-dispatcher.sh

set -uo pipefail

REPO_ROOT=$(git rev-parse --show-toplevel 2>/dev/null || printf '')
[[ -z "$REPO_ROOT" ]] && exit 0

DOD_GATE_SCRIPT="${REPO_ROOT}/.github/hooks/dod-gate/pre-commit.sh"
[[ -f "$DOD_GATE_SCRIPT" ]] || exit 0

# Invoca via "bash <script>" (não "[[ -x ]] && exec") — no Windows
# (NTFS/core.fileMode=false), o bit +x pode nunca refletir o estado real do
# arquivo. Ver docs/adr/0012-suporte-windows-hooks.md.
exec bash "$DOD_GATE_SCRIPT"
