#!/usr/bin/env bash
set -uo pipefail

# ============================================================================
# telemetry-evidence-check.sh — Sinaliza (nunca bloqueia) evidencia de
# telemetria de uso de IA (.1flow/metrics/*.json, schema 1.0) no diff do MR.
# Momento: merge-gate (job informativo, allow_failure)
# Bloqueante: NAO — ver docs/adr/0009-instalacao-verificavel-de-hooks.md
#
# O que este script NAO faz (limites deliberados):
#   - Nao le transcripts de chat, HOME do desenvolvedor, nem qualquer dado
#     fora do diff versionado deste MR.
#   - Nao prova que a telemetria rodou, nem autenticidade/completude da
#     coleta local — so observa se um artefato versionado valido esta
#     presente no diff.
#   - Nao infere "sem uso de IA" so pela ausencia do arquivo (pode ser
#     opt-out legitimo, bot, commit nao gerado por agente, ou shallow clone
#     sem historico suficiente para calcular o diff).
#   - Nao exige post-commit nem vinculo de SHA (removidos pela ADR-0011 da
#     telemetria) — schema vigente e "1.0", com `blocks[]`.
#
# Variaveis de ambiente:
#   ONEFLOW_BASE_BRANCHES - branches base candidatas para o diff, separadas
#     por espaco (default: "develop main master")
#   CI_MERGE_REQUEST_DIFF_BASE_SHA - se definido (GitLab MR pipeline), usado
#     como base do diff antes de qualquer branch candidata
# ============================================================================

BASE_BRANCHES="${ONEFLOW_BASE_BRANCHES:-develop main master}"

echo "[hook] Verificando evidencia de telemetria de uso de IA no diff (informativo, nao bloqueante)"

if ! command -v git &>/dev/null; then
  echo "INDETERMINADO: git nao encontrado — nao e possivel calcular o diff."
  exit 0
fi

if ! git rev-parse --show-toplevel &>/dev/null; then
  echo "INDETERMINADO: nao e um repositorio Git."
  exit 0
fi

# Resolve a base do diff: GitLab MR pipeline > primeira branch candidata encontrada.
BASE_SHA="${CI_MERGE_REQUEST_DIFF_BASE_SHA:-}"
if [[ -z "$BASE_SHA" ]]; then
  for branch in $BASE_BRANCHES; do
    if git rev-parse --verify "origin/${branch}" &>/dev/null; then
      BASE_SHA=$(git merge-base HEAD "origin/${branch}" 2>/dev/null || printf '')
      [[ -n "$BASE_SHA" ]] && break
    fi
  done
fi

if [[ -z "$BASE_SHA" ]]; then
  echo "INDETERMINADO: nao foi possivel resolver a base do diff (shallow clone, branch base ausente, ou fora de um MR)."
  echo "Isso NAO significa ausencia de telemetria — apenas que este job nao conseguiu verificar."
  exit 0
fi

CHANGED_METRICS_FILES=$(git diff --name-only --diff-filter=ACM "$BASE_SHA"...HEAD -- '.1flow/metrics/*.json' 2>/dev/null || printf '')

if [[ -z "$CHANGED_METRICS_FILES" ]]; then
  echo "AUSENTE: nenhum arquivo .1flow/metrics/*.json no diff deste MR."
  echo "Pode ser: opt-out deliberado, bot/automacao, commit sem uso de IA, ou hook de telemetria nao instalado."
  echo "Para garantir a instalacao: bash .github/hooks/usage-telemetry/install.sh --check"
  exit 0
fi

VALID_COUNT=0
INVALID_COUNT=0

while IFS= read -r metrics_file; do
  [[ -z "$metrics_file" ]] && continue
  [[ -f "$metrics_file" ]] || continue

  if ! command -v jq &>/dev/null; then
    echo "INDETERMINADO: jq ausente — nao e possivel validar o conteudo de ${metrics_file}."
    continue
  fi

  SCHEMA_VERSION=$(jq -r '.schemaVersion // empty' "$metrics_file" 2>/dev/null)
  HAS_BLOCKS=$(jq -e '(.blocks // []) | length > 0' "$metrics_file" &>/dev/null && echo "true" || echo "false")

  if [[ "$SCHEMA_VERSION" == "1.0" && "$HAS_BLOCKS" == "true" ]]; then
    echo "VALIDO: ${metrics_file} (schemaVersion=1.0, com blocos)"
    VALID_COUNT=$((VALID_COUNT + 1))
  else
    echo "INVALIDO: ${metrics_file} (schemaVersion='${SCHEMA_VERSION:-ausente}', blocks presentes=${HAS_BLOCKS}) — nao corresponde ao contrato vigente (schema 1.0)."
    INVALID_COUNT=$((INVALID_COUNT + 1))
  fi
done <<< "$CHANGED_METRICS_FILES"

echo ""
echo "[hook] Resumo: ${VALID_COUNT} arquivo(s) valido(s), ${INVALID_COUNT} arquivo(s) invalido(s)."
echo "[hook] Este job e informativo e nunca bloqueia o merge (ver ADR-0009)."
exit 0
