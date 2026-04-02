#!/usr/bin/env bash
set -euo pipefail

echo "[hook] Validating common secret patterns"
if grep -RInE '(AKIA[0-9A-Z]{16}|-----BEGIN (RSA|EC|OPENSSH) PRIVATE KEY-----|password\s*=|secret\s*=)' . --exclude-dir=.git; then
  echo "Potential secret or credential pattern detected"
  exit 1
fi

echo "[hook] No obvious secret pattern detected"
