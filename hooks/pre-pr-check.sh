#!/usr/bin/env bash
set -euo pipefail

echo "[hook] Running pre-PR checks"
[ -f ./mvnw ] && ./mvnw -q -DskipTests compile || true
[ -f gradlew ] && ./gradlew -q classes || true

echo "[hook] Pre-PR checks finished"
