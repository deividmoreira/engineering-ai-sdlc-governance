#!/usr/bin/env bash
set -euo pipefail

echo "[hook] Release readiness"
[ -d docs/runbooks ] || echo "Warning: docs/runbooks not found"
[ -d docs/adr ] || echo "Warning: docs/adr not found"
[ -f README.md ] || { echo "README.md not found"; exit 1; }

echo "[hook] Release readiness finished"
