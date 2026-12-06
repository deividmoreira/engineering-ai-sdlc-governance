#!/usr/bin/env bash
set -euo pipefail

SOURCE_REPO_NAME=${1:-engineering-sdlc-governance}
TARGET_TEMPLATE_PATH=${2:-../engineering-service-template}

echo "Syncing approved SDLC governance assets from ${SOURCE_REPO_NAME} to ${TARGET_TEMPLATE_PATH}"
mkdir -p "${TARGET_TEMPLATE_PATH}"

for dir in agents hooks instructions prompts skills; do
  if [ -d "./.github/${dir}" ]; then
    rsync -a --delete "./.github/${dir}/" "${TARGET_TEMPLATE_PATH}/.github/${dir}/"
  fi
done

if [ -d "./.github/templates/techdocs" ]; then
  mkdir -p "${TARGET_TEMPLATE_PATH}/.github/templates/techdocs"
  rsync -a "./.github/templates/techdocs/" "${TARGET_TEMPLATE_PATH}/.github/templates/techdocs/"
fi

if [ -f "./.github/1flow-version" ]; then
  mkdir -p "${TARGET_TEMPLATE_PATH}/.github"
  cp "./.github/1flow-version" "${TARGET_TEMPLATE_PATH}/.github/1flow-version"
fi

if [ -d "./.github/templates/checkpoint" ]; then
  mkdir -p "${TARGET_TEMPLATE_PATH}/.github/templates/checkpoint"
  rsync -a "./.github/templates/checkpoint/" "${TARGET_TEMPLATE_PATH}/.github/templates/checkpoint/"
fi

if [ -d "./templates" ]; then
  rsync -a --delete "./templates/" "${TARGET_TEMPLATE_PATH}/templates/"
fi

echo "Sync completed"
