#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SKILLS_DIR="$ROOT_DIR/.github/skills"
FAILED=0

if [[ ! -d "$SKILLS_DIR" ]]; then
  echo "[ERROR] Diretorio de skills nao encontrado: $SKILLS_DIR"
  exit 1
fi

while IFS= read -r -d '' dir; do
  if [[ ! -f "$dir/SKILL.md" ]]; then
    echo "[ERROR] Pasta de skill sem SKILL.md: $dir"
    FAILED=1
  fi
done < <(find "$SKILLS_DIR" -mindepth 1 -maxdepth 1 -type d -print0)

if [[ $FAILED -eq 0 ]]; then
  echo "Skills validadas com sucesso."
else
  exit 1
fi
