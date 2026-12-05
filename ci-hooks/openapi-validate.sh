#!/usr/bin/env bash
set -euo pipefail

# ============================================================================
# openapi-validate.sh — Valida existência e sintaxe de spec OpenAPI
# Momento: merge-gate (CI job)
# Referência: .github/instructions/guardrails.md (GR-OPS-01), .github/instructions/api-standards.md
# ============================================================================

echo "[hook] Validando spec OpenAPI"

SPEC_FOUND=""

# Procurar spec OpenAPI em locais comuns
SEARCH_PATHS=(
  "openapi.yml" "openapi.yaml" "openapi.json"
  "swagger.yml" "swagger.yaml" "swagger.json"
  "src/main/resources/openapi.yml" "src/main/resources/openapi.yaml"
  "src/main/resources/openapi.json"
  "docs/api/openapi.yml" "docs/api/openapi.yaml"
  "docs/api/openapi.json"
)

for path in "${SEARCH_PATHS[@]}"; do
  if [ -f "$path" ]; then
    SPEC_FOUND="$path"
    break
  fi
done

# Busca recursiva como fallback
if [ -z "$SPEC_FOUND" ]; then
  SPEC_FOUND=$(find . -maxdepth 4 \
    \( -name "openapi.yml" -o -name "openapi.yaml" -o -name "openapi.json" \) \
    -not -path "*/node_modules/*" \
    -not -path "*/.git/*" \
    -not -path "*/target/*" \
    -not -path "*/build/*" \
    2>/dev/null | head -1)
fi

if [ -z "$SPEC_FOUND" ]; then
  echo "AVISO: Spec OpenAPI não encontrada"
  echo "APIs REST devem ter spec OpenAPI 3.0+ (GR-OPS-01)"
  echo "Se este não é um serviço REST, ignore este aviso"
  exit 0
fi

echo "Spec encontrada: $SPEC_FOUND"

# Validar sintaxe YAML/JSON
if [[ "$SPEC_FOUND" == *.json ]]; then
  if command -v python3 &>/dev/null; then
    python3 -c "import json; json.load(open('$SPEC_FOUND'))" 2>/dev/null || {
      echo "FALHA: Spec OpenAPI com JSON inválido"
      exit 1
    }
    echo "OK: JSON válido"
  fi
elif [[ "$SPEC_FOUND" == *.yml ]] || [[ "$SPEC_FOUND" == *.yaml ]]; then
  if command -v python3 &>/dev/null; then
    python3 -c "import yaml; yaml.safe_load(open('$SPEC_FOUND'))" 2>/dev/null || {
      echo "FALHA: Spec OpenAPI com YAML inválido"
      exit 1
    }
    echo "OK: YAML válido"
  fi
fi

# Validar que contém campos obrigatórios
if command -v python3 &>/dev/null; then
  python3 -c "
import json, yaml, sys
with open('$SPEC_FOUND') as f:
    if '$SPEC_FOUND'.endswith('.json'):
        spec = json.load(f)
    else:
        spec = yaml.safe_load(f)
errors = []
if 'openapi' not in spec and 'swagger' not in spec:
    errors.append('Campo openapi ou swagger ausente')
if 'info' not in spec:
    errors.append('Campo info ausente')
elif 'title' not in spec.get('info', {}) or 'version' not in spec.get('info', {}):
    errors.append('info.title e info.version são obrigatórios')
if 'paths' not in spec:
    errors.append('Campo paths ausente')
if errors:
    for e in errors: print(f'FALHA: {e}')
    sys.exit(1)
print('OK: Campos obrigatórios presentes (openapi, info, paths)')
" || exit 1
fi

echo "[hook] OpenAPI validate PASSOU"
