#!/usr/bin/env bash
# collect-dora-metrics.sh — Coleta e consolida métricas DORA de múltiplos projetos GitLab
# Uso: bash scripts/collect-dora-metrics.sh [--group-id <ID>] [--days <N>]
# Saída: metrics-output/dora-report-<timestamp>.json
# Referência: governance/dora-baselines.md, governance/metrics-framework.md

set -euo pipefail

GITLAB_URL="${GITLAB_URL:-https://gitlab.com}"
TOKEN="${GITLAB_API_TOKEN:-}"
GROUP_ID="${GITLAB_GROUP_ID:-}"
PROJECT_IDS_CSV="${GITLAB_PROJECT_IDS:-}"
DAYS="${METRICS_DAYS:-30}"
OUTPUT_DIR="${METRICS_OUTPUT_DIR:-metrics-output}"

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
BLUE='\033[0;34m'
NC='\033[0m'

# Parse argumentos
while [[ $# -gt 0 ]]; do
  case $1 in
    --group-id)      GROUP_ID="$2"; shift 2 ;;
    --project-ids)   PROJECT_IDS_CSV="$2"; shift 2 ;;
    --token)         TOKEN="$2"; shift 2 ;;
    --days)          DAYS="$2"; shift 2 ;;
    --output-dir)    OUTPUT_DIR="$2"; shift 2 ;;
    *) echo "Argumento desconhecido: $1"; exit 1 ;;
  esac
done

# Validar
if [ -z "$TOKEN" ]; then
  echo -e "${RED}❌ GITLAB_API_TOKEN é obrigatório${NC}"
  exit 1
fi

if [ -z "$GROUP_ID" ] && [ -z "$PROJECT_IDS_CSV" ]; then
  echo -e "${RED}❌ Informe GITLAB_GROUP_ID ou GITLAB_PROJECT_IDS (separados por vírgula)${NC}"
  exit 1
fi

mkdir -p "$OUTPUT_DIR"

PERIOD_START=$(date -u -d "$DAYS days ago" +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || \
               date -u -v-"${DAYS}d" +%Y-%m-%dT%H:%M:%SZ)
TIMESTAMP=$(date -u +%Y%m%d_%H%M%S)
API_BASE="$GITLAB_URL/api/v4"

echo ""
echo -e "${BLUE}═══════════════════════════════════════════════════════════${NC}"
echo -e "${BLUE}   DORA Metrics Collector — Engineering Governance v0.5.0  ${NC}"
echo -e "${BLUE}═══════════════════════════════════════════════════════════${NC}"
echo ""
echo "   Período: últimos $DAYS dias"
echo "   Desde:   $PERIOD_START"
echo "   Saída:   $OUTPUT_DIR/"
echo ""

# ─────────────────────────────────────────────────────────────
# Coletar lista de projetos
# ─────────────────────────────────────────────────────────────
collect_projects() {
  local projects="[]"

  if [ -n "$GROUP_ID" ]; then
    echo -e "   ${BLUE}Coletando projetos do grupo $GROUP_ID...${NC}"
    projects=$(curl -s \
      -H "PRIVATE-TOKEN: $TOKEN" \
      "${API_BASE}/groups/${GROUP_ID}/projects?per_page=100&include_subgroups=true" \
      2>/dev/null || echo "[]")
  fi

  if [ -n "$PROJECT_IDS_CSV" ]; then
    IFS=',' read -ra IDS <<< "$PROJECT_IDS_CSV"
    for id in "${IDS[@]}"; do
      proj=$(curl -s \
        -H "PRIVATE-TOKEN: $TOKEN" \
        "${API_BASE}/projects/${id}" \
        2>/dev/null || echo "null")
      if [ "$proj" != "null" ]; then
        echo "   Projeto incluído: $(echo "$proj" | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('name','?'))" 2>/dev/null || echo $id)"
      fi
    done
  fi

  echo "$projects"
}

# ─────────────────────────────────────────────────────────────
# Coletar DORA para um projeto
# ─────────────────────────────────────────────────────────────
collect_project_dora() {
  local project_id="$1"
  local project_name="$2"

  # Deployment frequency
  local deployments
  deployments=$(curl -s \
    -H "PRIVATE-TOKEN: $TOKEN" \
    "${API_BASE}/projects/${project_id}/deployments?environment=production&status=success&updated_after=${PERIOD_START}&per_page=100" \
    2>/dev/null || echo "[]")

  # MR lead time
  local mrs
  mrs=$(curl -s \
    -H "PRIVATE-TOKEN: $TOKEN" \
    "${API_BASE}/projects/${project_id}/merge_requests?state=merged&updated_after=${PERIOD_START}&per_page=100&target_branch=main" \
    2>/dev/null || echo "[]")

  # Incidentes para CFR
  local incidents
  incidents=$(curl -s \
    -H "PRIVATE-TOKEN: $TOKEN" \
    "${API_BASE}/projects/${project_id}/issues?labels=incident&created_after=${PERIOD_START}&per_page=100" \
    2>/dev/null || echo "[]")

  # Calcular métricas
  python3 -c "
import json, sys
from datetime import datetime
from statistics import median

project_id = '$project_id'
project_name = '$project_name'
days = $DAYS
period_start = '$PERIOD_START'

def classify_deploy_freq(freq_per_week):
  if freq_per_week >= 7: return 'Elite'
  if freq_per_week >= 1: return 'High'
  if freq_per_week > 0: return 'Medium'
  return 'Low'

def classify_lead_time(hours):
  if hours is None: return 'N/A'
  if hours < 1: return 'Elite'
  if hours < 24: return 'High'
  if hours < 168: return 'Medium'
  return 'Low'

def classify_cfr(pct):
  if pct is None: return 'N/A'
  if pct <= 5: return 'Elite'
  if pct <= 15: return 'High'
  if pct <= 30: return 'Medium'
  return 'Low'

# Deployments
try:
  deploys = json.loads('$(echo "$deployments" | python3 -c "import sys; print(repr(sys.stdin.read()))" | tr -d "'" | head -c 50000)')
  deploy_count = len(deploys) if isinstance(deploys, list) else 0
except:
  deploy_count = 0

weeks = days / 7.0
freq_per_week = deploy_count / weeks if weeks > 0 else 0

# MRs Lead Time
try:
  mr_list = json.loads('$(echo "$mrs" | python3 -c "import sys; print(repr(sys.stdin.read()))" | tr -d "'" | head -c 50000)')
  durations = []
  for mr in (mr_list if isinstance(mr_list, list) else []):
    try:
      created = datetime.fromisoformat(mr['created_at'].replace('Z','+00:00'))
      merged = datetime.fromisoformat(mr['merged_at'].replace('Z','+00:00')) if mr.get('merged_at') else None
      if merged:
        durations.append((merged-created).total_seconds()/3600)
    except: pass
  lead_time_median = median(durations) if durations else None
  mr_count = len(durations)
except:
  lead_time_median = None
  mr_count = 0

# CFR
try:
  inc_list = json.loads('$(echo "$incidents" | python3 -c "import sys; print(repr(sys.stdin.read()))" | tr -d "'" | head -c 10000)')
  incident_count = len(inc_list) if isinstance(inc_list, list) else 0
  cfr = (incident_count/deploy_count*100) if deploy_count > 0 else None
except:
  incident_count = 0
  cfr = None

result = {
  'project_id': project_id,
  'project_name': project_name,
  'dora': {
    'deployment_frequency': {
      'total': deploy_count,
      'per_week': round(freq_per_week, 2),
      'level': classify_deploy_freq(freq_per_week)
    },
    'lead_time_for_changes': {
      'median_hours': round(lead_time_median, 1) if lead_time_median else None,
      'mrs_analyzed': mr_count,
      'level': classify_lead_time(lead_time_median)
    },
    'change_failure_rate': {
      'percentage': round(cfr, 1) if cfr is not None else None,
      'incidents': incident_count,
      'level': classify_cfr(cfr)
    }
  }
}
print(json.dumps(result))
" 2>/dev/null || echo "{\"project_id\": \"$project_id\", \"project_name\": \"$project_name\", \"error\": \"calculation_failed\"}"
}

# ─────────────────────────────────────────────────────────────
# Coletar para projetos configurados
# ─────────────────────────────────────────────────────────────
PROJECT_RESULTS="[]"

if [ -n "$PROJECT_IDS_CSV" ]; then
  IFS=',' read -ra IDS <<< "$PROJECT_IDS_CSV"
  for project_id in "${IDS[@]}"; do
    project_id=$(echo "$project_id" | tr -d ' ')
    echo -e "   ${BLUE}Coletando projeto $project_id...${NC}"

    PROJECT_INFO=$(curl -s \
      -H "PRIVATE-TOKEN: $TOKEN" \
      "${API_BASE}/projects/${project_id}" 2>/dev/null || echo '{"name":"unknown"}')
    PROJECT_NAME=$(echo "$PROJECT_INFO" | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('name','unknown'))" 2>/dev/null || echo "unknown")

    PROJECT_DORA=$(collect_project_dora "$project_id" "$PROJECT_NAME")

    LEVEL=$(echo "$PROJECT_DORA" | python3 -c "
import sys,json
d=json.load(sys.stdin)
df = d.get('dora',{}).get('deployment_frequency',{}).get('level','?')
lt = d.get('dora',{}).get('lead_time_for_changes',{}).get('level','?')
cfr = d.get('dora',{}).get('change_failure_rate',{}).get('level','?')
print(f'Deploy: {df} | Lead Time: {lt} | CFR: {cfr}')
" 2>/dev/null || echo "N/A")

    echo "   $PROJECT_NAME → $LEVEL"

    PROJECT_RESULTS=$(echo "$PROJECT_RESULTS $PROJECT_DORA" | python3 -c "
import sys, json
parts = sys.stdin.read().split()
results = []
for p in parts:
  try:
    d = json.loads(p)
    if isinstance(d, dict): results.append(d)
    elif isinstance(d, list): results.extend(d)
  except: pass
print(json.dumps(results))
" 2>/dev/null || echo "[]")
  done
fi

# ─────────────────────────────────────────────────────────────
# Gerar relatório consolidado
# ─────────────────────────────────────────────────────────────
OUTPUT_FILE="${OUTPUT_DIR}/dora-report-${TIMESTAMP}.json"

python3 -c "
import json

projects = $PROJECT_RESULTS
timestamp = '$TIMESTAMP'
period_days = $DAYS

# Calcular médias consolidadas
all_df = [p['dora']['deployment_frequency']['per_week'] for p in projects if 'dora' in p and p['dora']['deployment_frequency'].get('per_week') is not None]
all_lt = [p['dora']['lead_time_for_changes']['median_hours'] for p in projects if 'dora' in p and p['dora']['lead_time_for_changes'].get('median_hours') is not None]
all_cfr = [p['dora']['change_failure_rate']['percentage'] for p in projects if 'dora' in p and p['dora']['change_failure_rate'].get('percentage') is not None]

def avg(lst): return round(sum(lst)/len(lst), 2) if lst else None

report = {
  'generated_at': timestamp,
  'period_days': period_days,
  'total_projects': len(projects),
  'consolidated': {
    'avg_deployment_frequency_per_week': avg(all_df),
    'avg_lead_time_hours': avg(all_lt),
    'avg_change_failure_rate_pct': avg(all_cfr)
  },
  'projects': projects
}

print(json.dumps(report, indent=2))
" > "$OUTPUT_FILE" 2>/dev/null

# ─────────────────────────────────────────────────────────────
# Summary
# ─────────────────────────────────────────────────────────────
echo ""
echo -e "${BLUE}═══════════════════════════════════════════════════════════${NC}"
echo -e "${GREEN}✅ Relatório DORA gerado: $OUTPUT_FILE${NC}"
echo ""
echo "📊 Sumário Consolidado:"
python3 -c "
import json
with open('$OUTPUT_FILE') as f:
  r = json.load(f)
c = r['consolidated']
print(f'   Projetos analisados    : {r[\"total_projects\"]}')
print(f'   Avg Deploy Freq/semana : {c[\"avg_deployment_frequency_per_week\"]}')
print(f'   Avg Lead Time (h)      : {c[\"avg_lead_time_hours\"]}')
print(f'   Avg Change Failure Rate: {c[\"avg_change_failure_rate_pct\"]}%')
" 2>/dev/null || true
echo ""
echo "📖 Ref: governance/dora-baselines.md, governance/metrics-framework.md"
echo -e "${BLUE}═══════════════════════════════════════════════════════════${NC}"
echo ""
