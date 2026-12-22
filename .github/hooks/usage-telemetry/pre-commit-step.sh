#!/bin/bash
# O agregador controla a escrita e o stage na mesma rodada. Um arquivo
# preexistente nunca deve entrar no commit só porque a coleta foi ignorada.
set -uo pipefail

# O worker acompanha HEAD fora do processo do Git.
[[ "$(git config --get oneflow.metricsMode 2>/dev/null)" == sqlite ]] && exit 0

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
bash "$SCRIPT_DIR/aggregate.sh" --stage || true
exit 0
