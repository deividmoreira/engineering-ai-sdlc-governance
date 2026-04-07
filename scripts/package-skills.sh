#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT_DIR="$ROOT_DIR/dist"
mkdir -p "$OUT_DIR"

tar -czf "$OUT_DIR/engineering-ai-sdlc-governance.tar.gz" -C "$ROOT_DIR" .
echo "Pacote gerado em $OUT_DIR/engineering-ai-sdlc-governance.tar.gz"
