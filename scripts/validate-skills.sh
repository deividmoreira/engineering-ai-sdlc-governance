#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
FAILED=0

while IFS= read -r -d '' dir; do
  if [[ ! -f "$dir/SKILL.md" ]]; then
    echo "[ERROR] Pasta de skill sem SKILL.md: $dir"
    FAILED=1
  fi
done < <(find "$ROOT_DIR/skills" -mindepth 2 -maxdepth 2 -type d -print0)

if [[ $FAILED -eq 0 ]]; then
  echo "Skills validadas com sucesso."
else
  exit 1
fi
