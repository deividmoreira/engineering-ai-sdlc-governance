#!/usr/bin/env bash
set -euo pipefail

SOURCE_REPO_NAME=${1:-engineering-sdlc-governance}
TARGET_TEMPLATE_PATH=${2:-../engineering-service-template}

echo "Syncing approved SDLC governance assets from ${SOURCE_REPO_NAME} to ${TARGET_TEMPLATE_PATH}"
mkdir -p "${TARGET_TEMPLATE_PATH}"

for dir in standards instructions agents hooks skills templates; do
  if [ -d "./${dir}" ]; then
    rsync -a --delete "./${dir}/" "${TARGET_TEMPLATE_PATH}/${dir}/"
  fi
done

echo "Sync completed"
