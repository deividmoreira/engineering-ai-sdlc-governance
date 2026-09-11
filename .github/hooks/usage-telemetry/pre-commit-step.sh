#!/bin/bash
# 1Flow Usage Telemetry — pre-commit step
#
# Materializa .1flow/metrics/<branch-slug>.json a partir dos dados locais
# coletados pelos hooks de usage-telemetry e adiciona o arquivo ao commit em
# andamento. NUNCA bloqueia o commit — qualquer falha é silenciosa (fail-open),
# registrada em ~/.1flow/telemetry/collector.log.
#
# Invocado pelo shim .github/hooks/pre-commit.d/10-usage-telemetry.sh, que por
# sua vez é chamado pelo dispatcher genérico
# (.github/hooks/pre-commit-dispatcher.sh). Fica dentro deste diretório para
# que toda a feature permaneça portável em um único local (ver README.md,
# seção "Portar para outro repositório").

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

REPO_ROOT=$(git rev-parse --show-toplevel 2>/dev/null || printf '')
[[ -z "$REPO_ROOT" ]] && exit 0

AGGREGATE_SCRIPT="${SCRIPT_DIR}/aggregate.sh"
[[ -x "$AGGREGATE_SCRIPT" ]] || exit 0

# shellcheck source=lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh" 2>/dev/null || true

# Visibilidade: captura novas linhas "collector.degraded" gravadas DURANTE
# esta execucao e as ecoa em stderr. O collector.log ja registrava tudo, mas
# silenciosamente — sem isso, uma agregacao vazia (ex.: ledger travado por
# incompatibilidade de tipo, transcript ausente) so era percebida ao inspecionar
# o log manualmente. Puramente informativo: nunca bloqueia o commit.
if declare -f tel_home &>/dev/null; then
  COLLECTOR_LOG="$(tel_home)/collector.log"
else
  COLLECTOR_LOG="${HOME:-/tmp}/.1flow/telemetry/collector.log"
fi
LOG_LINES_BEFORE=0
if [[ -f "$COLLECTOR_LOG" ]]; then
  LOG_LINES_BEFORE=$(wc -l < "$COLLECTOR_LOG" 2>/dev/null | tr -d '[:space:]')
  [[ "$LOG_LINES_BEFORE" =~ ^[0-9]+$ ]] || LOG_LINES_BEFORE=0
fi

"$AGGREGATE_SCRIPT" || true

if [[ -f "$COLLECTOR_LOG" ]]; then
  tail -n "+$((LOG_LINES_BEFORE + 1))" "$COLLECTOR_LOG" 2>/dev/null \
    | grep 'collector\.degraded' \
    | while IFS= read -r degraded_line; do
        printf '⚠️  1Flow usage-telemetry: %s\n' "$degraded_line" >&2
      done
fi

BRANCH=$(git rev-parse --abbrev-ref HEAD 2>/dev/null || printf '')
if [[ -n "$BRANCH" && "$BRANCH" != "HEAD" ]]; then
  # Fonte unica de caminho/slug e do predicado de agregacao vazia (lib/common.sh)
  # — nunca reimplementar aqui. A duplicacao anterior entre este arquivo e
  # aggregate.sh ja causou uma divergencia documentada.
  if declare -f tel_metrics_file &>/dev/null; then
    METRICS_FILE=$(tel_metrics_file "$BRANCH" "$REPO_ROOT")
  else
    METRICS_FILE="${REPO_ROOT}/.1flow/metrics/$(printf '%s' "$BRANCH" | tr '/' '-' | sed 's/\.\.//g' | sed 's/[^A-Za-z0-9._-]/-/g').json"
  fi

  # Só adiciona ao commit se o arquivo existir e não representar uma
  # agregação integralmente vazia (aggregate.sh já garante que nunca
  # cria/sobrescreve um arquivo vazio — esta é uma segunda barreira,
  # defensiva, contra artefatos inválidos legados).
  if [[ -n "$METRICS_FILE" && -f "$METRICS_FILE" ]] && command -v jq &>/dev/null; then
    IS_EMPTY="true"
    if declare -f tel_metrics_is_empty &>/dev/null; then
      IS_EMPTY=$(tel_metrics_is_empty "$METRICS_FILE")
    fi
    [[ "$IS_EMPTY" != "true" ]] && git add "$METRICS_FILE" 2>/dev/null || true
  elif [[ -n "$METRICS_FILE" && -f "$METRICS_FILE" ]]; then
    # jq indisponível: melhor esforço, mantém comportamento anterior.
    git add "$METRICS_FILE" 2>/dev/null || true
  fi
fi

exit 0
