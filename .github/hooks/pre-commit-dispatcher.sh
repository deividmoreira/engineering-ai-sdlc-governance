#!/bin/bash
# 1Flow — pre-commit dispatcher
#
# Ponto único de entrada para o git pre-commit hook deste repositório. Executa
# em ordem todos os scripts executáveis em .github/hooks/pre-commit.d/*.sh e
# propaga o primeiro exit code diferente de zero (a primeira falha bloqueia o
# commit; os scripts seguintes ainda são executados para que efeitos
# colaterais não-bloqueantes, como a telemetria, sempre rodem).
#
# Ordem (definida pelo prefixo numérico do nome do arquivo):
#   10-usage-telemetry.sh  — nunca bloqueia; materializa .1flow/metrics/*.json
#   20-dod-gate.sh         — pode bloquear o commit (Definition of Done)
#
# Instalação: .github/hooks/usage-telemetry/install.sh ou
#             .github/hooks/dod-gate/install.sh (ambos convergem para este
#             dispatcher e detectam/migram instalações anteriores).
#
# Bypass total: git commit --no-verify (ver aviso de segurança em cada hook).

set -uo pipefail

REPO_ROOT=$(git rev-parse --show-toplevel 2>/dev/null || pwd)
HOOKS_D="${REPO_ROOT}/.github/hooks/pre-commit.d"

[[ -d "$HOOKS_D" ]] || exit 0

STATUS=0
for hook in "$HOOKS_D"/*.sh; do
  [[ -f "$hook" ]] || continue
  [[ -x "$hook" ]] || chmod +x "$hook" 2>/dev/null || true
  "$hook"
  code=$?
  if [[ $code -ne 0 && $STATUS -eq 0 ]]; then
    STATUS=$code
  fi
done

exit $STATUS
