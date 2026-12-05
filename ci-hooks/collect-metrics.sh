#!/usr/bin/env bash
# collect-metrics.sh — Coleta métricas DORA e de engenharia via GitLab API
# Saída: JSON em metrics-output/ para ingestão em dashboard
# Referência: governance/metrics-framework.md, governance/dora-baselines.md
# Uso: bash ci-hooks/collect-metrics.sh --project-id <ID> --token <TOKEN> [--days <N>]

set -euo pipefail

# ─────────────────────────────────────────────────────────────
# Configuração
# ─────────────────────────────────────────────────────────────
GITLAB_URL="${GITLAB_URL:-https://gitlab.com}"
PROJECT_ID="${GITLAB_PROJECT_ID:-}"
TOKEN="${GITLAB_API_TOKEN:-}"
DAYS="${METRICS_DAYS:-30}"
OUTPUT_DIR="${METRICS_OUTPUT_DIR:-metrics-output}"

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

# Parse argumentos
while [[ $# -gt 0 ]]; do
  case $1 in
    --project-id) PROJECT_ID="$2"; shift 2 ;;
    --token)      TOKEN="$2"; shift 2 ;;
    --days)       DAYS="$2"; shift 2 ;;
    --output-dir) OUTPUT_DIR="$2"; shift 2 ;;
    *) echo "Argumento desconhecido: $1"; exit 1 ;;
  esac
done

# Validar configuração
if [ -z "$PROJECT_ID" ] || [ -z "$TOKEN" ]; then
  echo -e "${RED}❌ Variáveis obrigatórias: GITLAB_PROJECT_ID e GITLAB_API_TOKEN${NC}"
  echo "   Uso: bash collect-metrics.sh --project-id <ID> --token <TOKEN>"
  echo "   Ou definir variáveis de ambiente: GITLAB_PROJECT_ID e GITLAB_API_TOKEN"
  exit 1
fi

mkdir -p "$OUTPUT_DIR"

PERIOD_START=$(date -u -d "$DAYS days ago" +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || \
               date -u -v-"${DAYS}d" +%Y-%m-%dT%H:%M:%SZ)
PERIOD_END=$(date -u +%Y-%m-%dT%H:%M:%SZ)
TIMESTAMP=$(date -u +%Y%m%d_%H%M%S)

API_BASE="$GITLAB_URL/api/v4"
AUTH_HEADER="PRIVATE-TOKEN: $TOKEN"

echo "📊 Coletando métricas DORA e engenharia..."
echo "   Projeto: $PROJECT_ID"
echo "   Período: últimos $DAYS dias ($PERIOD_START → $PERIOD_END)"
echo ""

# ─────────────────────────────────────────────────────────────
# Função helper: GitLab API com paginação
# ─────────────────────────────────────────────────────────────
gitlab_get_all() {
  local endpoint="$1"
  local page=1
  local all_results="[]"

  while true; do
    local response
    response=$(curl -s --fail \
      -H "$AUTH_HEADER" \
      "${API_BASE}${endpoint}&page=${page}&per_page=100" 2>/dev/null) || {
      echo -e "${YELLOW}⚠️  Falha na API: ${endpoint}${NC}" >&2
      echo "[]"
      return
    }

    local count
    count=$(echo "$response" | python3 -c "import sys,json; d=json.load(sys.stdin); print(len(d) if isinstance(d,list) else 0)" 2>/dev/null || echo "0")

    if [ "$count" -eq 0 ]; then
      break
    fi

    all_results=$(echo "$all_results $response" | python3 -c "
import sys,json
parts = sys.stdin.read().split()
combined = []
for p in parts:
  try:
    d = json.loads(p)
    if isinstance(d, list):
      combined.extend(d)
  except: pass
print(json.dumps(combined))
" 2>/dev/null || echo "[]")

    page=$((page + 1))
    if [ "$count" -lt 100 ]; then
      break
    fi
  done

  echo "$all_results"
}

# ─────────────────────────────────────────────────────────────
# 1. Deployment Frequency
# ─────────────────────────────────────────────────────────────
echo "📌 Coletando Deployment Frequency..."

DEPLOYMENTS=$(curl -s --fail \
  -H "$AUTH_HEADER" \
  "${API_BASE}/projects/${PROJECT_ID}/deployments?environment=production&status=success&updated_after=${PERIOD_START}&per_page=100" \
  2>/dev/null || echo "[]")

DEPLOY_COUNT=$(echo "$DEPLOYMENTS" | python3 -c "
import sys,json
d = json.load(sys.stdin)
if isinstance(d, list):
  print(len(d))
else:
  print(0)
" 2>/dev/null || echo "0")

DEPLOY_FREQ=$(python3 -c "
count = $DEPLOY_COUNT
days = $DAYS
weeks = days / 7.0
freq_per_week = count / weeks if weeks > 0 else 0
level = 'Low'
if freq_per_week >= 7: level = 'Elite'
elif freq_per_week >= 1: level = 'High'
elif count >= 1: level = 'Medium'
print(f'{freq_per_week:.2f}|{level}|{count}')
" 2>/dev/null || echo "0|Unknown|0")

IFS='|' read -r FREQ_VAL FREQ_LEVEL FREQ_COUNT <<< "$DEPLOY_FREQ"
echo "   Deploys: $FREQ_COUNT | Frequência: ${FREQ_VAL}/semana | Nível: $FREQ_LEVEL"

# ─────────────────────────────────────────────────────────────
# 2. Lead Time for Changes (aproximação via MRs mergeados)
# ─────────────────────────────────────────────────────────────
echo "📌 Coletando Lead Time for Changes..."

MRS=$(curl -s --fail \
  -H "$AUTH_HEADER" \
  "${API_BASE}/projects/${PROJECT_ID}/merge_requests?state=merged&updated_after=${PERIOD_START}&per_page=100&target_branch=main" \
  2>/dev/null || echo "[]")

LEAD_TIME_STATS=$(echo "$MRS" | python3 -c "
import sys, json
from datetime import datetime

mrs = json.load(sys.stdin)
if not isinstance(mrs, list) or len(mrs) == 0:
  print('N/A|N/A|0')
  sys.exit()

durations = []
for mr in mrs:
  try:
    created = datetime.fromisoformat(mr['created_at'].replace('Z','+00:00'))
    merged = datetime.fromisoformat(mr['merged_at'].replace('Z','+00:00')) if mr.get('merged_at') else None
    if merged:
      delta_hours = (merged - created).total_seconds() / 3600
      durations.append(delta_hours)
  except: pass

if not durations:
  print('N/A|N/A|0')
  sys.exit()

durations.sort()
median = durations[len(durations)//2]
level = 'Low'
if median < 1: level = 'Elite'
elif median < 24: level = 'High'
elif median < 168: level = 'Medium'
print(f'{median:.1f}|{level}|{len(durations)}')
" 2>/dev/null || echo "N/A|Unknown|0")

IFS='|' read -r LT_VAL LT_LEVEL LT_COUNT <<< "$LEAD_TIME_STATS"
echo "   MRs analisados: $LT_COUNT | Mediana: ${LT_VAL}h | Nível: $LT_LEVEL"

# ─────────────────────────────────────────────────────────────
# 3. Change Failure Rate (via issues com label 'incident')
# ─────────────────────────────────────────────────────────────
echo "📌 Coletando Change Failure Rate..."

INCIDENTS=$(curl -s --fail \
  -H "$AUTH_HEADER" \
  "${API_BASE}/projects/${PROJECT_ID}/issues?labels=incident&created_after=${PERIOD_START}&per_page=100" \
  2>/dev/null || echo "[]")

INCIDENT_COUNT=$(echo "$INCIDENTS" | python3 -c "
import sys,json
d = json.load(sys.stdin)
print(len(d) if isinstance(d, list) else 0)
" 2>/dev/null || echo "0")

CFR=$(python3 -c "
deploys = $DEPLOY_COUNT
incidents = $INCIDENT_COUNT
if deploys == 0:
  print('N/A|N/A')
else:
  cfr = (incidents/deploys)*100
  level = 'Low'
  if cfr <= 5: level = 'Elite'
  elif cfr <= 15: level = 'High'
  elif cfr <= 30: level = 'Medium'
  print(f'{cfr:.1f}|{level}')
" 2>/dev/null || echo "N/A|Unknown")

IFS='|' read -r CFR_VAL CFR_LEVEL <<< "$CFR"
echo "   Incidents: $INCIDENT_COUNT / Deploys: $DEPLOY_COUNT | CFR: ${CFR_VAL}% | Nível: $CFR_LEVEL"

# ─────────────────────────────────────────────────────────────
# 4. Hook Compliance (via pipeline jobs)
# ─────────────────────────────────────────────────────────────
echo "📌 Coletando Hook Compliance..."

PIPELINES=$(curl -s --fail \
  -H "$AUTH_HEADER" \
  "${API_BASE}/projects/${PROJECT_ID}/pipelines?updated_after=${PERIOD_START}&per_page=100" \
  2>/dev/null || echo "[]")

PIPELINE_COUNT=$(echo "$PIPELINES" | python3 -c "
import sys,json
d = json.load(sys.stdin)
print(len(d) if isinstance(d, list) else 0)
" 2>/dev/null || echo "0")

# ─────────────────────────────────────────────────────────────
# 5. Gerar JSON de saída
# ─────────────────────────────────────────────────────────────
OUTPUT_FILE="${OUTPUT_DIR}/metrics_${TIMESTAMP}.json"

python3 -c "
import json
from datetime import datetime

metrics = {
  'collected_at': '$TIMESTAMP',
  'period_days': $DAYS,
  'period_start': '$PERIOD_START',
  'period_end': '$PERIOD_END',
  'project_id': '$PROJECT_ID',
  'dora': {
    'deployment_frequency': {
      'value_per_week': float('$FREQ_VAL') if '$FREQ_VAL' != 'N/A' else None,
      'total_deploys': $FREQ_COUNT,
      'level': '$FREQ_LEVEL'
    },
    'lead_time_for_changes': {
      'median_hours': float('$LT_VAL') if '$LT_VAL' not in ('N/A','') else None,
      'mrs_analyzed': $LT_COUNT,
      'level': '$LT_LEVEL'
    },
    'change_failure_rate': {
      'percentage': float('$CFR_VAL') if '$CFR_VAL' not in ('N/A','') else None,
      'incident_count': $INCIDENT_COUNT,
      'level': '$CFR_LEVEL'
    }
  },
  'pipeline': {
    'total_pipelines_period': $PIPELINE_COUNT
  }
}

print(json.dumps(metrics, indent=2))
" > "$OUTPUT_FILE" 2>/dev/null

echo ""
echo "─────────────────────────────────────────────"
echo -e "${GREEN}✅ Métricas coletadas → $OUTPUT_FILE${NC}"
echo ""
echo "📊 Summary DORA:"
echo "   Deployment Frequency : ${FREQ_VAL}/semana → $FREQ_LEVEL"
echo "   Lead Time for Changes: ${LT_VAL}h (mediana) → $LT_LEVEL"
echo "   Change Failure Rate  : ${CFR_VAL}% → $CFR_LEVEL"
echo ""
echo "📖 Ref: governance/dora-baselines.md, governance/metrics-framework.md"
