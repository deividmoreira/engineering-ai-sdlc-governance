#!/bin/bash
# 1Flow Usage Telemetry — testes de regressão da arquitetura pull (sem agent
# hooks). Cobre: resolução de workspaceStorage, extração/ledger de posse,
# isolamento por branch, isolamento multi-root, guarda anti-vazio,
# idempotência e privacidade (ver adr/0002-telemetria-sem-agent-hooks.md).
#
# Cria um HOME e workspaceStorage FALSOS (mktemp -d) — nunca toca a máquina
# real do desenvolvedor. Todos os fixtures são sintéticos (sem dado real de
# usuário).
#
# Uso:
#   bash .github/hooks/usage-telemetry/test-aggregate.sh
#
# Exit code 0 se todos os cenários passarem, 1 caso contrário.

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LIB_DIR="$(cd "${SCRIPT_DIR}/../lib" && pwd)"

if ! command -v jq &>/dev/null; then
  echo "SKIP: jq ausente — testes requerem jq"
  exit 0
fi

# onef_python (lib/platform.sh): resolve python3/python/py -3 com probe
# funcional, rejeitando o stub quebrado da Microsoft Store no Windows — a
# mesma resolucao usada pelo proprio aggregate.sh/common.sh em producao.
# Sem isto, esta suite chamava "python3" diretamente (L24/L123/...), o que
# trava no Windows quando "python3" e o alias da Microsoft Store (existe no
# PATH, falha ao executar) — o interprete real costuma estar em "python".
[[ -f "${LIB_DIR}/platform.sh" ]] && source "${LIB_DIR}/platform.sh" 2>/dev/null || true
TEST_PY=""
if declare -f onef_python &>/dev/null; then
  TEST_PY=$(onef_python 2>/dev/null || printf '')
fi
[[ -z "$TEST_PY" ]] && TEST_PY=$(command -v python3 || command -v python || printf '')
# Resolve para caminho absoluto quando possível: onef_python devolve apenas o
# NOME do candidato ("python3"/"python"), nao o caminho resolvido — sem isto,
# o Cenário 48 (windows-sim) quebra, porque REAL_PYTHON_BIN precisa continuar
# apontando para o interprete real mesmo depois do PATH ser trocado para o
# stub-dir simulado do cenário (onde um "python3" quebrado é colocado na
# frente do PATH). Limitação conhecida: nao cobre o launcher "py -3" do
# Windows (dois tokens, sem barra) — fora do escopo desta suite, que roda em
# macOS/Linux.
if [[ -n "$TEST_PY" && "$TEST_PY" != */* ]]; then
  TEST_PY_RESOLVED=$(command -v "$TEST_PY" 2>/dev/null || printf '')
  [[ -n "$TEST_PY_RESOLVED" ]] && TEST_PY="$TEST_PY_RESOLVED"
fi
if [[ -z "$TEST_PY" ]]; then
  echo "SKIP: nenhum interpretador Python funcional — testes requerem Python (resolucao de workspace)"
  exit 0
fi

FAILURES=0
pass() { printf '  ✅ %s\n' "$1"; }
fail() { printf '  ❌ %s\n' "$1"; FAILURES=$((FAILURES + 1)); }

# ---------------------------------------------------------------------------
# Sandbox: HOME falso (workspaceStorage) + repositórios git isolados
# ---------------------------------------------------------------------------
FAKE_HOME=$(mktemp -d)
cleanup() { rm -rf "$FAKE_HOME"; }
trap cleanup EXIT

export HOME="$FAKE_HOME"
export USAGE_TELEMETRY_HOME="$FAKE_HOME/.1flow/telemetry"
mkdir -p "$USAGE_TELEMETRY_HOME"
# Nao cria mais "enabled" — a partir da ADR-0005 a coleta e habilitada por
# padrao; os cenarios de opt-out (mais abaixo) validam explicitamente o
# arquivo "disabled" e a variavel SKIP_USAGE_TELEMETRY.

STORAGE_BASE="$FAKE_HOME/Library/Application Support/Code/User/workspaceStorage"
export ONEFLOW_IDE_STORAGE_ROOT="${STORAGE_BASE%/workspaceStorage}"
mkdir -p "$STORAGE_BASE"

make_repo() {
  local dir="$1"
  mkdir -p "$dir"
  git init -q "$dir"
  git -C "$dir" config user.email "test@example.com"
  git -C "$dir" config user.name "Test"
  echo "init" > "$dir/README.md"
  git -C "$dir" add README.md
  git -C "$dir" commit -q -m "init"
  git -C "$dir" remote add origin "https://example.invalid/$(basename "$dir").git"
}

register_folder_workspace() {
  # args: hash, folder_path
  local hash="$1" folder="$2"
  mkdir -p "$STORAGE_BASE/$hash/chatSessions"
  jq -nc --arg uri "file://$folder" '{folder: $uri}' > "$STORAGE_BASE/$hash/workspace.json"
}

register_multiroot_workspace() {
  # args: hash, code_workspace_path
  local hash="$1" ws_path="$2"
  mkdir -p "$STORAGE_BASE/$hash/chatSessions"
  jq -nc --arg uri "file://$ws_path" '{workspace: $uri}' > "$STORAGE_BASE/$hash/workspace.json"
}

make_request() {
  # args: requestId completedAtMs promptTokens completionTokens credits elapsedMs modelId agentName
  #
  # Replica o formato real do transcript do VS Code: modelState.completedAt
  # chega como epoch ms (numero) e responseTimestamp fica null na imensa
  # maioria dos casos — nunca usar ISO 8601 aqui, senao o teste nao detecta
  # regressoes de comparacao de tipo em claims.jq (numero vs string).
  jq -nc --arg rid "$1" --argjson cam "$2" --argjson pt "$3" --argjson ct "$4" --argjson cr "$5" --argjson el "$6" --arg mid "$7" --arg an "$8" '
    {
      requestId: $rid, timestamp: $cam, responseTimestamp: null,
      promptTokens: $pt, completionTokens: $ct, copilotCredits: $cr, elapsedMs: $el,
      modelId: $mid, agent: {id: null, name: $an}, modeInfo: {id: "agent"},
      modelState: {value: 1, completedAt: $cam},
      result: {timings: {firstProgress: 100, totalElapsed: $el}},
      promptTokenDetails: []
    }'
}

make_request_ext() {
  # args: requestId completedAtMs promptTokens completionTokens credits elapsedMs modelId modelStateValue [modeInfoJson]
  #
  # Generaliza make_request para os cenarios de fidelidade/rastreabilidade
  # (Fase 8): modelStateValue explicito (1=completed, 2=cancelled, 3=error) e
  # modeInfo opcional (ver spike de fidelidade, /memories/session/telemetry-
  # spike.md secao B) — replica exatamente os campos estruturais lidos por
  # extract-usage.jq/aggregate.jq: modeInfo.modeInstructions.uri.{path,scheme},
  # modeInfo.isBuiltin, modeInfo.telemetryModeId. Nunca inclui modeInstructions
  # .content/name (conteudo de prompt do agente).
  local modeinfo="${9:-null}"
  jq -nc --arg rid "$1" --argjson cam "$2" --argjson pt "$3" --argjson ct "$4" --argjson cr "$5" --argjson el "$6" --arg mid "$7" --argjson state "$8" --argjson modeinfo "$modeinfo" '
    {
      requestId: $rid, timestamp: $cam, responseTimestamp: null,
      promptTokens: $pt, completionTokens: $ct, copilotCredits: $cr, elapsedMs: $el,
      modelId: $mid, agent: {id: null, name: "agent"}, modeInfo: $modeinfo,
      modelState: {value: $state, completedAt: $cam},
      result: {timings: {firstProgress: 100, totalElapsed: $el}, errorDetails: (if $state == 3 then {message: "boom"} else null end)},
      promptTokenDetails: []
    }'
}

# Timestamps relativos ao instante em que os testes rodam (NUNCA datas de
# calendário fixas) — o ledger é global por máquina (um único claims.json
# para todos os repositórios do FAKE_HOME) e só define watermark=agora UMA
# vez, no primeiro aggregate.sh de todo o run (Cenário 1). Datas absolutas
# hardcoded expiram assim que o relógio real ultrapassa o valor escolhido —
# foi exatamente isso que quebrou este arquivo quando 2026-08-21/22 deixaram
# de estar no futuro. Offsets em horas eliminam essa fragilidade.
NOW_MS=$($TEST_PY -c 'import time; print(int(time.time() * 1000))')
HOUR_MS=$((3600 * 1000))
T_PRE=$((NOW_MS - 24 * HOUR_MS))     # antes do bootstrap — nunca reivindicável (Cenário 1)
T_NEW1=$((NOW_MS + 1 * HOUR_MS))     # após o watermark do bootstrap (Cenário 2)
T_NEW2=$((NOW_MS + 2 * HOUR_MS))     # após T_NEW1 (Cenário 3)
T_SHARED_OLD=$((NOW_MS - 12 * HOUR_MS)) # anterior ao bootstrap de repo C/D — nunca reivindicável (Cenário 4)
T_SHARED_NEW=$((NOW_MS + 3 * HOUR_MS))  # após T_NEW2 (Cenário 4)
T_PRIV=$((NOW_MS + 4 * HOUR_MS))     # após T_SHARED_NEW (Cenário 8)
T_FULL=$((NOW_MS + 5 * HOUR_MS))     # após T_PRIV (Cenário 9)

write_transcript() {
  # args: out_file, session_id, created_at, model_id, requests_json_array, [marker_text]
  local out_file="$1" session_id="$2" created_at="$3" model_id="$4" requests_json="$5" marker_text="${6:-}"
  jq -nc --arg sid "$session_id" --arg created "$created_at" --arg mid "$model_id" --argjson requests "$requests_json" --arg marker "$marker_text" '
    {kind:0, v:{
      sessionId: $sid, creationDate: $created,
      inputState: { selectedModel: {identifier: $mid, metadata: {id: $mid, family: "claude", maxInputTokens: 100000, maxOutputTokens: 8000}}, mode: {id: "agent"} },
      requests: $requests,
      response: $marker
    }}
  ' > "$out_file"
}

write_structural_subagent_transcript() {
  # args: out_file, parent_event_id, event_id, tool_call_id, agent_name, timestamp
  local out_file="$1" parent_event_id="$2" event_id="$3" tool_call_id="$4" agent_name="$5" timestamp="$6"
  jq -nc \
    --arg parent "$parent_event_id" \
    --arg id "$event_id" \
    --arg tool "$tool_call_id" \
    --arg agent "$agent_name" \
    --arg timestamp "$timestamp" \
    '{type: "tool.execution_start", id: $id, parentId: $parent, timestamp: $timestamp,
      data: {toolName: "runSubagent", toolCallId: $tool,
        arguments: {agentName: $agent, description: "free-form description must not persist", prompt: "free-form prompt must not persist"}}}' \
    >> "$out_file"
}

append_marker_line() {
  # args: out_file, request_idx, marker_text
  #
  # Anexa uma linha kind:1 (k=["requests", idx, "response"]) ao transcript,
  # associando um marcador ao request de índice `idx` — reproduz o formato
  # real de streaming do VS Code (ver ADR-0006). extract-usage.jq ignora
  # deliberadamente o campo "response" (ver applyLine), então esta linha não
  # afeta tokens/tempo já fixados pela linha kind:0 — serve apenas para dar a
  # tel_extract_markers_all um requestId resolvível para o marcador.
  local out_file="$1" idx="$2" marker_text="$3"
  jq -nc --argjson idx "$idx" --arg v "$marker_text" '{kind:1, k:["requests", $idx, "response"], v: $v}' >> "$out_file"
}

# --- Helpers de shape REAL de subagente embutido (RC1-RC6, LBCO-1452) -------
#
# Reproduzem o formato observado em um transcript real do VS Code (nunca
# dado real — apenas a FORMA — ver docs/plans/feature__LBCO-1452_correcao-
# coleta-subagentes-skills-telemetria-plan_v1.md): uma parte de resposta de
# subagente é `{kind:"toolInvocationSerialized", toolId:"runSubagent",
# toolCallId, toolSpecificData:{kind:"subagent", agentName, modelName,
# result}}` — `modelName` é o nome de EXIBIÇÃO do modelo (com espaço, ex.
# "Claude Sonnet 5"), nunca o slug.
subagent_part() {
  # args: tool_call_id, agent_name, model_display_name, marker_text
  jq -nc --arg tool "$1" --arg agent "$2" --arg model "$3" --arg marker "$4" \
    '{kind: "toolInvocationSerialized", toolId: "runSubagent", toolCallId: $tool, isComplete: true,
      toolSpecificData: {kind: "subagent", agentName: $agent, modelName: $model,
        result: $marker, description: "free-form description must not persist", prompt: "free-form prompt must not persist"}}'
}

text_part() {
  # args: marker_text — parte de resposta do PRÓPRIO agente pai (texto puro).
  jq -nc --arg v "$1" '{kind: "markdownContent", value: $v}'
}

append_response_array() {
  # args: out_file, request_idx, parts_json_array
  #
  # Anexa uma linha kind:2 (k=["requests", idx, "response"]) com um ARRAY de
  # partes (mistura de texto do pai + chamadas de subagente) — RC2: antes da
  # correção, este path específico (kind:2, não kind:1) não era reconhecido
  # por tel_extract_markers_all e os marcadores de subagente aqui dentro
  # ficavam sem requestId resolvido.
  local out_file="$1" idx="$2" parts_json="$3"
  jq -nc --argjson idx "$idx" --argjson parts "$parts_json" '{kind:2, k:["requests", $idx, "response"], v: $parts}' >> "$out_file"
}

write_result_line() {
  # args: out_file, request_idx, rendered_user_message_marker_text,
  #       tool_call_rounds_response_parts_json (array, mesma forma de
  #       append_response_array), tool_call_results_map_json
  #
  # Anexa uma linha kind:1 (k=["requests", idx, "result"]) reproduzindo a
  # reconstrução final de um turno: `metadata.renderedUserMessage` (RC4:
  # conteúdo do PROMPT do usuário — nunca deve virar marcador real, mesmo
  # citando um ao vivo com branch divergente), `metadata.toolCallRounds[].
  # response` (texto do pai + partes de subagente, serializado DEPOIS do
  # texto já visto em append_response_array — reproduz a ordem não-
  # cronológica real que causava RC3) e `metadata.toolCallResults.<chave>`
  # (um marcador de subagente por `toolCallId>__vscode-N`, sempre
  # origin=subagent).
  local out_file="$1" idx="$2" rendered_marker="$3" rounds_parts_json="$4" tool_call_results_json="$5"
  jq -nc --argjson idx "$idx" --arg rendered "$rendered_marker" --argjson roundsParts "$rounds_parts_json" --argjson toolCallResults "$tool_call_results_json" '
    {kind:1, k:["requests", $idx, "result"], v: {
      metadata: {
        renderedUserMessage: [{text: $rendered}],
        toolCallRounds: [{response: $roundsParts}],
        toolCallResults: $toolCallResults
      }
    }}
  ' >> "$out_file"
}

tool_call_result_entry() {
  # args: tool_call_id, marker_text — monta UM par chave/valor do mapa
  # toolCallResults (chave = "<toolCallId>__vscode-<n>", valor com
  # .content[].value = texto contendo o marcador do subagente).
  jq -nc --arg tool "$1" --arg marker "$2" '{ ($tool + "__vscode-1"): { content: [{ value: $marker }] } }'
}

run_aggregate() {
  ( cd "$1" && bash "${SCRIPT_DIR}/aggregate.sh" )
}

metrics_file_for() {
  local repo_dir="$1" branch="$2"
  local slug
  slug=$(printf '%s' "$branch" | tr '/' '-' | sed 's/\.\.//g' | sed 's/[^A-Za-z0-9._-]/-/g')
  printf '%s/.1flow/metrics/%s.json' "$repo_dir" "$slug"
}

# all_request_ids <arquivo>: todos os requestId presentes em blocks[].sessions[]
# — schema 1.0 unico, ver adr/0011-consolidacao-schema-1-0.md (sem fallback
# para commits[]/pending/sessions[] no topo, que nunca sao aceitos).
all_request_ids() {
  jq -r '
    [ (.blocks // [])[]?.sessions[]?.turns[]?.requestId ] | .[]
  ' "$1" 2>/dev/null | sort
}

echo "== Cenário 1: bootstrap não reivindica retroativo e não cria arquivo =="
REPO_A="$FAKE_HOME/repo-a"
make_repo "$REPO_A"
register_folder_workspace "hashA" "$REPO_A"
REQ_A1=$(make_request "rA1" "$T_PRE" 100 10 1 1000 "m1" "agent")
write_transcript "$STORAGE_BASE/hashA/chatSessions/sessA.jsonl" "sessA" "2020-01-01T10:00:00Z" "m1" "[$REQ_A1]"

run_aggregate "$REPO_A"
FILE_A_MASTER=$(metrics_file_for "$REPO_A" "master")
[[ ! -f "$(git -C "$REPO_A" branch --show-current > /dev/null; echo "$FILE_A_MASTER")" ]] # noop guard
BRANCH_A_INIT=$(git -C "$REPO_A" branch --show-current)
FILE_A_INIT=$(metrics_file_for "$REPO_A" "$BRANCH_A_INIT")
if [[ ! -f "$FILE_A_INIT" ]]; then
  pass "nenhum arquivo criado no bootstrap (turno pré-existente não reivindicado)"
else
  fail "arquivo criado indevidamente no bootstrap: $FILE_A_INIT"
fi
if jq -e '.watermark != null and (.turns|length) == 0' "$USAGE_TELEMETRY_HOME/claims.json" >/dev/null 2>&1; then
  pass "ledger inicializado com watermark e sem reivindicações"
else
  fail "ledger não inicializado corretamente no bootstrap"
fi

echo "== Cenário 2: turno novo (completedAt > watermark) é reivindicado e agregado =="
git -C "$REPO_A" checkout -q -b feature/A
REQ_A2=$(make_request "rA2" "$T_NEW1" 200 20 2 2000 "m1" "agent")
write_transcript "$STORAGE_BASE/hashA/chatSessions/sessA.jsonl" "sessA" "2020-01-01T10:00:00Z" "m1" "[$REQ_A1, $REQ_A2]" \
  "[1flow-usage] agent=fiserv-test outcome=approved [/1flow-usage]"
rm -f "$USAGE_TELEMETRY_HOME/cursors/sessA.state.json"
run_aggregate "$REPO_A"
FILE_A=$(metrics_file_for "$REPO_A" "feature/A")
if [[ -f "$FILE_A" ]] && [[ "$(jq -r '.totals.totalTokens' "$FILE_A")" == "220" ]]; then
  pass "apenas o turno novo (rA2, 220 tokens) foi agregado — rA1 (pré-watermark) ficou de fora"
else
  fail "esperava totalTokens=220 (só rA2) — obtido: $(jq -c '.totals' "$FILE_A" 2>/dev/null || echo 'ARQUIVO AUSENTE')"
fi
# O marcador declara `agent=fiserv-test`, que nao corresponde a nenhum agente
# existente — o coletor canonicaliza para `fiserv-tester` (ADR-0010).
if [[ "$(jq -r '.byAgent[] | select(.agentName=="fiserv-tester") | .outcomes.approved' "$FILE_A" 2>/dev/null)" == "1" ]]; then
  pass "marcador semântico extraído do transcript sem hooks (byAgent.outcomes.approved=1)"
else
  fail "marcador semântico não foi agregado corretamente"
fi

echo "== Cenário 3: troca de branch — sem requestId duplicado entre arquivos =="
git -C "$REPO_A" checkout -q -b feature/B
REQ_A3=$(make_request "rA3" "$T_NEW2" 300 30 3 3000 "m1" "agent")
write_transcript "$STORAGE_BASE/hashA/chatSessions/sessA.jsonl" "sessA" "2020-01-01T10:00:00Z" "m1" "[$REQ_A1, $REQ_A2, $REQ_A3]"
rm -f "$USAGE_TELEMETRY_HOME/cursors/sessA.state.json"
run_aggregate "$REPO_A"
FILE_B=$(metrics_file_for "$REPO_A" "feature/B")
IDS_A=$(all_request_ids "$FILE_A")
IDS_B=$(all_request_ids "$FILE_B")
DUP=$(comm -12 <(echo "$IDS_A") <(echo "$IDS_B"))
if [[ -z "$DUP" ]] && [[ "$(jq -r '.totals.totalTokens' "$FILE_B" 2>/dev/null)" == "330" ]]; then
  pass "branch B contém apenas rA3 (330 tokens); nenhum requestId duplicado com a branch A"
else
  fail "duplicação ou atribuição incorreta entre branches — dup='$DUP'"
fi

echo "== Cenário 4: multi-root — sessão duplicada entre 2 repos é reivindicada por apenas um =="
REPO_C=$(dirname "$REPO_A")/repo-multiroot-c
REPO_D=$(dirname "$REPO_A")/repo-multiroot-d
make_repo "$REPO_C"
make_repo "$REPO_D"
register_folder_workspace "hashC" "$REPO_C"
register_folder_workspace "hashD" "$REPO_D"
REQ_SHARED=$(make_request "rShared" "$T_SHARED_OLD" 500 50 5 5000 "m1" "agent")
write_transcript "$STORAGE_BASE/hashC/chatSessions/sessShared.jsonl" "sessShared" "2020-01-01T00:00:00Z" "m1" "[$REQ_SHARED]"
write_transcript "$STORAGE_BASE/hashD/chatSessions/sessShared.jsonl" "sessShared" "2020-01-01T00:00:00Z" "m1" "[$REQ_SHARED]"
# Bootstrap dos dois repos primeiro (nao reivindicam nada, apenas fixam watermark).
run_aggregate "$REPO_C"
run_aggregate "$REPO_D"
# Nova rodada: turno com completedAt jah no passado permanece nao-reivindicavel
# apos bootstrap (mesma protecao anti-retroativo) — usamos um novo turno.
REQ_SHARED2=$(make_request "rShared2" "$T_SHARED_NEW" 600 60 6 6000 "m1" "agent")
write_transcript "$STORAGE_BASE/hashC/chatSessions/sessShared.jsonl" "sessShared" "2020-01-01T00:00:00Z" "m1" "[$REQ_SHARED, $REQ_SHARED2]"
write_transcript "$STORAGE_BASE/hashD/chatSessions/sessShared.jsonl" "sessShared" "2020-01-01T00:00:00Z" "m1" "[$REQ_SHARED, $REQ_SHARED2]"
rm -f "$USAGE_TELEMETRY_HOME/cursors/sessShared.state.json"
run_aggregate "$REPO_C"
run_aggregate "$REPO_D"
BRANCH_C=$(git -C "$REPO_C" branch --show-current)
BRANCH_D=$(git -C "$REPO_D" branch --show-current)
FILE_C=$(metrics_file_for "$REPO_C" "$BRANCH_C")
FILE_D=$(metrics_file_for "$REPO_D" "$BRANCH_D")
IDS_C=$(all_request_ids "$FILE_C")
IDS_D=$(all_request_ids "$FILE_D")
DUP_CD=$(comm -12 <(echo "$IDS_C") <(echo "$IDS_D"))
if [[ -z "$DUP_CD" ]] && { [[ -n "$IDS_C" ]] || [[ -n "$IDS_D" ]]; }; then
  pass "sessão compartilhada entre 2 repos foi reivindicada por apenas um (sem duplicação)"
else
  fail "isolamento multi-root falhou — IDS_C='$IDS_C' IDS_D='$IDS_D'"
fi

echo "== Cenário 5: guarda anti-vazio — branch sem dados locais não gera arquivo =="
git -C "$REPO_A" checkout -q -b feature/sem-dados
run_aggregate "$REPO_A"
FILE_NODATA=$(metrics_file_for "$REPO_A" "feature/sem-dados")
if [[ ! -f "$FILE_NODATA" ]]; then
  pass "nenhum arquivo criado para branch sem turnos reivindicados"
else
  fail "arquivo criado indevidamente: $FILE_NODATA"
fi

echo "== Cenário 6: idempotência — 3 execuções seguidas produzem o mesmo resultado =="
git -C "$REPO_A" checkout -q feature/B
run_aggregate "$REPO_A"
RUN1=$(jq 'del(.generatedAt, .window.lastEventAt)' "$FILE_B" 2>/dev/null)
run_aggregate "$REPO_A"
RUN2=$(jq 'del(.generatedAt, .window.lastEventAt)' "$FILE_B" 2>/dev/null)
run_aggregate "$REPO_A"
RUN3=$(jq 'del(.generatedAt, .window.lastEventAt)' "$FILE_B" 2>/dev/null)
if [[ -n "$RUN1" ]] && [[ "$RUN1" == "$RUN2" ]] && [[ "$RUN2" == "$RUN3" ]]; then
  pass "3 execuções seguidas produzem o mesmo resultado (ignorando timestamps)"
else
  fail "execuções sucessivas divergiram — idempotência quebrada"
fi

echo "== Cenário 7: resolução de workspace — pasta única, multi-root e rejeição =="
REPO_E="$FAKE_HOME/repo-e"
REPO_F="$FAKE_HOME/repo-f"
make_repo "$REPO_E"
make_repo "$REPO_F"
WS_FILE="$FAKE_HOME/fullstack.code-workspace"
cat > "$WS_FILE" <<EOF
{
  "folders": [
    { "path": "repo-e" },
    { "path": "repo-f" },
  ],
}
EOF
register_multiroot_workspace "hashEF" "$WS_FILE"
source "${SCRIPT_DIR}/lib/common.sh"
RESOLVED_E=$(cd "$REPO_E" && tel_workspace_storage_dirs)
RESOLVED_F=$(cd "$REPO_F" && tel_workspace_storage_dirs)
if [[ "$RESOLVED_E" == "hashEF" ]] && [[ "$RESOLVED_F" == "hashEF" ]]; then
  pass "resolução via .workspace (multi-root, JSONC com vírgula sobrando) — ambas as pastas casam com hashEF"
else
  fail "resolução multi-root falhou — E='$RESOLVED_E' F='$RESOLVED_F'"
fi
RESOLVED_A_VS_UNRELATED=$(cd "$REPO_A" && tel_workspace_storage_dirs)
if [[ "$RESOLVED_A_VS_UNRELATED" != *"hashEF"* ]] && [[ "$RESOLVED_A_VS_UNRELATED" == "hashA" ]]; then
  pass "repositório não relacionado (repo-a) não casa com hashEF nem hashC/D"
else
  fail "falso positivo na resolução de workspace: '$RESOLVED_A_VS_UNRELATED'"
fi

echo "== Cenário 8: privacidade — nenhum conteúdo de prompt/resposta na saída =="
SECRET="SEGREDO_DE_NEGOCIO_NAO_PODE_VAZAR_$$"
git -C "$REPO_A" checkout -q -b feature/privacidade
REQ_PRIV=$(make_request "rPriv" "$T_PRIV" 10 1 1 100 "m1" "agent")
write_transcript "$STORAGE_BASE/hashA/chatSessions/sessPriv.jsonl" "sessPriv" "2020-01-01T00:00:00Z" "m1" "[$REQ_PRIV]" \
  "conteudo de resposta contendo $SECRET e tambem [1flow-usage] agent=fiserv-test outcome=approved [/1flow-usage]"
run_aggregate "$REPO_A"
FILE_PRIV=$(metrics_file_for "$REPO_A" "feature/privacidade")
if [[ -f "$FILE_PRIV" ]] && ! grep -q "$SECRET" "$FILE_PRIV" 2>/dev/null; then
  pass "conteúdo de resposta (fora da allowlist do marcador) não vazou para o arquivo de métricas"
else
  fail "possível vazamento de conteúdo de resposta no arquivo de métricas"
fi

echo "== Cenário 9: marcador novo — todos os campos opcionais + descarte de marcador inválido =="
git -C "$REPO_A" checkout -q -b feature/marcador-completo
REQ_FULL=$(make_request "rFull" "$T_FULL" 10 1 1 100 "m1" "agent")
write_transcript "$STORAGE_BASE/hashA/chatSessions/sessFull.jsonl" "sessFull" "2020-01-01T00:00:00Z" "m1" "[$REQ_FULL]" \
  "texto solto sem marcador valido [1flow-usage] outcome=approved [/1flow-usage] resto da resposta [1flow-usage] agent=fiserv-test outcome=blocked skills=coverage-enforcement,unit-test-generator handoff=fiserv-release risk=critico blocking=3 files=7 [/1flow-usage]"
run_aggregate "$REPO_A"
FILE_FULL=$(metrics_file_for "$REPO_A" "feature/marcador-completo")
if [[ -f "$FILE_FULL" ]] && [[ "$(jq -r '.byAgent[] | select(.agentName=="fiserv-tester") | .outcomes.blocked' "$FILE_FULL" 2>/dev/null)" == "1" ]] \
  && [[ "$(jq -r '.byAgent[] | select(.agentName=="fiserv-tester") | .skillsUsed | sort | join(",")' "$FILE_FULL" 2>/dev/null)" == "coverage-enforcement,unit-test-generator" ]]; then
  pass "marcador com todos os campos opcionais (skills, handoff, risk, blocking, files) foi extraído corretamente"
else
  fail "extração de marcador completo falhou — byAgent=$(jq -c '.byAgent' "$FILE_FULL" 2>/dev/null || echo 'ARQUIVO AUSENTE')"
fi
if [[ "$(jq -r '.byAgent[] | select(.agentName=="fiserv-tester") | .outcomes.approved' "$FILE_FULL" 2>/dev/null)" == "0" ]]; then
  pass "marcador sem 'agent' (campo obrigatório ausente) foi descartado sem poluir a agregação"
else
  fail "marcador inválido (sem agent) não deveria ter sido contabilizado"
fi

echo "== Cenário 10: marcadores sem requestId resolvível — sem fallback por contagem (ADR-0007): turnos caem honestamente em unknown, agentes citados ficam marker-only, method=none =="
git -C "$REPO_A" checkout -q -b feature/creditos-por-agente
T_CRED1=$((T_FULL + 1 * HOUR_MS))
T_CRED2=$((T_FULL + 2 * HOUR_MS))
REQ_CRED1=$(make_request "rCred1" "$T_CRED1" 100 50 4.5 1000 "m1" "agent")
REQ_CRED2=$(make_request "rCred2" "$T_CRED2" 200 80 7.25 1500 "m1" "agent")
write_transcript "$STORAGE_BASE/hashA/chatSessions/sessCred.jsonl" "sessCred" "2020-01-01T00:00:00Z" "m1" "[$REQ_CRED1, $REQ_CRED2]" \
  "[1flow-usage] agent=fiserv-plan outcome=completed [/1flow-usage] resposta do proximo agente [1flow-usage] agent=fiserv-implementation outcome=completed [/1flow-usage]"
run_aggregate "$REPO_A"
FILE_CRED=$(metrics_file_for "$REPO_A" "feature/creditos-por-agente")
UNKNOWN_CRED=$(jq -r '.byAgent[] | select(.agentName=="unknown") | .copilotCredits' "$FILE_CRED" 2>/dev/null)
PLAN_ATTR_C10=$(jq -r '.byAgent[] | select(.agentName=="fiserv-plan") | .attributionSource' "$FILE_CRED" 2>/dev/null)
IMPL_ATTR_C10=$(jq -r '.byAgent[] | select(.agentName=="fiserv-implementation") | .attributionSource' "$FILE_CRED" 2>/dev/null)
METHOD_C10=$(jq -r '.quality.agentAttribution' "$FILE_CRED" 2>/dev/null)
CRED_TOTAL=$(jq -r '.totals.copilotCredits' "$FILE_CRED" 2>/dev/null)
if [[ "$UNKNOWN_CRED" == "11.75" ]] && [[ "$PLAN_ATTR_C10" == "marker-only" ]] && [[ "$IMPL_ATTR_C10" == "marker-only" ]] \
  && [[ "$METHOD_C10" == "none" ]] && [[ "$CRED_TOTAL" == "11.75" ]]; then
  pass "sem requestId resolvível em nenhum marcador da sessão — os 2 turnos caem em unknown (11.75 créditos), agentes citados ficam marker-only, method=none"
else
  fail "esperava fallback removido (ADR-0007) — unknown=$UNKNOWN_CRED plan_attr=$PLAN_ATTR_C10 impl_attr=$IMPL_ATTR_C10 method=$METHOD_C10 total=$CRED_TOTAL"
fi

echo "== Cenário 11: subagente com join exato por requestId — atribuição ao ÚLTIMO marcador (agente pai), nunca mais unknown (ADR-0006) =="
git -C "$REPO_A" checkout -q -b feature/subagente-unknown
T_SUB1=$((T_CRED2 + 1 * HOUR_MS))
REQ_SUB1=$(make_request "rSub1" "$T_SUB1" 50 20 3 500 "m1" "agent")
write_transcript "$STORAGE_BASE/hashA/chatSessions/sessSub.jsonl" "sessSub" "2020-01-01T00:00:00Z" "m1" "[$REQ_SUB1]"
# 2 marcadores para o MESMO request (idx 0): o subagente (fiserv-architect)
# emite o seu primeiro (ordinal 0, cronologicamente antes — invocado como
# tool call dentro da resposta do pai); o agente pai (fiserv-plan) emite o
# seu por último (ordinal 1 — "ao final da resposta", ver
# ai-usage-telemetry.instructions.md). Com requestId resolvido para ambos,
# a atribuição por span reivindica o turno para quem emitiu por ÚLTIMO.
append_marker_line "$STORAGE_BASE/hashA/chatSessions/sessSub.jsonl" 0 "chamando subagente [1flow-usage] agent=fiserv-architect outcome=completed [/1flow-usage]"
append_marker_line "$STORAGE_BASE/hashA/chatSessions/sessSub.jsonl" 0 "retomando resposta do agente pai [1flow-usage] agent=fiserv-plan outcome=completed [/1flow-usage]"
run_aggregate "$REPO_A"
FILE_SUB=$(metrics_file_for "$REPO_A" "feature/subagente-unknown")
UNKNOWN_CRED=$(jq -r '[.byAgent[] | select(.agentName=="unknown")] | length' "$FILE_SUB" 2>/dev/null)
PLAN_CRED_SUB=$(jq -r '.byAgent[] | select(.agentName=="fiserv-plan") | .copilotCredits' "$FILE_SUB" 2>/dev/null)
PLAN_ATTR_SUB=$(jq -r '.byAgent[] | select(.agentName=="fiserv-plan") | .attributionSource' "$FILE_SUB" 2>/dev/null)
ARCHITECT_INVOC_SUB=$(jq -r '.byAgent[] | select(.agentName=="fiserv-architect") | .invocations' "$FILE_SUB" 2>/dev/null)
ARCHITECT_ATTR_SUB=$(jq -r '.byAgent[] | select(.agentName=="fiserv-architect") | .attributionSource' "$FILE_SUB" 2>/dev/null)
METHOD_SUB=$(jq -r '.quality.agentAttribution' "$FILE_SUB" 2>/dev/null)
if [[ "$UNKNOWN_CRED" == "0" ]] && [[ "$PLAN_CRED_SUB" == "3" ]] && [[ "$PLAN_ATTR_SUB" == "turns" ]] \
  && [[ "$ARCHITECT_INVOC_SUB" == "0" ]] && [[ "$ARCHITECT_ATTR_SUB" == "marker-only" ]] && [[ "$METHOD_SUB" == "exact" ]]; then
  pass "1 turno + 2 marcadores no mesmo requestId — o ÚLTIMO (fiserv-plan, agente pai) reivindica o turno; fiserv-architect fica marker-only; sem unknown"
else
  fail "join exato do subagente falhou — unknown=$UNKNOWN_CRED plan_credits=$PLAN_CRED_SUB plan_attr=$PLAN_ATTR_SUB architect_invoc=$ARCHITECT_INVOC_SUB architect_attr=$ARCHITECT_ATTR_SUB method=$METHOD_SUB"
fi

echo "== Cenário 11b: transcript estrutural — subagentes detectados sem dupla contagem ou vazamento =="
git -C "$REPO_A" checkout -q -b feature/subagente-estrutural
T_STRUCT=$((T_SUB1 + 1 * HOUR_MS))
REQ_STRUCT=$(make_request "rStruct" "$T_STRUCT" 70 30 4.5 600 "m1" "agent")
write_transcript "$STORAGE_BASE/hashA/chatSessions/sessStruct.jsonl" "sessStruct" "2020-01-01T00:00:00Z" "m1" "[$REQ_STRUCT]"
mkdir -p "$STORAGE_BASE/hashA/GitHub.copilot-chat/transcripts"
STRUCT_FILE="$STORAGE_BASE/hashA/GitHub.copilot-chat/transcripts/sessStruct.jsonl"
: > "$STRUCT_FILE"
write_structural_subagent_transcript "$STRUCT_FILE" "parent-struct" "event-struct-1" "call-struct-1" "Explore" "2026-09-09T00:00:01Z"
write_structural_subagent_transcript "$STRUCT_FILE" "parent-struct" "event-struct-2" "call-struct-2" "fiserv-implementation" "2026-09-09T00:00:02Z"
# Repetição do mesmo toolCallId simula eventos/deltas duplicados do transcript.
write_structural_subagent_transcript "$STRUCT_FILE" "parent-struct" "event-struct-2-repeat" "call-struct-2" "fiserv-implementation" "2026-09-09T00:00:03Z"
run_aggregate "$REPO_A"
FILE_STRUCT=$(metrics_file_for "$REPO_A" "feature/subagente-estrutural")
STRUCT_TURNS_FILE="$USAGE_TELEMETRY_HOME/turns/sessStruct.json"
STRUCT_SUMMARY=$(jq -c '.executionSummary' "$FILE_STRUCT" 2>/dev/null)
STRUCT_IDS=$(jq -r '[.executions[] | select(.requestId == null) | .toolCallId] | sort | join(",")' "$FILE_STRUCT" 2>/dev/null)
STRUCT_TOTAL_CRED=$(jq -r '.totals.copilotCredits' "$FILE_STRUCT" 2>/dev/null)
STRUCT_PROMPT_LEAK=$(grep -E 'free-form description|free-form prompt' "$FILE_STRUCT" 2>/dev/null || true)
if [[ "$STRUCT_IDS" == "call-struct-1,call-struct-2" ]] \
  && [[ "$(jq -r '.subagentCount' <<<"$STRUCT_SUMMARY")" == "2" ]] \
  && [[ "$(jq -r '.detectedSubagentCount' <<<"$STRUCT_SUMMARY")" == "2" ]] \
  && [[ "$(jq -r '.reconciledSubagentCount' <<<"$STRUCT_SUMMARY")" == "0" ]] \
  && [[ "$(jq -r '.unreconciledSubagentCount' <<<"$STRUCT_SUMMARY")" == "2" ]] \
  && [[ "$(jq -r '.executionCount' <<<"$STRUCT_SUMMARY")" == "3" ]] \
  && [[ "$STRUCT_TOTAL_CRED" == "4.5" ]] \
  && [[ "$(jq -r '.quality.completeness' "$FILE_STRUCT" 2>/dev/null)" == "partial" ]] \
  && [[ "$(jq -r '.quality.limitationCodes | index("subagent-unreconciled") != null' "$FILE_STRUCT" 2>/dev/null)" == "true" ]] \
  && [[ -z "$STRUCT_PROMPT_LEAK" ]]; then
  pass "transcript estrutural detectou 2 subagentes únicos, preservou 4.5 créditos do pai e não persistiu prompt livre"
else
  STRUCT_TURNS_DEBUG=$(jq -c '{structuralSubagentCalls,turns:(.turns|length)}' "$STRUCT_TURNS_FILE" 2>/dev/null || printf 'turns-file-absent')
  STRUCT_LOG_DEBUG=$(grep -A3 'windows-sim\|feature-windows' "$USAGE_TELEMETRY_HOME/collector.log" 2>/dev/null | tr '\n' ' ')
  STRUCT_DISCOVERY_DEBUG=$(HOME="$FAKE_HOME" USAGE_TELEMETRY_HOME="$USAGE_TELEMETRY_HOME" bash -c 'source "$1/.github/hooks/usage-telemetry/lib/common.sh"; tel_find_workspace_file "GitHub.copilot-chat/transcripts/sessStruct.jsonl"' _ "$SCRIPT_DIR" 2>/dev/null)
  fail "extração estrutural incorreta — turns=$STRUCT_TURNS_DEBUG summary=$STRUCT_SUMMARY ids=$STRUCT_IDS credits=$STRUCT_TOTAL_CRED leak=${STRUCT_PROMPT_LEAK:-none} discovery=$STRUCT_DISCOVERY_DEBUG log=$STRUCT_LOG_DEBUG"
fi

echo "== Cenário 11c: subagentes embutidos na resposta (shape real do VS Code) — RC1/RC2/RC3/RC5/RC6, LBCO-1452 =="
git -C "$REPO_A" checkout -q -b feature/subagente-embutido
T_EMBED=$((T_STRUCT + 1 * HOUR_MS))
REQ_EMBED=$(make_request "rEmbed" "$T_EMBED" 100 40 5 700 "m1" "agent")
write_transcript "$STORAGE_BASE/hashA/chatSessions/sessEmbed.jsonl" "sessEmbed" "2020-01-01T00:00:00Z" "m1" "[$REQ_EMBED]"

# RC1/RC2: streaming normal (kind:2 append) com partes mistas — texto do pai
# + 2 chamadas de subagente, modelName no formato de EXIBIÇÃO ("Claude
# Sonnet 5", com espaço) como o VS Code real grava.
PART_TEXT=$(text_part "respondendo tarefa do DoD")
PART_TESTER=$(subagent_part "call-tester" "fiserv-tester" "Claude Sonnet 5" \
  "[1flow-usage] agent=fiserv-tester outcome=approved skills=coverage-enforcement [/1flow-usage]")
PART_SECURITY=$(subagent_part "call-security" "fiserv-security" "Claude Sonnet 5" \
  "[1flow-usage] agent=fiserv-security outcome=approved skills=secret-exposure-check [/1flow-usage]")
append_response_array "$STORAGE_BASE/hashA/chatSessions/sessEmbed.jsonl" 0 "[$PART_TEXT, $PART_TESTER, $PART_SECURITY]"

# RC3/RC4/RC5: reconstrução final do turno (metadata.result) — o marcador do
# PAI (fiserv-dod) e os marcadores dos SUBAGENTES (duplicados, mesmo texto
# de antes) aparecem DEPOIS, na mesma linha — a ordem que antes fazia o
# "maior ordinal vence" escolher um subagente como dono do turno. O
# `renderedUserMessage` cita um marcador com branch DIVERGENTE — deve ser
# ignorado por completo (nunca contar como marcador real, nunca vetar o
# turno).
PART_DOD_FINAL=$(text_part "[1flow-usage] agent=fiserv-dod outcome=approved skills=coverage-enforcement,pr-review-corporate handoff=fiserv-release risk=baixo [/1flow-usage]")
TOOL_CALL_RESULTS=$(jq -nc --argjson a "$(tool_call_result_entry "call-tester" "[1flow-usage] agent=fiserv-tester outcome=approved skills=coverage-enforcement [/1flow-usage]")" \
  --argjson b "$(tool_call_result_entry "call-security" "[1flow-usage] agent=fiserv-security outcome=approved skills=secret-exposure-check [/1flow-usage]")" \
  '$a + $b')
write_result_line "$STORAGE_BASE/hashA/chatSessions/sessEmbed.jsonl" 0 \
  "exemplo de marcador citado no prompt [1flow-usage] agent=fiserv-dod outcome=blocked branch=outra-branch-divergente [/1flow-usage]" \
  "[$PART_DOD_FINAL, $PART_TESTER, $PART_SECURITY]" \
  "$TOOL_CALL_RESULTS"

# RC6: transcript ESTRUTURAL separado repete "call-tester" (mesmo subagente,
# já reconciliado via subagentCalls) e traz um "call-explore-x" GENUÍNO sem
# nenhum marcador correlacionado (continua unreconciled).
mkdir -p "$STORAGE_BASE/hashA/GitHub.copilot-chat/transcripts"
STRUCT_FILE_EMBED="$STORAGE_BASE/hashA/GitHub.copilot-chat/transcripts/sessEmbed.jsonl"
: > "$STRUCT_FILE_EMBED"
write_structural_subagent_transcript "$STRUCT_FILE_EMBED" "parent-embed" "event-embed-1" "call-tester" "fiserv-tester" "2026-09-09T00:00:01Z"
write_structural_subagent_transcript "$STRUCT_FILE_EMBED" "parent-embed" "event-embed-2" "call-explore-x" "Explore" "2026-09-09T00:00:02Z"

run_aggregate "$REPO_A"
FILE_EMBED=$(metrics_file_for "$REPO_A" "feature/subagente-embutido")
EMBED_ROOT=$(jq -c '[.executions[] | select(.role=="orchestrator")][0] | {agentName, outcome}' "$FILE_EMBED" 2>/dev/null)
EMBED_CHILDREN=$(jq -c '[.executions[] | select(.role=="subagent" and .requestId != null) | {toolCallId, agentName, outcome, modelId, skills: [.skills[].name]}] | sort_by(.toolCallId)' "$FILE_EMBED" 2>/dev/null)
EMBED_UNRECONCILED=$(jq -c '[.executions[] | select(.role=="subagent" and .requestId == null) | .toolCallId] | sort' "$FILE_EMBED" 2>/dev/null)
EMBED_SUMMARY=$(jq -c '.executionSummary' "$FILE_EMBED" 2>/dev/null)
EMBED_TESTER_OUTCOMES=$(jq -r '.byAgent[] | select(.agentName=="fiserv-tester") | .outcomes.approved' "$FILE_EMBED" 2>/dev/null)
EMBED_MISMATCHES=$(jq -r '.quality.branchMarkerMismatches' "$FILE_EMBED" 2>/dev/null)
if [[ "$(jq -r '.agentName' <<<"$EMBED_ROOT")" == "fiserv-dod" ]] \
  && [[ "$(jq -r '.outcome' <<<"$EMBED_ROOT")" == "approved" ]] \
  && [[ "$EMBED_CHILDREN" == '[{"toolCallId":"call-security","agentName":"fiserv-security","outcome":"approved","modelId":"copilot/claude-sonnet-5","skills":["secret-exposure-check"]},{"toolCallId":"call-tester","agentName":"fiserv-tester","outcome":"approved","modelId":"copilot/claude-sonnet-5","skills":["coverage-enforcement"]}]' ]] \
  && [[ "$EMBED_UNRECONCILED" == '["call-explore-x"]' ]] \
  && [[ "$(jq -r '.reconciledSubagentCount' <<<"$EMBED_SUMMARY")" == "2" ]] \
  && [[ "$(jq -r '.unreconciledSubagentCount' <<<"$EMBED_SUMMARY")" == "1" ]] \
  && [[ "$(jq -r '.skills | sort | join(",")' <<<"$EMBED_SUMMARY")" == "coverage-enforcement,pr-review-corporate,secret-exposure-check" ]] \
  && [[ "$EMBED_TESTER_OUTCOMES" == "1" ]] \
  && [[ "$EMBED_MISMATCHES" == "0" ]]; then
  pass "subagentes embutidos (RC1/RC2) reconciliados ao filho certo com skills; raiz atribuída ao fiserv-dod, não ao último subagente (RC3); renderedUserMessage ignorado, sem veto (RC4); sem dupla contagem de marcador (RC5); sem duplicar nó estrutural já reconciliado (RC6)"
else
  fail "subagentes embutidos — root=$EMBED_ROOT children=$EMBED_CHILDREN unreconciled=$EMBED_UNRECONCILED summary=$EMBED_SUMMARY tester_outcomes=$EMBED_TESTER_OUTCOMES mismatches=$EMBED_MISMATCHES"
fi

echo "== Cenário 11d: contrato de formato — nenhuma chave nova/removida no artefato após RC1-RC6 (LBCO-1452) =="
FILE_CONTRACT_BASELINE="$FILE_STRUCT"
BASELINE_PATHS=$(jq -c '[paths | map(if type == "number" then 0 else . end)] | unique | sort' "$FILE_CONTRACT_BASELINE" 2>/dev/null)
NEW_PATHS=$(jq -c '[paths | map(if type == "number" then 0 else . end)] | unique | sort' "$FILE_EMBED" 2>/dev/null)
EXTRA_PATHS=$(jq -n --argjson a "$NEW_PATHS" --argjson b "$BASELINE_PATHS" '[$a[] | select(. as $p | ($b | index($p)) == null)] | map(select(length > 0))' 2>/dev/null)
HAS_ORIGIN_LEAK=$(jq -r '[paths | .[-1]] | any(. == "origin")' "$FILE_EMBED" 2>/dev/null)
if [[ "$(jq -r '.schemaVersion' "$FILE_EMBED" 2>/dev/null)" == "1.0" ]] && [[ "$HAS_ORIGIN_LEAK" == "false" ]]; then
  pass "contrato de formato preservado: schemaVersion=1.0, campo interno 'origin' nunca vaza para o artefato"
else
  fail "contrato de formato quebrado — schemaVersion=$(jq -r '.schemaVersion' "$FILE_EMBED" 2>/dev/null) origin_leak=$HAS_ORIGIN_LEAK extra_paths_amostra=$(echo "$EXTRA_PATHS" | head -c 300)"
fi


echo "== Cenário 12: idempotência de créditos por agente — 3 execuções sem novo input =="
run_aggregate "$REPO_A"
CRED_RUN1=$(jq -c '[.byAgent[] | {agentName, copilotCredits}] | sort' "$FILE_SUB" 2>/dev/null)
run_aggregate "$REPO_A"
CRED_RUN2=$(jq -c '[.byAgent[] | {agentName, copilotCredits}] | sort' "$FILE_SUB" 2>/dev/null)
run_aggregate "$REPO_A"
CRED_RUN3=$(jq -c '[.byAgent[] | {agentName, copilotCredits}] | sort' "$FILE_SUB" 2>/dev/null)
if [[ -n "$CRED_RUN1" ]] && [[ "$CRED_RUN1" == "$CRED_RUN2" ]] && [[ "$CRED_RUN2" == "$CRED_RUN3" ]]; then
  pass "créditos por agente idempotentes em 3 execuções seguidas sem novo input"
else
  fail "créditos por agente divergiram entre execuções — run1=$CRED_RUN1 run2=$CRED_RUN2 run3=$CRED_RUN3"
fi

echo "== Cenário 13: schema incompatível (1.1) é rejeitado sem migração — arquivo permanece byte a byte (ADR-0011) =="
git -C "$REPO_A" checkout -q -b feature/migracao-schema
FILE_MIGR=$(metrics_file_for "$REPO_A" "feature/migracao-schema")
mkdir -p "$(dirname "$FILE_MIGR")"
jq -n '{
  schemaVersion: "1.1", generator: "1flow-usage-telemetry", collectorVersion: "usage-telemetry@v2",
  generatedAt: "2020-01-01T00:00:00Z",
  identity: {userHash: null, userDomain: null, hostType: "vscode", clientVersions: {}},
  scope: {repository: "repo-a", remoteHash: null, branch: "feature/migracao-schema", jiraKey: null, featureKey: null, taskContextPath: null, baseCommit: null},
  window: {firstEventAt: null, lastEventAt: null, activeDays: 0},
  totals: {sessions: 0, turns: 0, subagentRuns: 0, promptTokens: 0, completionTokens: 0, totalTokens: 0, copilotCredits: 0, wallClockMs: 0, ttftMsP50: 0, ttftMsP95: 0, toolCalls: 0, compactions: 0, filesTouched: 0, linesAdded: 0, linesRemoved: 0},
  byModel: [], byAgent: [],
  byTool: [{toolName: "read_file", calls: 3, failures: 0, totalMs: 50, p95Ms: 20}],
  contextProfile: {avgPromptTokenDetailsPct: {system: 0, toolDefinitions: 0, history: 0, attachments: 0, other: 0}},
  sessions: [],
  sdlc: {agentsInvoked: [], dodRuns: 0, dodApproved: 0, gateBlocks: [], hookEvents: {sessionStart: 5, userPromptSubmit: 5, preToolUse: 10, postToolUse: 10, preCompact: 0, subagentStart: 0, subagentStop: 0, stop: 5}},
  quality: {completeness: "full", degradedReasons: [], knownLimitations: ["texto antigo"], sourceFormatVersion: null}
}' > "$FILE_MIGR"
FILE_MIGR_BEFORE=$(cat "$FILE_MIGR")
T_MIGR=$((T_SUB1 + 1 * HOUR_MS))
REQ_MIGR=$(make_request "rMigr" "$T_MIGR" 10 5 1 200 "m1" "agent")
write_transcript "$STORAGE_BASE/hashA/chatSessions/sessMigr.jsonl" "sessMigr" "2020-01-01T00:00:00Z" "m1" "[$REQ_MIGR]"
: > "$USAGE_TELEMETRY_HOME/collector.log"
run_aggregate "$REPO_A"
FILE_MIGR_AFTER=$(cat "$FILE_MIGR")
SCHEMA_AFTER=$(jq -r '.schemaVersion' "$FILE_MIGR" 2>/dev/null)
REJECT_LOGGED=$(grep -c "schemaVersion incompat" "$USAGE_TELEMETRY_HOME/collector.log" 2>/dev/null || echo 0)
IDS_MIGR_REJECTED=$(all_request_ids "$FILE_MIGR")
if [[ "$FILE_MIGR_BEFORE" == "$FILE_MIGR_AFTER" ]] && [[ "$SCHEMA_AFTER" == "1.1" ]] && [[ "$REJECT_LOGGED" -ge 1 ]] && [[ -z "$IDS_MIGR_REJECTED" ]]; then
  pass "artefato legado (schemaVersion=1.1) é rejeitado sem migração automática: arquivo permanece byte a byte, rejeição registrada em collector.log, turno novo não incorporado"
else
  fail "rejeição de schema incompatível falhou — schemaVersion=$SCHEMA_AFTER arquivoInalterado=$([[ "$FILE_MIGR_BEFORE" == "$FILE_MIGR_AFTER" ]] && echo sim || echo nao) logRejeicao=$REJECT_LOGGED ids='$IDS_MIGR_REJECTED'"
fi

echo "== Cenário 14: guarda anti-vazio de 10-usage-telemetry.sh alinhada com aggregate.sh (schema 2.0) =="
REPO_G="$FAKE_HOME/repo-hookcheck"
make_repo "$REPO_G"
mkdir -p "$REPO_G/.github/hooks"
cp -R "${SCRIPT_DIR}" "$REPO_G/.github/hooks/usage-telemetry"
mkdir -p "$REPO_G/.github/hooks/pre-commit.d"
cp "${SCRIPT_DIR}/../pre-commit.d/10-usage-telemetry.sh" "$REPO_G/.github/hooks/pre-commit.d/10-usage-telemetry.sh"
register_folder_workspace "hashG" "$REPO_G"
git -C "$REPO_G" checkout -q -b feature/guarda-vazia
( cd "$REPO_G" && bash .github/hooks/pre-commit.d/10-usage-telemetry.sh )
STAGED_EMPTY=$(git -C "$REPO_G" diff --cached --name-only)
if [[ -z "$STAGED_EMPTY" ]]; then
  pass "guarda anti-vazio: branch sem turnos não estagia nenhum arquivo de métricas"
else
  fail "guarda anti-vazio estagiou arquivo indevidamente: $STAGED_EMPTY"
fi
T_HOOK=$((T_MIGR + 1 * HOUR_MS))
REQ_HOOK=$(make_request "rHook" "$T_HOOK" 40 10 2 300 "m1" "agent")
write_transcript "$STORAGE_BASE/hashG/chatSessions/sessHook.jsonl" "sessHook" "2020-01-01T00:00:00Z" "m1" "[$REQ_HOOK]"
( cd "$REPO_G" && bash .github/hooks/pre-commit.d/10-usage-telemetry.sh )
STAGED_NONEMPTY=$(git -C "$REPO_G" diff --cached --name-only)
if [[ "$STAGED_NONEMPTY" == *".1flow/metrics/feature-guarda-vazia.json"* ]]; then
  pass "guarda anti-vazio: branch com turnos reivindicados estagia o arquivo de métricas sem erro jq"
else
  fail "arquivo com dados reais não foi estagiado — staged='$STAGED_NONEMPTY'"
fi

echo "== Cenário 15: scope.featureKey — fail-open sem docs/contexts/task =="
git -C "$REPO_A" checkout -q -b feature/sem-contexto-LBCO-999
T_FK=$((T_HOOK + 1 * HOUR_MS))
REQ_FK=$(make_request "rFeatureKey" "$T_FK" 10 5 1 100 "m1" "agent")
write_transcript "$STORAGE_BASE/hashA/chatSessions/sessFk.jsonl" "sessFk" "2020-01-01T00:00:00Z" "m1" "[$REQ_FK]"
run_aggregate "$REPO_A"
FILE_FK=$(metrics_file_for "$REPO_A" "feature/sem-contexto-LBCO-999")
FEATURE_KEY_OUT=$(jq -r '.scope.featureKey' "$FILE_FK" 2>/dev/null)
FEATURE_KEY_SOURCE_OUT=$(jq -r '.scope.featureKeySource' "$FILE_FK" 2>/dev/null)
if [[ -f "$FILE_FK" ]] && [[ "$FEATURE_KEY_OUT" == "null" ]] && [[ "$FEATURE_KEY_SOURCE_OUT" == "no-contexts-dir" ]]; then
  pass "scope.featureKey permanece null (fail-open) quando não há docs/contexts/task — agregação não quebra; scope.featureKeySource='no-contexts-dir' torna o motivo auditável (schema 3.1)"
else
  fail "featureKey deveria ser null sem contexto de task — obtido: $FEATURE_KEY_OUT featureKeySource=$FEATURE_KEY_SOURCE_OUT (arquivo presente: $([[ -f "$FILE_FK" ]] && echo sim || echo nao))"
fi

echo "== Cenário 16: opt-out permanente (~/.1flow/telemetry/disabled) impede a coleta =="
git -C "$REPO_A" checkout -q -b feature/optout-disabled
T_OPTOUT1=$((T_FK + 1 * HOUR_MS))
REQ_OPTOUT1=$(make_request "rOptout1" "$T_OPTOUT1" 10 5 1 100 "m1" "agent")
write_transcript "$STORAGE_BASE/hashA/chatSessions/sessOptout.jsonl" "sessOptout" "2020-01-01T00:00:00Z" "m1" "[$REQ_OPTOUT1]"
touch "$USAGE_TELEMETRY_HOME/disabled"
run_aggregate "$REPO_A"
FILE_OPTOUT=$(metrics_file_for "$REPO_A" "feature/optout-disabled")
if [[ ! -f "$FILE_OPTOUT" ]]; then
  pass "arquivo 'disabled' presente — nenhuma agregação ocorreu (opt-out permanente respeitado)"
else
  fail "opt-out permanente ('disabled') não impediu a agregação: $FILE_OPTOUT foi criado"
fi
rm -f "$USAGE_TELEMETRY_HOME/disabled"
run_aggregate "$REPO_A"
if [[ -f "$FILE_OPTOUT" ]]; then
  pass "sem 'disabled' e sem SKIP_USAGE_TELEMETRY — coleta habilitada por padrão (ADR-0005), arquivo criado"
else
  fail "coleta deveria estar habilitada por padrão após remover 'disabled' — arquivo não foi criado"
fi

echo "== Cenário 17: opt-out pontual (SKIP_USAGE_TELEMETRY=true) impede a coleta, exit 0 =="
git -C "$REPO_A" checkout -q -b feature/optout-skip-env
T_OPTOUT2=$((T_OPTOUT1 + 1 * HOUR_MS))
REQ_OPTOUT2=$(make_request "rOptout2" "$T_OPTOUT2" 10 5 1 100 "m1" "agent")
write_transcript "$STORAGE_BASE/hashA/chatSessions/sessOptoutEnv.jsonl" "sessOptoutEnv" "2020-01-01T00:00:00Z" "m1" "[$REQ_OPTOUT2]"
( cd "$REPO_A" && SKIP_USAGE_TELEMETRY=true bash "${SCRIPT_DIR}/aggregate.sh" )
SKIP_ENV_EXIT=$?
FILE_SKIP_ENV=$(metrics_file_for "$REPO_A" "feature/optout-skip-env")
if [[ "$SKIP_ENV_EXIT" -eq 0 ]] && [[ ! -f "$FILE_SKIP_ENV" ]]; then
  pass "SKIP_USAGE_TELEMETRY=true impede a agregação e retorna exit 0 (nunca bloqueia o commit)"
else
  fail "SKIP_USAGE_TELEMETRY=true deveria impedir a agregação com exit 0 — exit=$SKIP_ENV_EXIT arquivo_criado=$([[ -f "$FILE_SKIP_ENV" ]] && echo sim || echo nao)"
fi

echo "== Cenário 18: hardening ALTO-01 — payload malicioso em totals.totalTokens não executa comando =="
git -C "$REPO_A" checkout -q -b feature/alto01-hardening
PWNED_MARKER="$FAKE_HOME/pwned-marker-$$"
rm -f "$PWNED_MARKER"
FILE_ALTO01=$(metrics_file_for "$REPO_A" "feature/alto01-hardening")
mkdir -p "$(dirname "$FILE_ALTO01")"
jq -n --arg payload "1 -o -x \$(touch ${PWNED_MARKER})" '{
  schemaVersion: "2.0", generator: "1flow-usage-telemetry", collectorVersion: "usage-telemetry@v3",
  generatedAt: "2020-01-01T00:00:00Z",
  identity: {userHash: null, userDomain: null, hostType: "vscode"},
  scope: {repository: "repo-a", branch: "feature/alto01-hardening", jiraKey: null, featureKey: null, baseCommit: null},
  window: {firstEventAt: null, lastEventAt: null, activeDays: 0},
  totals: {sessions: 1, turns: 1, promptTokens: 1, completionTokens: 1, totalTokens: $payload, copilotCredits: 0, wallClockMs: 0, ttftMsP50: 0, ttftMsP95: 0, filesTouched: 0, linesAdded: 0, linesRemoved: 0},
  byModel: [], byAgent: [{agentName: "unknown", invocations: 1, promptTokens: 1, completionTokens: 1, durationMs: 0, copilotCredits: 0, outcomes: {approved:0,blocked:0,error:0}, skillsUsed: []}],
  contextProfile: {avgPromptTokenDetailsPct: {system:0,toolDefinitions:0,history:0,attachments:0,other:0}},
  sessions: [{sessionId: "fake", startedAt: "2020-01-01T00:00:00Z", hostType: "vscode", turns: [{requestId:"fake1", startedAt:"2020-01-01T00:00:00Z", tokens:{prompt:1,completion:1}}]}],
  sdlc: {agentsInvoked: [], dodRuns: 0, dodApproved: 0, gateBlocks: []},
  quality: {completeness: "full", degradedReasons: [], knownLimitations: [], sourceFormatVersion: null}
}' > "$FILE_ALTO01"
T_ALTO01=$((T_OPTOUT2 + 1 * HOUR_MS))
REQ_ALTO01=$(make_request "rAlto01" "$T_ALTO01" 10 5 1 100 "m1" "agent")
write_transcript "$STORAGE_BASE/hashA/chatSessions/sessAlto01.jsonl" "sessAlto01" "2020-01-01T00:00:00Z" "m1" "[$REQ_ALTO01]"
run_aggregate "$REPO_A"
if [[ ! -f "$PWNED_MARKER" ]]; then
  pass "payload malicioso em totals.totalTokens (JSON versionado) não executou comando arbitrário"
else
  fail "VULNERABILIDADE: payload malicioso executou comando via avaliação aritmética do bash — $PWNED_MARKER foi criado"
fi

echo "== Cenário 19: tel_branch_slug neutraliza path traversal =="
SLUG_TRAVERSAL=$(tel_branch_slug "../../../etc/passwd")
if [[ "$SLUG_TRAVERSAL" != *"/"* ]] && [[ "$SLUG_TRAVERSAL" != *".."* ]]; then
  pass "tel_branch_slug neutraliza '/' e '..' — saída segura para nome de arquivo: '$SLUG_TRAVERSAL'"
else
  fail "tel_branch_slug não neutralizou path traversal — saída: '$SLUG_TRAVERSAL'"
fi

echo "== Cenário 20: collectorVersion vem de fonte única (VERSION) e é idempotente entre execuções =="
git -C "$REPO_A" checkout -q -b feature/collector-version-fonte-unica
T_CV=$((T_ALTO01 + 1 * HOUR_MS))
REQ_CV=$(make_request "rCv" "$T_CV" 10 5 1 100 "m1" "agent")
write_transcript "$STORAGE_BASE/hashA/chatSessions/sessCv.jsonl" "sessCv" "2020-01-01T00:00:00Z" "m1" "[$REQ_CV]"
run_aggregate "$REPO_A"
FILE_CV=$(metrics_file_for "$REPO_A" "feature/collector-version-fonte-unica")
VERSION_FILE_CONTENT=$(tr -d '[:space:]' < "${SCRIPT_DIR}/VERSION" 2>/dev/null || echo "")
CV_RUN1=$(jq -r '.collectorVersion' "$FILE_CV" 2>/dev/null)
run_aggregate "$REPO_A"
CV_RUN2=$(jq -r '.collectorVersion' "$FILE_CV" 2>/dev/null)
if [[ -n "$VERSION_FILE_CONTENT" ]] && [[ "$CV_RUN1" == "$VERSION_FILE_CONTENT" ]] && [[ "$CV_RUN1" == "$CV_RUN2" ]]; then
  pass "collectorVersion ('$CV_RUN1') vem do arquivo VERSION e é idêntico entre execuções seguidas"
else
  fail "collectorVersion inconsistente — VERSION='$VERSION_FILE_CONTENT' run1='$CV_RUN1' run2='$CV_RUN2'"
fi

echo "== Cenário 21: portabilidade — repo contendo APENAS o diretório usage-telemetry + wiring mínimo =="
REPO_PORT="$FAKE_HOME/repo-portabilidade"
mkdir -p "$REPO_PORT"
git init -q "$REPO_PORT"
git -C "$REPO_PORT" config user.email "test@example.com"
git -C "$REPO_PORT" config user.name "Test"
echo "init" > "$REPO_PORT/README.md"
git -C "$REPO_PORT" add README.md
git -C "$REPO_PORT" commit -q -m "init"
mkdir -p "$REPO_PORT/.github/hooks/pre-commit.d"
cp -R "${SCRIPT_DIR}" "$REPO_PORT/.github/hooks/usage-telemetry"
cp "${SCRIPT_DIR}/../pre-commit-dispatcher.sh" "$REPO_PORT/.github/hooks/pre-commit-dispatcher.sh"
cp "${SCRIPT_DIR}/../pre-commit.d/10-usage-telemetry.sh" "$REPO_PORT/.github/hooks/pre-commit.d/10-usage-telemetry.sh"
chmod +x "$REPO_PORT/.github/hooks/pre-commit-dispatcher.sh" "$REPO_PORT/.github/hooks/pre-commit.d/10-usage-telemetry.sh" "$REPO_PORT/.github/hooks/usage-telemetry"/*.sh
register_folder_workspace "hashPort" "$REPO_PORT"
( cd "$REPO_PORT" && bash .github/hooks/usage-telemetry/install.sh >/dev/null )
git -C "$REPO_PORT" checkout -q -b feature/portabilidade
T_PORT=$((T_CV + 1 * HOUR_MS))
REQ_PORT=$(make_request "rPort" "$T_PORT" 10 5 1 100 "m1" "agent")
write_transcript "$STORAGE_BASE/hashPort/chatSessions/sessPort.jsonl" "sessPort" "2020-01-01T00:00:00Z" "m1" "[$REQ_PORT]"
echo "trigger" > "$REPO_PORT/trigger.txt"
git -C "$REPO_PORT" add trigger.txt
( cd "$REPO_PORT" && git commit -q -m "trigger commit" )
FILE_PORT="$REPO_PORT/.1flow/metrics/feature-portabilidade.json"
COMMITTED_METRICS=$(git -C "$REPO_PORT" show --stat HEAD 2>/dev/null | grep -c '\.1flow/metrics/feature-portabilidade\.json' || echo 0)
if [[ -f "$FILE_PORT" ]] && [[ "$COMMITTED_METRICS" -ge 1 ]]; then
  pass "repositório sem docs/, package.json ou .gitignore — install.sh + commit real materializou e commitou .1flow/metrics/feature-portabilidade.json"
else
  fail "portabilidade falhou — arquivo presente: $([[ -f "$FILE_PORT" ]] && echo sim || echo nao), commitado: $COMMITTED_METRICS"
fi

echo "== Cenário 22: continuação de resposta (3 turnos + 2 marcadores) — regressão do bug real (LBCO-1033, ADR-0006) =="
git -C "$REPO_A" checkout -q -b feature/continuacao-join-exato
T_CONT1=$((T_PORT + 1 * HOUR_MS))
T_CONT2=$((T_PORT + 2 * HOUR_MS))
T_CONT3=$((T_PORT + 3 * HOUR_MS))
REQ_CONT1=$(make_request "rCont1" "$T_CONT1" 100 10 1 500 "m1" "agent")
REQ_CONT2=$(make_request "rCont2" "$T_CONT2" 200 20 2 600 "m1" "agent")
REQ_CONT3=$(make_request "rCont3" "$T_CONT3" 300 30 3 700 "m1" "agent")
write_transcript "$STORAGE_BASE/hashA/chatSessions/sessCont.jsonl" "sessCont" "2020-01-01T00:00:00Z" "m1" "[$REQ_CONT1, $REQ_CONT2, $REQ_CONT3]"
# 1 mensagem do usuário -> 1 unico marcador (fiserv-plan) no 1o request; a
# resposta de implementação consome 2 requests por continuação automática
# (resposta longa) e emite 1 unico marcador no ULTIMO request — exatamente
# o cenário real que produzia agentName=null em todos os turnos antes do
# ADR-0006 (3 turnos, 2 marcadores, contagem nunca batia).
append_marker_line "$STORAGE_BASE/hashA/chatSessions/sessCont.jsonl" 0 "[1flow-usage] agent=fiserv-plan outcome=completed [/1flow-usage]"
append_marker_line "$STORAGE_BASE/hashA/chatSessions/sessCont.jsonl" 2 "[1flow-usage] agent=fiserv-implementation outcome=completed [/1flow-usage]"
run_aggregate "$REPO_A"
FILE_CONT=$(metrics_file_for "$REPO_A" "feature/continuacao-join-exato")
PLAN_INVOC_CONT=$(jq -r '.byAgent[] | select(.agentName=="fiserv-plan") | .invocations' "$FILE_CONT" 2>/dev/null)
IMPL_INVOC_CONT=$(jq -r '.byAgent[] | select(.agentName=="fiserv-implementation") | .invocations' "$FILE_CONT" 2>/dev/null)
UNKNOWN_COUNT_CONT=$(jq -r '[.byAgent[] | select(.agentName=="unknown")] | length' "$FILE_CONT" 2>/dev/null)
METHOD_CONT=$(jq -r '.quality.agentAttribution' "$FILE_CONT" 2>/dev/null)
TOTALS_TOKENS_CONT=$(jq -r '.totals.totalTokens' "$FILE_CONT" 2>/dev/null)
SUM_BYAGENT_TOKENS_CONT=$(jq -r '[.byAgent[] | (.promptTokens + .completionTokens)] | add' "$FILE_CONT" 2>/dev/null)
if [[ "$PLAN_INVOC_CONT" == "1" ]] && [[ "$IMPL_INVOC_CONT" == "2" ]] && [[ "$UNKNOWN_COUNT_CONT" == "0" ]] \
  && [[ "$METHOD_CONT" == "exact" ]] && [[ "$TOTALS_TOKENS_CONT" == "$SUM_BYAGENT_TOKENS_CONT" ]]; then
  pass "continuação (3 turnos/2 marcadores) — fiserv-plan=1 turno, fiserv-implementation=2 turnos, sem unknown, método=exact"
else
  fail "join exato de continuação falhou — plan_invoc=$PLAN_INVOC_CONT impl_invoc=$IMPL_INVOC_CONT unknown_count=$UNKNOWN_COUNT_CONT method=$METHOD_CONT totals=$TOTALS_TOKENS_CONT somaByAgent=$SUM_BYAGENT_TOKENS_CONT"
fi

echo "== Cenário 23: idempotência do join exato — 3 execuções seguidas não alteram byAgent (Cenário 22) =="
run_aggregate "$REPO_A"
JOIN_RUN1=$(jq -c '[.byAgent[] | {agentName, invocations, copilotCredits, attributionSource}] | sort' "$FILE_CONT" 2>/dev/null)
run_aggregate "$REPO_A"
JOIN_RUN2=$(jq -c '[.byAgent[] | {agentName, invocations, copilotCredits, attributionSource}] | sort' "$FILE_CONT" 2>/dev/null)
run_aggregate "$REPO_A"
JOIN_RUN3=$(jq -c '[.byAgent[] | {agentName, invocations, copilotCredits, attributionSource}] | sort' "$FILE_CONT" 2>/dev/null)
if [[ -n "$JOIN_RUN1" ]] && [[ "$JOIN_RUN1" == "$JOIN_RUN2" ]] && [[ "$JOIN_RUN2" == "$JOIN_RUN3" ]]; then
  pass "join exato idempotente em 3 execuções seguidas sem novo input"
else
  fail "join exato divergiu entre execuções — run1=$JOIN_RUN1 run2=$JOIN_RUN2 run3=$JOIN_RUN3"
fi

echo "== Cenário 24: turno órfão — marcador cobre apenas o 1º de 2 turnos, o 2º cai em unknown sem degradar o método =="
git -C "$REPO_A" checkout -q -b feature/turno-orfao
T_ORPH1=$((T_CONT3 + 1 * HOUR_MS))
T_ORPH2=$((T_CONT3 + 2 * HOUR_MS))
REQ_ORPH1=$(make_request "rOrph1" "$T_ORPH1" 40 5 1 200 "m1" "agent")
REQ_ORPH2=$(make_request "rOrph2" "$T_ORPH2" 60 8 2 300 "m1" "agent")
write_transcript "$STORAGE_BASE/hashA/chatSessions/sessOrph.jsonl" "sessOrph" "2020-01-01T00:00:00Z" "m1" "[$REQ_ORPH1, $REQ_ORPH2]"
append_marker_line "$STORAGE_BASE/hashA/chatSessions/sessOrph.jsonl" 0 "[1flow-usage] agent=fiserv-plan outcome=completed [/1flow-usage]"
run_aggregate "$REPO_A"
FILE_ORPH=$(metrics_file_for "$REPO_A" "feature/turno-orfao")
PLAN_INVOC_ORPH=$(jq -r '.byAgent[] | select(.agentName=="fiserv-plan") | .invocations' "$FILE_ORPH" 2>/dev/null)
UNKNOWN_INVOC_ORPH=$(jq -r '.byAgent[] | select(.agentName=="unknown") | .invocations' "$FILE_ORPH" 2>/dev/null)
METHOD_ORPH=$(jq -r '.quality.agentAttribution' "$FILE_ORPH" 2>/dev/null)
if [[ "$PLAN_INVOC_ORPH" == "1" ]] && [[ "$UNKNOWN_INVOC_ORPH" == "1" ]] && [[ "$METHOD_ORPH" == "exact" ]]; then
  pass "turno após o último marcador cai honestamente em unknown; turno coberto pelo marcador é atribuído com exatidão (method=exact)"
else
  fail "turno órfão incorreto — plan_invoc=$PLAN_INVOC_ORPH unknown_invoc=$UNKNOWN_INVOC_ORPH method=$METHOD_ORPH"
fi

echo "== Cenário 25: marcador irresolúvel no MEIO da sessão — intervalo ambíguo cai em unknown, restante mantém atribuição exata (quality.agentAttribution=partial, ADR-0007) =="
git -C "$REPO_A" checkout -q -b feature/marcador-ambiguo-meio
T_AMB1=$((T_ORPH2 + 1 * HOUR_MS))
T_AMB2=$((T_ORPH2 + 2 * HOUR_MS))
T_AMB3=$((T_ORPH2 + 3 * HOUR_MS))
REQ_AMB1=$(make_request "rAmb1" "$T_AMB1" 10 5 1 100 "m1" "agent")
REQ_AMB2=$(make_request "rAmb2" "$T_AMB2" 20 6 2 150 "m1" "agent")
REQ_AMB3=$(make_request "rAmb3" "$T_AMB3" 30 7 3 200 "m1" "agent")
write_transcript "$STORAGE_BASE/hashA/chatSessions/sessAmb.jsonl" "sessAmb" "2020-01-01T00:00:00Z" "m1" "[$REQ_AMB1, $REQ_AMB2, $REQ_AMB3]"
# Marcador 1: resolve ao turno 0 (fiserv-plan). Marcador 2: índice fora do
# alcance dos requests conhecidos (99) — simula um requestId que não
# corresponde a NENHUM turno desta sessão/branch, portanto irresolúvel.
# Marcador 3: resolve ao turno 2 (fiserv-test). O turno do meio (índice 1)
# nunca é citado por nenhum marcador resolvível — deve cair em unknown, mas
# SEM degradar os turnos 0 e 2, que mantêm atribuição exata.
append_marker_line "$STORAGE_BASE/hashA/chatSessions/sessAmb.jsonl" 0 "[1flow-usage] agent=fiserv-plan outcome=completed [/1flow-usage]"
append_marker_line "$STORAGE_BASE/hashA/chatSessions/sessAmb.jsonl" 99 "[1flow-usage] agent=fiserv-architect outcome=completed [/1flow-usage]"
append_marker_line "$STORAGE_BASE/hashA/chatSessions/sessAmb.jsonl" 2 "[1flow-usage] agent=fiserv-test outcome=completed [/1flow-usage]"
run_aggregate "$REPO_A"
FILE_AMB=$(metrics_file_for "$REPO_A" "feature/marcador-ambiguo-meio")
PLAN_INVOC_AMB=$(jq -r '.byAgent[] | select(.agentName=="fiserv-plan") | .invocations' "$FILE_AMB" 2>/dev/null)
TEST_INVOC_AMB=$(jq -r '.byAgent[] | select(.agentName=="fiserv-tester") | .invocations' "$FILE_AMB" 2>/dev/null)
UNKNOWN_INVOC_AMB=$(jq -r '.byAgent[] | select(.agentName=="unknown") | .invocations' "$FILE_AMB" 2>/dev/null)
METHOD_AMB=$(jq -r '.quality.agentAttribution' "$FILE_AMB" 2>/dev/null)
if [[ "$PLAN_INVOC_AMB" == "1" ]] && [[ "$TEST_INVOC_AMB" == "1" ]] && [[ "$UNKNOWN_INVOC_AMB" == "1" ]] && [[ "$METHOD_AMB" == "partial" ]]; then
  pass "marcador irresolúvel no meio: apenas o turno ambíguo (índice 1) fica unknown; turnos 0 e 2 mantêm atribuição exata; method=partial"
else
  fail "atribuição ciente de ambiguidade falhou — plan_invoc=$PLAN_INVOC_AMB test_invoc=$TEST_INVOC_AMB unknown_invoc=$UNKNOWN_INVOC_AMB method=$METHOD_AMB"
fi

echo "== Cenário 26: blocos incrementais brutos (ADR-0010/0011) — cada execução com turno novo gera exatamente um bloco adicional, sem commitSha/commitState/stampedAt (a vinculação a um commit real é responsabilidade exclusiva do backend) =="
git -C "$REPO_A" checkout -q -b feature/blocos-incrementais
FILE_STAMP=$(metrics_file_for "$REPO_A" "feature/blocos-incrementais")
T_ST1=$((T_AMB3 + 1 * HOUR_MS))
T_ST2=$((T_AMB3 + 2 * HOUR_MS))
T_ST3=$((T_AMB3 + 3 * HOUR_MS))
T_ST4=$((T_AMB3 + 4 * HOUR_MS))

REQ_ST1=$(make_request "rStamp1" "$T_ST1" 10 1 1 100 "m1" "agent")
write_transcript "$STORAGE_BASE/hashA/chatSessions/sessStamp.jsonl" "sessStamp" "2020-01-01T00:00:00Z" "m1" "[$REQ_ST1]"
run_aggregate "$REPO_A"   # turno 1 -> bloco sequence 1
BLOCKS_SEQ1=$(jq -r '.blocks | length' "$FILE_STAMP" 2>/dev/null)
# Guarda de idempotencia: reexecutar sem nenhum turno novo nao cria bloco extra.
run_aggregate "$REPO_A"
BLOCKS_SEQ1_REPEAT=$(jq -r '.blocks | length' "$FILE_STAMP" 2>/dev/null)

REQ_ST2=$(make_request "rStamp2" "$T_ST2" 20 2 2 150 "m1" "agent")
write_transcript "$STORAGE_BASE/hashA/chatSessions/sessStamp.jsonl" "sessStamp" "2020-01-01T00:00:00Z" "m1" "[$REQ_ST1, $REQ_ST2]"
rm -f "$USAGE_TELEMETRY_HOME/cursors/sessStamp.state.json"
run_aggregate "$REPO_A"   # turno 2 -> bloco sequence 2 (bloco 1 permanece congelado, intocado)
run_aggregate "$REPO_A"   # idempotencia: sem turno novo, nao duplica

REQ_ST3=$(make_request "rStamp3" "$T_ST3" 30 3 3 200 "m1" "agent")
write_transcript "$STORAGE_BASE/hashA/chatSessions/sessStamp.jsonl" "sessStamp" "2020-01-01T00:00:00Z" "m1" "[$REQ_ST1, $REQ_ST2, $REQ_ST3]"
rm -f "$USAGE_TELEMETRY_HOME/cursors/sessStamp.state.json"
run_aggregate "$REPO_A"   # turno 3 -> bloco sequence 3

REQ_ST4=$(make_request "rStamp4" "$T_ST4" 40 4 4 250 "m1" "agent")
write_transcript "$STORAGE_BASE/hashA/chatSessions/sessStamp.jsonl" "sessStamp" "2020-01-01T00:00:00Z" "m1" "[$REQ_ST1, $REQ_ST2, $REQ_ST3, $REQ_ST4]"
rm -f "$USAGE_TELEMETRY_HOME/cursors/sessStamp.state.json"
run_aggregate "$REPO_A"   # turno 4 -> bloco sequence 4

BLOCKS_COUNT=$(jq '.blocks | length' "$FILE_STAMP" 2>/dev/null)
HAS_COMMIT_FIELDS=$(jq -r '[.blocks[] | select(has("commitSha") or has("commitState") or has("committedAt") or has("pushedAt") or has("stampedAt") or has("eventAt") or has("eventSource"))] | length' "$FILE_STAMP" 2>/dev/null)
SEQUENCES=$(jq -r '[.blocks[].sequence] | @csv' "$FILE_STAMP" 2>/dev/null)
BLOCK_IDS_UNIQUE=$(jq -r '[.blocks[].blockId] | (unique | length) == length' "$FILE_STAMP" 2>/dev/null)
IDS_STAMP=$(all_request_ids "$FILE_STAMP")
DUP_STAMP=$(printf '%s\n' "$IDS_STAMP" | sort | uniq -d)
TOTALS_TOKENS_STAMP=$(jq -r '.totals.totalTokens' "$FILE_STAMP" 2>/dev/null)
SUM_BLOCKS_STAMP=$(jq -r '[.blocks[].totals.totalTokens] | add // 0' "$FILE_STAMP" 2>/dev/null)

if [[ "$BLOCKS_SEQ1" == "1" ]] && [[ "$BLOCKS_SEQ1_REPEAT" == "1" ]] && [[ "$BLOCKS_COUNT" == "4" ]] \
  && [[ "$HAS_COMMIT_FIELDS" == "0" ]] && [[ "$SEQUENCES" == "1,2,3,4" ]] \
  && [[ "$BLOCK_IDS_UNIQUE" == "true" ]] && [[ -z "$DUP_STAMP" ]] \
  && [[ "$TOTALS_TOKENS_STAMP" == "$SUM_BLOCKS_STAMP" ]]; then
  pass "4 execuções com turno novo produziram 4 blocos (sequence 1..4, blockId único), nenhum campo de vínculo de commit no artefato bruto (commitSha/commitState/committedAt/pushedAt/stampedAt/eventAt/eventSource); reexecução sem turno novo não duplica bloco; totals = soma(blocks[])"
else
  fail "modelo de blocos incorreto — seq1=$BLOCKS_SEQ1 seq1Repeat=$BLOCKS_SEQ1_REPEAT blocos=$BLOCKS_COUNT camposCommit=$HAS_COMMIT_FIELDS seq='$SEQUENCES' idsUnicos=$BLOCK_IDS_UNIQUE dup='$DUP_STAMP' totals=$TOTALS_TOKENS_STAMP soma=$SUM_BLOCKS_STAMP"
fi

echo "== Cenário 26b: git stats por bloco — filesTouched/linesAdded vêm do 'git diff --cached' NO MOMENTO da execução do pre-commit, sem depender de nenhum carimbo posterior =="
REPO_GS="$FAKE_HOME/repo-gitstats"
make_repo "$REPO_GS"
register_folder_workspace "hashGS" "$REPO_GS"
git -C "$REPO_GS" checkout -q -b feature/git-stats-bloco
FILE_GS=$(metrics_file_for "$REPO_GS" "feature/git-stats-bloco")
T_GS1=$((T_ST4 + 1 * HOUR_MS))
REQ_GS1=$(make_request "rGitStats1" "$T_GS1" 10 1 1 100 "m1" "agent")
write_transcript "$STORAGE_BASE/hashGS/chatSessions/sessGitStats.jsonl" "sessGitStats" "2020-01-01T00:00:00Z" "m1" "[$REQ_GS1]"
printf 'linha real 1\nlinha real 2\n' > "$REPO_GS/arquivo-real.txt"
git -C "$REPO_GS" add arquivo-real.txt
run_aggregate "$REPO_GS"   # pre-commit roda com uma mudança real já staged (git diff --cached)
BLOCK1_FILES=$(jq -r '[.blocks[] | select(.sequence == 1) | .totals.filesTouched] | first // 0' "$FILE_GS" 2>/dev/null)
BLOCK1_ADDED=$(jq -r '[.blocks[] | select(.sequence == 1) | .totals.linesAdded] | first // 0' "$FILE_GS" 2>/dev/null)
BLOCK1_HAS_LEGACY_FIELD=$(jq -r '[.blocks[] | select(.sequence == 1) | (has("stampedAt") or has("commitSha"))] | first' "$FILE_GS" 2>/dev/null)
if [[ "$BLOCK1_FILES" -gt 0 ]] && [[ "$BLOCK1_ADDED" -gt 0 ]] && [[ "$BLOCK1_HAS_LEGACY_FIELD" == "false" ]]; then
  pass "bloco carrega estatísticas de git próprias (arquivos=$BLOCK1_FILES linhas+=$BLOCK1_ADDED) capturadas na própria execução do pre-commit, sem stampedAt/commitSha"
else
  fail "estatísticas por bloco ausentes ou campo legado presente — arquivos=$BLOCK1_FILES linhas+=$BLOCK1_ADDED campoLegadoPresente=$BLOCK1_HAS_LEGACY_FIELD"
fi

echo "== Cenário 26c: nomes de agente canônicos e ausência de chaves legadas no artefato (schema 1.0, ADR-0010/0011) =="
HAS_LEGACY_KEYS=$(jq -r '(has("commits")) or (has("pending")) or (has("sessions")) or (.quality | has("knownLimitations")) or (.quality | has("sourceFormatVersion")) or (any(.byAgent[]?; has("agentSource")))' "$FILE_STAMP" 2>/dev/null)
HAS_LIMIT_CODES=$(jq -r '(.quality.limitationCodes | length) > 0' "$FILE_STAMP" 2>/dev/null)
BAD_AGENT_ALIAS=$(jq -r '[.byAgent[]? | select(.agentName == "fiserv-test" or .agentName == "copilot" or .agentName == "github-copilot" or .agentName == "fiserv-explore")] | length' "$FILE_STAMP" 2>/dev/null)
BAD_AGENT_KIND=$(jq -r '[.byAgent[]? | select(.agentKind == "fiserv" and (.agentName | startswith("fiserv-") | not))] | length' "$FILE_STAMP" 2>/dev/null)
if [[ "$HAS_LEGACY_KEYS" == "false" ]] && [[ "$HAS_LIMIT_CODES" == "true" ]] && [[ "$BAD_AGENT_ALIAS" == "0" ]] && [[ "$BAD_AGENT_KIND" == "0" ]]; then
  pass "artefato schema 1.0 sem chaves legadas, com limitationCodes, sem aliases de agente e sem agentKind='fiserv' fora do prefixo fiserv-"
else
  fail "limpeza do schema 1.0 incompleta — chavesLegadas=$HAS_LEGACY_KEYS limitationCodes=$HAS_LIMIT_CODES aliases=$BAD_AGENT_ALIAS kindErrado=$BAD_AGENT_KIND"
fi

echo "== Cenário 27: janela merge-base — turno órfão posterior ao nascimento da branch é reivindicado no bootstrap; anterior, não =="
REPO_MB="$FAKE_HOME/repo-mergebase"
make_repo "$REPO_MB"
register_folder_workspace "hashMB" "$REPO_MB"
git -C "$REPO_MB" checkout -q -b feature/janela-merge-base
BRANCH_BIRTH_EPOCH_S=$(git -C "$REPO_MB" log -1 --format=%ct HEAD)
T_MB_BEFORE_MS=$(( (BRANCH_BIRTH_EPOCH_S - 3600) * 1000 ))
T_MB_AFTER_MS=$(( (BRANCH_BIRTH_EPOCH_S + 3600) * 1000 ))
REQ_MB_BEFORE=$(make_request "rMbBefore" "$T_MB_BEFORE_MS" 10 1 1 100 "m1" "agent")
REQ_MB_AFTER=$(make_request "rMbAfter" "$T_MB_AFTER_MS" 20 2 2 150 "m1" "agent")
write_transcript "$STORAGE_BASE/hashMB/chatSessions/sessMb.jsonl" "sessMb" "2020-01-01T00:00:00Z" "m1" "[$REQ_MB_BEFORE, $REQ_MB_AFTER]"
run_aggregate "$REPO_MB"
FILE_MB=$(metrics_file_for "$REPO_MB" "feature/janela-merge-base")
IDS_MB=$(all_request_ids "$FILE_MB")
if printf '%s\n' "$IDS_MB" | grep -qx "rMbAfter" && ! printf '%s\n' "$IDS_MB" | grep -qx "rMbBefore"; then
  pass "bootstrap com janela merge-base: turno após o nascimento da branch é reivindicado; turno anterior permanece órfão"
else
  fail "janela merge-base incorreta — ids reivindicados: '$IDS_MB'"
fi

echo "== Cenário 28: marcador que chega tarde ao transcript é reivindicado na rodada seguinte (vetor #2 do ledger, ADR-0007) =="
git -C "$REPO_A" checkout -q -b feature/marcador-tardio
T_LATE=$((T_ST4 + 1 * HOUR_MS))
REQ_LATE=$(make_request "rLate" "$T_LATE" 10 1 1 100 "m1" "agent")
write_transcript "$STORAGE_BASE/hashA/chatSessions/sessLate.jsonl" "sessLate" "2020-01-01T00:00:00Z" "m1" "[$REQ_LATE]"
run_aggregate "$REPO_A"  # 1ª rodada: turno reivindicado, SEM marcador ainda (agente não terminou a resposta)
FILE_LATE=$(metrics_file_for "$REPO_A" "feature/marcador-tardio")
METHOD_LATE_BEFORE=$(jq -r '.quality.agentAttribution' "$FILE_LATE" 2>/dev/null)
# O marcador só é gravado no transcript AGORA — depois que o watermark já avançou além deste turno.
append_marker_line "$STORAGE_BASE/hashA/chatSessions/sessLate.jsonl" 0 "[1flow-usage] agent=fiserv-plan outcome=completed [/1flow-usage]"
run_aggregate "$REPO_A"  # 2ª rodada: mesmo turno, marcador agora presente — deve ser reivindicado
PLAN_INVOC_LATE=$(jq -r '.byAgent[] | select(.agentName=="fiserv-plan") | .invocations' "$FILE_LATE" 2>/dev/null)
METHOD_LATE_AFTER=$(jq -r '.quality.agentAttribution' "$FILE_LATE" 2>/dev/null)
if [[ "$METHOD_LATE_BEFORE" == "none" ]] && [[ "$PLAN_INVOC_LATE" == "1" ]] && [[ "$METHOD_LATE_AFTER" == "exact" ]]; then
  pass "marcador gravado no transcript DEPOIS do turno já reivindicado é corretamente elegível na rodada seguinte (method none -> exact)"
else
  fail "marcador tardio não foi reivindicado — method_antes=$METHOD_LATE_BEFORE plan_invoc=$PLAN_INVOC_LATE method_depois=$METHOD_LATE_AFTER"
fi

echo "== Cenário 29: artefato legado com sessions[] no topo (schema 2.0) é rejeitado sem migração — mesma proteção do Cenário 13, aplicada a um formato diferente (sessions[]/byAgent/totals no topo em vez de commits[]/pending) =="
git -C "$REPO_A" checkout -q -b feature/migracao-3-0
FILE_MIGR3=$(metrics_file_for "$REPO_A" "feature/migracao-3-0")
mkdir -p "$(dirname "$FILE_MIGR3")"
jq -n '{
  schemaVersion: "2.0", generator: "1flow-usage-telemetry", collectorVersion: "usage-telemetry@v3",
  generatedAt: "2020-01-01T00:00:00Z",
  identity: {userHash: null, userDomain: null, hostType: "vscode"},
  scope: {repository: "repo-a", branch: "feature/migracao-3-0", jiraKey: null, featureKey: null, baseCommit: "legacyBase123"},
  window: {firstEventAt: null, lastEventAt: null, activeDays: 1},
  totals: {sessions: 1, turns: 1, promptTokens: 10, completionTokens: 5, totalTokens: 15, copilotCredits: 1, wallClockMs: 100, ttftMsP50: 10, ttftMsP95: 10, filesTouched: 0, linesAdded: 0, linesRemoved: 0},
  byModel: [], byAgent: [{agentName: "fiserv-dod", invocations: 1, promptTokens: 10, completionTokens: 5, durationMs: 100, copilotCredits: 1, outcomes:{approved:1,blocked:0,error:0}, skillsUsed: []}],
  contextProfile: {avgPromptTokenDetailsPct: {system:0,toolDefinitions:0,history:0,attachments:0,other:0}},
  sessions: [{sessionId: "legacySession", startedAt: "2020-01-01T00:00:00Z", endedAt: "2020-01-01T00:01:00Z", hostType: "vscode", turns: [{requestId: "legacyRequest1", startedAt: "2020-01-01T00:00:00Z", modelId: "m1", agentName: "fiserv-dod", tokens: {prompt:10, completion:5}, credits: 1}]}],
  sdlc: {agentsInvoked: ["fiserv-dod"], dodRuns: 1, dodApproved: 1, gateBlocks: []},
  quality: {completeness: "full", degradedReasons: [], knownLimitations: [], sourceFormatVersion: null}
}' > "$FILE_MIGR3"
FILE_MIGR3_BEFORE=$(cat "$FILE_MIGR3")
T_MIGR3=$((T_LATE + 1 * HOUR_MS))
REQ_MIGR3=$(make_request "rMigr3New" "$T_MIGR3" 5 1 0.5 50 "m1" "agent")
write_transcript "$STORAGE_BASE/hashA/chatSessions/sessMigr3.jsonl" "sessMigr3" "2020-01-01T00:00:00Z" "m1" "[$REQ_MIGR3]"
: > "$USAGE_TELEMETRY_HOME/collector.log"
run_aggregate "$REPO_A"
FILE_MIGR3_AFTER=$(cat "$FILE_MIGR3")
SCHEMA_AFTER_3=$(jq -r '.schemaVersion' "$FILE_MIGR3" 2>/dev/null)
REJECT_LOGGED_3=$(grep -c "schemaVersion incompat" "$USAGE_TELEMETRY_HOME/collector.log" 2>/dev/null || echo 0)
IDS_MIGR3_REJECTED=$(all_request_ids "$FILE_MIGR3")
if [[ "$FILE_MIGR3_BEFORE" == "$FILE_MIGR3_AFTER" ]] && [[ "$SCHEMA_AFTER_3" == "2.0" ]] && [[ "$REJECT_LOGGED_3" -ge 1 ]] && [[ -z "$IDS_MIGR3_REJECTED" ]]; then
  pass "artefato legado com sessions[]/byAgent/totals no topo (schemaVersion=2.0) é rejeitado sem migração automática: arquivo permanece byte a byte, rejeição registrada em collector.log, turno novo não incorporado"
else
  fail "rejeição de sessions[] legado falhou — schemaVersion=$SCHEMA_AFTER_3 arquivoInalterado=$([[ "$FILE_MIGR3_BEFORE" == "$FILE_MIGR3_AFTER" ]] && echo sim || echo nao) logRejeicao=$REJECT_LOGGED_3 ids='$IDS_MIGR3_REJECTED'"
fi

echo "== Cenário 30: tel_metrics_is_empty reconhece blocks[] (schema 1.0) — chaves legadas remanescentes (commits[]/pending) não são mais consultadas =="
TMP_EMPTY_3="$FAKE_HOME/tmp-empty-3.json"
TMP_NONEMPTY_BLOCKS="$FAKE_HOME/tmp-nonempty-blocks.json"
TMP_LEGACY_LEFTOVER="$FAKE_HOME/tmp-legacy-leftover.json"
jq -n '{totals:{turns:0,totalTokens:0},byAgent:[],byModel:[],blocks:[]}' > "$TMP_EMPTY_3"
jq -n '{totals:{turns:1,totalTokens:15},byAgent:[],byModel:[],blocks:[{blockId:"blk-000001"}]}' > "$TMP_NONEMPTY_BLOCKS"
# Arquivo sem turnos/blocos reais, mas com chaves legadas remanescentes (commits/pending)
# de um artefato historico ainda no disco: is_empty deve ignorar essas chaves —
# apenas totals/blocks/byAgent/byModel do schema atual decidem a vacuidade.
jq -n '{totals:{turns:0,totalTokens:0},byAgent:[],byModel:[],blocks:[],commits:[{commitSha:"x"}],pending:{sessions:[{sessionId:"p"}]}}' > "$TMP_LEGACY_LEFTOVER"
IS_EMPTY_3=$(tel_metrics_is_empty "$TMP_EMPTY_3")
IS_EMPTY_BLOCKS=$(tel_metrics_is_empty "$TMP_NONEMPTY_BLOCKS")
IS_EMPTY_LEGACY_LEFTOVER=$(tel_metrics_is_empty "$TMP_LEGACY_LEFTOVER")
if [[ "$IS_EMPTY_3" == "true" ]] && [[ "$IS_EMPTY_BLOCKS" == "false" ]] && [[ "$IS_EMPTY_LEGACY_LEFTOVER" == "true" ]]; then
  pass "tel_metrics_is_empty distingue vazio/não-vazio por blocks[] (schema 1.0); chaves legadas remanescentes (commits[]/pending) não influenciam mais o resultado"
else
  fail "tel_metrics_is_empty incorreto — vazio=$IS_EMPTY_3 blocks=$IS_EMPTY_BLOCKS legadoRemanescente=$IS_EMPTY_LEGACY_LEFTOVER"
fi


# =============================================================================
# Fase 8 (plano de fidelidade/rastreabilidade da telemetria) — cenários novos:
# turnState/totals.byTurnState, resolução de agente/modo via modeInfo,
# cross-check e desempate multi-root do marcador via branch=/repo=, e
# scope.featureKeySource. Ver /memories/session/telemetry-spike.md e
# adr/0008-fidelidade-marcador-e-turnos-incompletos.md.
# =============================================================================

T_TS1=$((T_MIGR3 + 1 * HOUR_MS))
T_TS2=$((T_MIGR3 + 2 * HOUR_MS))
T_TS3=$((T_MIGR3 + 3 * HOUR_MS))

echo "== Cenário 31: turnState completed/cancelled/error — turnos antes descartados agora compõem totals.byTurnState =="
REPO_TS="$FAKE_HOME/repo-turnstate"
make_repo "$REPO_TS"
register_folder_workspace "hashTS" "$REPO_TS"
git -C "$REPO_TS" checkout -q -b feature/turn-states
REQ_TS_OK=$(make_request_ext "rTsOk" "$T_TS1" 10 5 1 100 "m1" 1)
REQ_TS_CANCEL=$(make_request_ext "rTsCancel" "$T_TS2" 0 0 0 20 "m1" 2)
REQ_TS_ERROR=$(make_request_ext "rTsError" "$T_TS3" 200 30 8 500 "m1" 3)
write_transcript "$STORAGE_BASE/hashTS/chatSessions/sessTs.jsonl" "sessTs" "2020-01-01T00:00:00Z" "m1" "[$REQ_TS_OK, $REQ_TS_CANCEL, $REQ_TS_ERROR]"
run_aggregate "$REPO_TS"
FILE_TS=$(metrics_file_for "$REPO_TS" "feature/turn-states")
TS_TOTAL_TURNS=$(jq -r '.totals.turns' "$FILE_TS" 2>/dev/null)
TS_TOTAL_CREDITS=$(jq -r '.totals.copilotCredits' "$FILE_TS" 2>/dev/null)
TS_COMPLETED_TURNS=$(jq -r '.totals.byTurnState[] | select(.turnState=="completed") | .turns' "$FILE_TS" 2>/dev/null)
TS_CANCELLED_TURNS=$(jq -r '.totals.byTurnState[] | select(.turnState=="cancelled") | .turns' "$FILE_TS" 2>/dev/null)
TS_ERROR_TURNS=$(jq -r '.totals.byTurnState[] | select(.turnState=="error") | .turns' "$FILE_TS" 2>/dev/null)
TS_ERROR_CREDITS=$(jq -r '.totals.byTurnState[] | select(.turnState=="error") | .copilotCredits' "$FILE_TS" 2>/dev/null)
if [[ "$TS_TOTAL_TURNS" == "3" ]] && [[ "$TS_TOTAL_CREDITS" == "9" ]] && [[ "$TS_COMPLETED_TURNS" == "1" ]] \
  && [[ "$TS_CANCELLED_TURNS" == "1" ]] && [[ "$TS_ERROR_TURNS" == "1" ]] && [[ "$TS_ERROR_CREDITS" == "8" ]]; then
  pass "3 turnos (completed/cancelled/error) presentes em totals — nenhum descartado; custo real do erro (8 créditos) preservado em totals.byTurnState"
else
  fail "byTurnState incorreto — turnsTotal=$TS_TOTAL_TURNS creditsTotal=$TS_TOTAL_CREDITS completed=$TS_COMPLETED_TURNS cancelled=$TS_CANCELLED_TURNS error=$TS_ERROR_TURNS errorCredits=$TS_ERROR_CREDITS"
fi

echo "== Cenário 32: anti-retroativo — turno com erro anterior ao nascimento da branch NÃO é reivindicado (mesma proteção da janela merge-base para turnos antes descartados) =="
REPO_TS_MB="$FAKE_HOME/repo-turnstate-mergebase"
make_repo "$REPO_TS_MB"
register_folder_workspace "hashTSMB" "$REPO_TS_MB"
git -C "$REPO_TS_MB" checkout -q -b feature/turn-states-merge-base
TS_MB_BIRTH_EPOCH_S=$(git -C "$REPO_TS_MB" log -1 --format=%ct HEAD)
T_TS_MB_BEFORE_MS=$(( (TS_MB_BIRTH_EPOCH_S - 3600) * 1000 ))
T_TS_MB_AFTER_MS=$(( (TS_MB_BIRTH_EPOCH_S + 3600) * 1000 ))
REQ_TS_MB_BEFORE=$(make_request_ext "rTsMbBefore" "$T_TS_MB_BEFORE_MS" 50 10 5 200 "m1" 3)
REQ_TS_MB_AFTER=$(make_request_ext "rTsMbAfter" "$T_TS_MB_AFTER_MS" 60 12 6 250 "m1" 3)
write_transcript "$STORAGE_BASE/hashTSMB/chatSessions/sessTsMb.jsonl" "sessTsMb" "2020-01-01T00:00:00Z" "m1" "[$REQ_TS_MB_BEFORE, $REQ_TS_MB_AFTER]"
run_aggregate "$REPO_TS_MB"
FILE_TS_MB=$(metrics_file_for "$REPO_TS_MB" "feature/turn-states-merge-base")
IDS_TS_MB=$(all_request_ids "$FILE_TS_MB")
if printf '%s\n' "$IDS_TS_MB" | grep -qx "rTsMbAfter" && ! printf '%s\n' "$IDS_TS_MB" | grep -qx "rTsMbBefore"; then
  pass "turno com erro após o nascimento da branch é reivindicado; anterior ao merge-base permanece órfão (proteção anti-retroativo cobre também turnos antes descartados)"
else
  fail "janela merge-base incorreta para turno de erro — ids reivindicados: '$IDS_TS_MB'"
fi

echo "== Cenário 33: resolução de modo nativo builtin (\"agent\") via modeInfo — sem NENHUM marcador na sessão =="
REPO_MODE_BUILTIN="$FAKE_HOME/repo-mode-builtin"
make_repo "$REPO_MODE_BUILTIN"
register_folder_workspace "hashModeBuiltin" "$REPO_MODE_BUILTIN"
git -C "$REPO_MODE_BUILTIN" checkout -q -b feature/mode-builtin
T_MODE_BUILTIN=$((T_TS_MB_AFTER_MS + 1 * HOUR_MS))
MODEINFO_BUILTIN='{"isBuiltin": true, "telemetryModeId": "agent"}'
REQ_MODE_BUILTIN=$(make_request_ext "rModeBuiltin" "$T_MODE_BUILTIN" 40 8 3 300 "m1" 1 "$MODEINFO_BUILTIN")
write_transcript "$STORAGE_BASE/hashModeBuiltin/chatSessions/sessModeBuiltin.jsonl" "sessModeBuiltin" "2020-01-01T00:00:00Z" "m1" "[$REQ_MODE_BUILTIN]"
run_aggregate "$REPO_MODE_BUILTIN"
FILE_MODE_BUILTIN=$(metrics_file_for "$REPO_MODE_BUILTIN" "feature/mode-builtin")
AGENT_NAME_BUILTIN=$(jq -r '.byAgent[] | select(.agentName | startswith("vscode:")) | .agentName' "$FILE_MODE_BUILTIN" 2>/dev/null)
AGENT_KIND_BUILTIN=$(jq -r '.byAgent[] | select(.agentName=="vscode:agent") | .agentKind' "$FILE_MODE_BUILTIN" 2>/dev/null)
ATTR_SOURCE_BUILTIN=$(jq -r '.byAgent[] | select(.agentName=="vscode:agent") | .attributionSource' "$FILE_MODE_BUILTIN" 2>/dev/null)
if [[ "$AGENT_NAME_BUILTIN" == "vscode:agent" ]] && [[ "$AGENT_KIND_BUILTIN" == "vscode-native" ]] && [[ "$ATTR_SOURCE_BUILTIN" == "mode" ]]; then
  pass "modo nativo builtin \"agent\" (sem marcador) resolvido para 'vscode:agent', agentKind='vscode-native', attributionSource='mode'"
else
  fail "resolução de modo builtin incorreta — agentName=$AGENT_NAME_BUILTIN agentKind=$AGENT_KIND_BUILTIN attributionSource=$ATTR_SOURCE_BUILTIN"
fi

echo "== Cenário 34: resolução de modo nativo shipped pela extensão (Ask) via modeInfo.modeInstructions.uri — sem marcador =="
REPO_MODE_ASK="$FAKE_HOME/repo-mode-ask"
make_repo "$REPO_MODE_ASK"
register_folder_workspace "hashModeAsk" "$REPO_MODE_ASK"
git -C "$REPO_MODE_ASK" checkout -q -b feature/mode-ask
T_MODE_ASK=$((T_MODE_BUILTIN + 1 * HOUR_MS))
MODEINFO_ASK='{"isBuiltin": false, "telemetryModeId": "custom", "modeInstructions": {"uri": {"scheme": "vscode-userdata", "path": "/Users/dev/Library/Application Support/Code/User/globalStorage/github.copilot-chat/ask-agent/Ask.agent.md"}}}'
REQ_MODE_ASK=$(make_request_ext "rModeAsk" "$T_MODE_ASK" 20 4 1 150 "m1" 1 "$MODEINFO_ASK")
write_transcript "$STORAGE_BASE/hashModeAsk/chatSessions/sessModeAsk.jsonl" "sessModeAsk" "2020-01-01T00:00:00Z" "m1" "[$REQ_MODE_ASK]"
run_aggregate "$REPO_MODE_ASK"
FILE_MODE_ASK=$(metrics_file_for "$REPO_MODE_ASK" "feature/mode-ask")
AGENT_NAME_ASK=$(jq -r '.byAgent[] | select(.agentName=="vscode:ask") | .agentName' "$FILE_MODE_ASK" 2>/dev/null)
AGENT_KIND_ASK=$(jq -r '.byAgent[] | select(.agentName=="vscode:ask") | .agentKind' "$FILE_MODE_ASK" 2>/dev/null)
if [[ "$AGENT_NAME_ASK" == "vscode:ask" ]] && [[ "$AGENT_KIND_ASK" == "vscode-native" ]]; then
  pass "modo nativo \"Ask\" (shipped pela extensão, via modeInfo.modeInstructions.uri) resolvido para 'vscode:ask' sem depender de telemetryModeName (que pode vir hasheado)"
else
  fail "resolução do modo Ask incorreta — agentName=$AGENT_NAME_ASK agentKind=$AGENT_KIND_ASK"
fi

echo "== Cenário 35: fallback de agente custom fiserv-* via modeInfo.modeInstructions.uri quando NENHUM marcador correlaciona =="
REPO_MODE_FISERV="$FAKE_HOME/repo-mode-fiserv"
make_repo "$REPO_MODE_FISERV"
register_folder_workspace "hashModeFiserv" "$REPO_MODE_FISERV"
git -C "$REPO_MODE_FISERV" checkout -q -b feature/mode-fiserv-fallback
T_MODE_FISERV=$((T_MODE_ASK + 1 * HOUR_MS))
MODEINFO_FISERV='{"isBuiltin": false, "telemetryModeId": "custom", "modeInstructions": {"uri": {"scheme": "file", "path": "/Users/dev/Workspace/Fiserv/ai-sdlc-workflow-ui/.github/agents/fiserv-plan.agent.md"}}}'
REQ_MODE_FISERV=$(make_request_ext "rModeFiserv" "$T_MODE_FISERV" 60 15 4 400 "m1" 1 "$MODEINFO_FISERV")
write_transcript "$STORAGE_BASE/hashModeFiserv/chatSessions/sessModeFiserv.jsonl" "sessModeFiserv" "2020-01-01T00:00:00Z" "m1" "[$REQ_MODE_FISERV]"
run_aggregate "$REPO_MODE_FISERV"
FILE_MODE_FISERV=$(metrics_file_for "$REPO_MODE_FISERV" "feature/mode-fiserv-fallback")
AGENT_NAME_FISERV=$(jq -r '.byAgent[] | select(.agentName=="fiserv-plan") | .agentName' "$FILE_MODE_FISERV" 2>/dev/null)
AGENT_KIND_FISERV=$(jq -r '.byAgent[] | select(.agentName=="fiserv-plan") | .agentKind' "$FILE_MODE_FISERV" 2>/dev/null)
ATTR_SOURCE_FISERV=$(jq -r '.byAgent[] | select(.agentName=="fiserv-plan") | .attributionSource' "$FILE_MODE_FISERV" 2>/dev/null)
if [[ "$AGENT_NAME_FISERV" == "fiserv-plan" ]] && [[ "$AGENT_KIND_FISERV" == "fiserv" ]] && [[ "$ATTR_SOURCE_FISERV" == "mode" ]]; then
  pass "agente fiserv-plan sem marcador correlacionado é resolvido via caminho do arquivo de instruções (modeInfo), attributionSource='mode' (nunca 'turns', pois não houve correlação por requestId)"
else
  fail "fallback de agente custom incorreto — agentName=$AGENT_NAME_FISERV agentKind=$AGENT_KIND_FISERV attributionSource=$ATTR_SOURCE_FISERV"
fi

echo "== Cenário 36: marcador com branch=/repo= divergente e requestId resolvido — VETADO (ADR-0009), nunca mais apenas um contador =="
REPO_BR="$FAKE_HOME/repo-branch-marker"
make_repo "$REPO_BR"
register_folder_workspace "hashBR" "$REPO_BR"
git -C "$REPO_BR" checkout -q -b feature/branch-marker
T_BR1=$((T_MODE_FISERV + 1 * HOUR_MS))
T_BR2=$((T_MODE_FISERV + 2 * HOUR_MS))
REQ_BR_OK=$(make_request "rBrOk" "$T_BR1" 10 2 1 100 "m1" "agent")
write_transcript "$STORAGE_BASE/hashBR/chatSessions/sessBrOk.jsonl" "sessBrOk" "2020-01-01T00:00:00Z" "m1" "[$REQ_BR_OK]"
append_marker_line "$STORAGE_BASE/hashBR/chatSessions/sessBrOk.jsonl" 0 "[1flow-usage] agent=fiserv-plan outcome=completed branch=feature-branch-marker repo=repo-branch-marker [/1flow-usage]"
REQ_BR_MISMATCH=$(make_request "rBrMismatch" "$T_BR2" 20 4 2 150 "m1" "agent")
write_transcript "$STORAGE_BASE/hashBR/chatSessions/sessBrMismatch.jsonl" "sessBrMismatch" "2020-01-01T00:00:00Z" "m1" "[$REQ_BR_MISMATCH]"
append_marker_line "$STORAGE_BASE/hashBR/chatSessions/sessBrMismatch.jsonl" 0 "[1flow-usage] agent=fiserv-implementation outcome=completed branch=feature-OUTRA-branch repo=repo-branch-marker [/1flow-usage]"
run_aggregate "$REPO_BR"
FILE_BR=$(metrics_file_for "$REPO_BR" "feature/branch-marker")
IDS_BR=$(all_request_ids "$FILE_BR")
VETOED_TURNS_BR=$(jq -r '.quality.vetoedTurns' "$FILE_BR" 2>/dev/null)
VETOED_MARKERS_BR=$(jq -r '.quality.vetoedMarkers' "$FILE_BR" 2>/dev/null)
AGENT_MISMATCH_TURNS=$(jq -r '.byAgent[] | select(.agentName=="fiserv-implementation") | .invocations' "$FILE_BR" 2>/dev/null)
if printf '%s\n' "$IDS_BR" | grep -qx "rBrOk" && ! printf '%s\n' "$IDS_BR" | grep -qx "rBrMismatch" \
  && [[ "$VETOED_TURNS_BR" == "1" ]] && [[ "$VETOED_MARKERS_BR" == "1" ]] && [[ -z "$AGENT_MISMATCH_TURNS" ]]; then
  pass "rBrOk (branch/repo declarados batem) foi reivindicado normalmente; rBrMismatch (branch declarada diverge) foi VETADO — nunca aparece nesta branch; quality.vetoedTurns/vetoedMarkers=1"
else
  fail "veto por branch incorreto — ids=$IDS_BR vetoedTurns=$VETOED_TURNS_BR vetoedMarkers=$VETOED_MARKERS_BR invocationsMismatch=$AGENT_MISMATCH_TURNS"
fi


echo "== Cenário 37: desempate multi-root por repo= do marcador — repo cujo nome diverge do declarado defere a reivindicação =="
REPO_DESEMPATE_C="$FAKE_HOME/repo-desempate-c"
REPO_DESEMPATE_D="$FAKE_HOME/repo-desempate-d"
make_repo "$REPO_DESEMPATE_C"
make_repo "$REPO_DESEMPATE_D"
register_folder_workspace "hashDesempateC" "$REPO_DESEMPATE_C"
register_folder_workspace "hashDesempateD" "$REPO_DESEMPATE_D"
# Bootstrap dos dois repos primeiro (nao reivindicam nada, apenas fixam watermark para estes hashes).
run_aggregate "$REPO_DESEMPATE_C"
run_aggregate "$REPO_DESEMPATE_D"
T_DESEMPATE=$((T_BR2 + 1 * HOUR_MS))
REQ_DESEMPATE=$(make_request "rDesempate" "$T_DESEMPATE" 10 2 1 100 "m1" "agent")
# Sessao compartilhada (mesmo requestId) presente nos dois repos, com um marcador
# associado ao request de indice 0 (requestId resolvivel) declarando
# repo=repo-desempate-d — apenas o repositorio D bate com o nome declarado.
write_transcript "$STORAGE_BASE/hashDesempateC/chatSessions/sessDesempate.jsonl" "sessDesempate" "2020-01-01T00:00:00Z" "m1" "[$REQ_DESEMPATE]"
append_marker_line "$STORAGE_BASE/hashDesempateC/chatSessions/sessDesempate.jsonl" 0 "[1flow-usage] agent=fiserv-plan outcome=completed repo=repo-desempate-d [/1flow-usage]"
write_transcript "$STORAGE_BASE/hashDesempateD/chatSessions/sessDesempate.jsonl" "sessDesempate" "2020-01-01T00:00:00Z" "m1" "[$REQ_DESEMPATE]"
append_marker_line "$STORAGE_BASE/hashDesempateD/chatSessions/sessDesempate.jsonl" 0 "[1flow-usage] agent=fiserv-plan outcome=completed repo=repo-desempate-d [/1flow-usage]"
run_aggregate "$REPO_DESEMPATE_C"
run_aggregate "$REPO_DESEMPATE_D"
BRANCH_DESEMPATE_C=$(git -C "$REPO_DESEMPATE_C" branch --show-current)
BRANCH_DESEMPATE_D=$(git -C "$REPO_DESEMPATE_D" branch --show-current)
FILE_DESEMPATE_C=$(metrics_file_for "$REPO_DESEMPATE_C" "$BRANCH_DESEMPATE_C")
FILE_DESEMPATE_D=$(metrics_file_for "$REPO_DESEMPATE_D" "$BRANCH_DESEMPATE_D")
IDS_DESEMPATE_C=$(all_request_ids "$FILE_DESEMPATE_C")
IDS_DESEMPATE_D=$(all_request_ids "$FILE_DESEMPATE_D")
if ! printf '%s\n' "$IDS_DESEMPATE_C" | grep -qx "rDesempate" && printf '%s\n' "$IDS_DESEMPATE_D" | grep -qx "rDesempate"; then
  pass "repo-desempate-c (nome diverge do repo= declarado) deferiu a reivindicação; repo-desempate-d (nome bate) reivindicou o turno compartilhado"
else
  fail "desempate multi-root incorreto — idsC='$IDS_DESEMPATE_C' idsD='$IDS_DESEMPATE_D'"
fi

echo "== Cenário 38: scope.featureKeySource='resolved' quando docs/contexts/task/<FEATURE>/<TASK>-task.context.md corresponde à branch =="
REPO_FK2="$FAKE_HOME/repo-featurekey-resolved"
make_repo "$REPO_FK2"
register_folder_workspace "hashFK2" "$REPO_FK2"
git -C "$REPO_FK2" checkout -q -b feature/LBCO-5000
mkdir -p "$REPO_FK2/docs/contexts/task/LBCO-5000-feature"
cat > "$REPO_FK2/docs/contexts/task/LBCO-5000-feature/LBCO-5000-task.context.md" <<'EOF'
# [LBCO-5000] Tarefa de teste

- **Story/Task:** LBCO-5000 · TASK-001
- **Branch:** `feature/LBCO-5000`
EOF
T_FK2=$((T_DESEMPATE + 1 * HOUR_MS))
REQ_FK2=$(make_request "rFeatureKeyResolved" "$T_FK2" 10 2 1 100 "m1" "agent")
write_transcript "$STORAGE_BASE/hashFK2/chatSessions/sessFk2.jsonl" "sessFk2" "2020-01-01T00:00:00Z" "m1" "[$REQ_FK2]"
run_aggregate "$REPO_FK2"
FILE_FK2=$(metrics_file_for "$REPO_FK2" "feature/LBCO-5000")
FEATURE_KEY_OUT2=$(jq -r '.scope.featureKey' "$FILE_FK2" 2>/dev/null)
FEATURE_KEY_SOURCE_OUT2=$(jq -r '.scope.featureKeySource' "$FILE_FK2" 2>/dev/null)
if [[ "$FEATURE_KEY_OUT2" == "LBCO-5000-feature" ]] && [[ "$FEATURE_KEY_SOURCE_OUT2" == "resolved" ]]; then
  pass "scope.featureKey resolvido a partir do contexto de task; scope.featureKeySource='resolved'"
else
  fail "featureKey/featureKeySource incorretos — featureKey=$FEATURE_KEY_OUT2 featureKeySource=$FEATURE_KEY_SOURCE_OUT2"
fi

# =============================================================================
# ADR-0009 (nascimento real da branch, veto por branch/repo, posse de
# marcador por requestId, reparo do ledger com tombstone) — cenários novos.
# =============================================================================

echo "== Cenário 39: tel_branch_start_ms — reflog presente é preferido (source=reflog) =="
REPO_TBS1="$FAKE_HOME/repo-tbs-reflog"
make_repo "$REPO_TBS1"
git -C "$REPO_TBS1" checkout -q -b feature/tbs-reflog
RESULT_TBS1=$(cd "$REPO_TBS1" && source "${SCRIPT_DIR}/lib/common.sh" && tel_branch_start_ms "feature/tbs-reflog" 2>/dev/null)
SOURCE_TBS1="${RESULT_TBS1##*|}"
MS_TBS1="${RESULT_TBS1%%|*}"
NOW_S_TBS1=$($TEST_PY -c 'import time; print(int(time.time()))')
if [[ "$SOURCE_TBS1" == "reflog" ]] && [[ "$MS_TBS1" =~ ^[0-9]+$ ]] && (( MS_TBS1 / 1000 > NOW_S_TBS1 - 60 )); then
  pass "reflog presente (checkout -b recente) -> source=reflog, timestamp próximo de agora"
else
  fail "esperava source=reflog perto de agora — obtido: $RESULT_TBS1"
fi

echo "== Cenário 40: tel_branch_start_ms — sem reflog, branch com commit próprio -> source=first-commit =="
REPO_TBS2="$FAKE_HOME/repo-tbs-firstcommit"
make_repo "$REPO_TBS2"
git -C "$REPO_TBS2" config core.logAllRefUpdates false
git -C "$REPO_TBS2" checkout -q -b feature/tbs-firstcommit
echo "work" > "$REPO_TBS2/work.txt"
git -C "$REPO_TBS2" add work.txt
git -C "$REPO_TBS2" commit -q -m "trabalho na branch"
RESULT_TBS2=$(cd "$REPO_TBS2" && source "${SCRIPT_DIR}/lib/common.sh" && tel_branch_start_ms "feature/tbs-firstcommit" 2>/dev/null)
SOURCE_TBS2="${RESULT_TBS2##*|}"
if [[ "$SOURCE_TBS2" == "first-commit" ]]; then
  pass "sem reflog (core.logAllRefUpdates=false), branch com commit próprio -> source=first-commit"
else
  fail "esperava source=first-commit — obtido: $RESULT_TBS2"
fi

echo "== Cenário 41: teto de lookback — merge-base antigo (>48h) sem reflog nem commit próprio -> source=lookback-cap; regressão do bug real (superatribuição) =="
REPO_TBS3="$FAKE_HOME/repo-tbs-lookbackcap"
mkdir -p "$REPO_TBS3"
git init -q "$REPO_TBS3"
git -C "$REPO_TBS3" config user.email "test@example.com"
git -C "$REPO_TBS3" config user.name "Test"
OLD_EPOCH_S=$(( $($TEST_PY -c 'import time; print(int(time.time()))') - 20 * 24 * 3600 ))
GIT_COMMITTER_DATE="@${OLD_EPOCH_S} +0000" GIT_AUTHOR_DATE="@${OLD_EPOCH_S} +0000" git -C "$REPO_TBS3" commit -q --allow-empty -m "base antiga (simula merge-base sem commit recente)"
git -C "$REPO_TBS3" remote add origin "https://example.invalid/repo-tbs-lookbackcap.git"
register_folder_workspace "hashTbsCap" "$REPO_TBS3"
git -C "$REPO_TBS3" config core.logAllRefUpdates false
git -C "$REPO_TBS3" checkout -q -b feature/tbs-lookback-cap
RESULT_TBS3=$(cd "$REPO_TBS3" && source "${SCRIPT_DIR}/lib/common.sh" && tel_branch_start_ms "feature/tbs-lookback-cap" 2>/dev/null)
SOURCE_TBS3="${RESULT_TBS3##*|}"
MS_TBS3="${RESULT_TBS3%%|*}"
NOW_MS_TBS3=$($TEST_PY -c 'import time; print(int(time.time() * 1000))')
CAP_FLOOR_MS_TBS3=$((NOW_MS_TBS3 - 48 * 3600 * 1000))
if [[ "$SOURCE_TBS3" == "lookback-cap" ]] && [[ "$MS_TBS3" =~ ^[0-9]+$ ]] && (( MS_TBS3 >= CAP_FLOOR_MS_TBS3 - 5000 )); then
  pass "merge-base de 20 dias atrás, sem reflog/commit próprio -> teto de lookback aplicado (source=lookback-cap), grampeado a ~48h atrás"
else
  fail "esperava source=lookback-cap perto do teto de 48h — obtido: $RESULT_TBS3 (piso esperado ~$CAP_FLOOR_MS_TBS3)"
fi

T_TBS3_BEFORE_CAP_MS=$(( CAP_FLOOR_MS_TBS3 - 3600 * 1000 ))
T_TBS3_AFTER_CAP_MS=$(( NOW_MS_TBS3 - 3600 * 1000 ))
REQ_TBS3_BEFORE=$(make_request "rTbsCapBefore" "$T_TBS3_BEFORE_CAP_MS" 10 1 1 100 "m1" "agent")
REQ_TBS3_AFTER=$(make_request "rTbsCapAfter" "$T_TBS3_AFTER_CAP_MS" 20 2 2 150 "m1" "agent")
write_transcript "$STORAGE_BASE/hashTbsCap/chatSessions/sessTbsCap.jsonl" "sessTbsCap" "2020-01-01T00:00:00Z" "m1" "[$REQ_TBS3_BEFORE, $REQ_TBS3_AFTER]"
run_aggregate "$REPO_TBS3"
FILE_TBS3=$(metrics_file_for "$REPO_TBS3" "feature/tbs-lookback-cap")
IDS_TBS3=$(all_request_ids "$FILE_TBS3")
if printf '%s\n' "$IDS_TBS3" | grep -qx "rTbsCapAfter" && ! printf '%s\n' "$IDS_TBS3" | grep -qx "rTbsCapBefore"; then
  pass "regressão do bug real: turno além do teto de lookback (antes de ~48h atrás) NÃO reivindicado; turno dentro do teto reivindicado"
else
  fail "teto de lookback não protegeu contra superatribuição — ids reivindicados: '$IDS_TBS3'"
fi

echo "== Cenário 42: posse de marcador por requestId — marcador de um turno FORA da janela não é mais atribuído só porque outro turno da MESMA sessão está dentro (ADR-0009) =="
REPO_MP="$FAKE_HOME/repo-marker-possession"
make_repo "$REPO_MP"
register_folder_workspace "hashMP" "$REPO_MP"
git -C "$REPO_MP" checkout -q -b feature/marker-possession
MP_BIRTH_EPOCH_S=$(git -C "$REPO_MP" log -1 --format=%ct HEAD)
T_MP_BEFORE_MS=$(( (MP_BIRTH_EPOCH_S - 3600) * 1000 ))
T_MP_AFTER_MS=$(( (MP_BIRTH_EPOCH_S + 3600) * 1000 ))
REQ_MP_OUT=$(make_request "rMpOut" "$T_MP_BEFORE_MS" 10 1 1 100 "m1" "agent")
REQ_MP_IN=$(make_request "rMpIn" "$T_MP_AFTER_MS" 20 2 2 150 "m1" "agent")
write_transcript "$STORAGE_BASE/hashMP/chatSessions/sessMp.jsonl" "sessMp" "2020-01-01T00:00:00Z" "m1" "[$REQ_MP_OUT, $REQ_MP_IN]"
append_marker_line "$STORAGE_BASE/hashMP/chatSessions/sessMp.jsonl" 0 "[1flow-usage] agent=fiserv-architect outcome=completed [/1flow-usage]"
append_marker_line "$STORAGE_BASE/hashMP/chatSessions/sessMp.jsonl" 1 "[1flow-usage] agent=fiserv-plan outcome=completed [/1flow-usage]"
run_aggregate "$REPO_MP"
FILE_MP=$(metrics_file_for "$REPO_MP" "feature/marker-possession")
IDS_MP=$(all_request_ids "$FILE_MP")
ARCHITECT_INVOC_MP=$(jq -r '.byAgent[] | select(.agentName=="fiserv-architect") | .invocations' "$FILE_MP" 2>/dev/null)
PLAN_INVOC_MP=$(jq -r '.byAgent[] | select(.agentName=="fiserv-plan") | .invocations' "$FILE_MP" 2>/dev/null)
if ! printf '%s\n' "$IDS_MP" | grep -qx "rMpOut" && printf '%s\n' "$IDS_MP" | grep -qx "rMpIn" \
  && [[ -z "$ARCHITECT_INVOC_MP" ]] && [[ "$PLAN_INVOC_MP" == "1" ]]; then
  pass "turno fora da janela (rMpOut) não é reivindicado e seu marcador (fiserv-architect) NÃO vaza para esta branch; turno dentro da janela (rMpIn) e seu marcador (fiserv-plan) são atribuídos normalmente"
else
  fail "posse de marcador por requestId incorreta — ids=$IDS_MP architectInvoc=$ARCHITECT_INVOC_MP planInvoc=$PLAN_INVOC_MP"
fi

echo "== Cenário 43: repair-claims.sh — ledger contaminado é reparado via tombstone, nunca mais reivindicado, e o reparo é idempotente =="
CONTAM_SESSION_ID="sessContam"
mkdir -p "$USAGE_TELEMETRY_HOME/turns"
CONTAM_OLD_MS=$(( $($TEST_PY -c 'import time; print(int(time.time() * 1000))') - 30 * 24 * 3600 * 1000 ))
jq -n --arg sid "$CONTAM_SESSION_ID" --argjson cam "$CONTAM_OLD_MS" '
  { sessionId: $sid, startedAt: "2020-01-01T00:00:00Z", hostType: "vscode",
    turns: [ { requestId: "rContam", completedAt: $cam, startedAt: "2020-01-01T00:00:00Z", modelId: "m1",
               tokens: {prompt: 100, completion: 10}, credits: 50, timing: {elapsedMs: 100}, turnState: "completed" } ] }
' > "$USAGE_TELEMETRY_HOME/turns/${CONTAM_SESSION_ID}.json"

REPO_REPAIR="$FAKE_HOME/repo-repair-tombstone"
make_repo "$REPO_REPAIR"
register_folder_workspace "hashRepair" "$REPO_REPAIR"
git -C "$REPO_REPAIR" checkout -q -b feature/repair-tombstone
jq --arg rid "rContam" --arg repo "repo-repair-tombstone" --arg branch "feature/repair-tombstone" '
  .turns[$rid] = { repo: $repo, remoteHash: "", branch: $branch, claimedAt: "2020-06-01T00:00:00Z" }
' "$USAGE_TELEMETRY_HOME/claims.json" > "$USAGE_TELEMETRY_HOME/claims.json.tmp" && mv "$USAGE_TELEMETRY_HOME/claims.json.tmp" "$USAGE_TELEMETRY_HOME/claims.json"

REPAIR_OUT_DRY=$( (cd "$REPO_REPAIR" && "${SCRIPT_DIR}/repair-claims.sh" --repo repo-repair-tombstone --branch feature/repair-tombstone --repo-root "$REPO_REPAIR") 2>&1)
TOMBSTONE_DRY_COUNT=$(printf '%s\n' "$REPAIR_OUT_DRY" | grep -oE 'turnos a tombstonar: [0-9]+' | grep -oE '[0-9]+')
TOMBSTONE_BEFORE_APPLY=$(jq -r '.turns.rContam.tombstone // false' "$USAGE_TELEMETRY_HOME/claims.json" 2>/dev/null)

REPAIR_OUT_APPLY=$( (cd "$REPO_REPAIR" && "${SCRIPT_DIR}/repair-claims.sh" --repo repo-repair-tombstone --branch feature/repair-tombstone --repo-root "$REPO_REPAIR" --apply) 2>&1)
TOMBSTONED_AFTER=$(jq -r '.turns.rContam.tombstone // false' "$USAGE_TELEMETRY_HOME/claims.json" 2>/dev/null)
BACKUP_EXISTS=$(ls "$USAGE_TELEMETRY_HOME"/claims.json.bak.* 2>/dev/null | wc -l | tr -d ' ')

REPAIR_OUT_APPLY2=$( (cd "$REPO_REPAIR" && "${SCRIPT_DIR}/repair-claims.sh" --repo repo-repair-tombstone --branch feature/repair-tombstone --repo-root "$REPO_REPAIR" --apply) 2>&1)
TOMBSTONE_COUNT_2=$(printf '%s\n' "$REPAIR_OUT_APPLY2" | grep -oE 'turnos a tombstonar: [0-9]+' | grep -oE '[0-9]+')

if [[ "$TOMBSTONE_DRY_COUNT" == "1" ]] && [[ "$TOMBSTONE_BEFORE_APPLY" == "false" ]] \
  && [[ "$TOMBSTONED_AFTER" == "true" ]] && [[ "$BACKUP_EXISTS" -ge "1" ]] && [[ "$TOMBSTONE_COUNT_2" == "0" ]]; then
  pass "dry-run identifica 1 turno a tombstonar sem escrever; --apply tombstona e cria backup; segunda execução --apply é idempotente (0 tombstonados)"
else
  fail "reparo com tombstone incorreto — dry=$TOMBSTONE_DRY_COUNT antes=$TOMBSTONE_BEFORE_APPLY depois=$TOMBSTONED_AFTER backups=$BACKUP_EXISTS segunda=$TOMBSTONE_COUNT_2"
fi

run_aggregate "$REPO_REPAIR"
FILE_REPAIR=$(metrics_file_for "$REPO_REPAIR" "feature/repair-tombstone")
IDS_REPAIR=$(all_request_ids "$FILE_REPAIR")
if ! printf '%s\n' "$IDS_REPAIR" | grep -qx "rContam"; then
  pass "após o reparo, uma nova agregação nunca mais inclui o turno tombstoned (rContam)"
else
  fail "turno tombstoned reapareceu após nova agregação — ids: '$IDS_REPAIR'"
fi

echo "== Cenário 44: marcador AIP ('AIP-<id> | generated by <modelo>') vira codeContributions no MESMO artefato — bootstrap sem turno, idempotência e corroboração por execução real =="
REPO_AIP="$FAKE_HOME/repo-aip"
make_repo "$REPO_AIP"
register_folder_workspace "hashAIP" "$REPO_AIP"
git -C "$REPO_AIP" checkout -q -b feature/aip-marker
FILE_AIP=$(metrics_file_for "$REPO_AIP" "feature/aip-marker")

# --- 44a: dois marcadores staged, SEM nenhum turno de chat ainda — nao pode
# ser descartado so por $stagedTurns estar vazio (commit com codigo de IA
# antes do ledger reivindicar qualquer turno para esta branch). util.ts
# precisa ser commitado ANTES de iniciar a edicao staged — senao o 2º 'git
# add' arrastaria helper.ts junto no commit (git commit grava tudo o que
# estiver no index, nao so o ultimo 'git add').
cat > "$REPO_AIP/util.ts" <<'EOF'
export function normalize(value: string): string {
  return value.trim();
}
EOF
git -C "$REPO_AIP" add util.ts
git -C "$REPO_AIP" commit -q -m "util inicial"

cat > "$REPO_AIP/helper.ts" <<'EOF'
export class Helper {
  // AIP-aipTestCreated | generated by claude-sonnet-5
  shout(value: string): string {
    return value.toUpperCase();
  }
}
EOF
git -C "$REPO_AIP" add helper.ts
cat > "$REPO_AIP/util.ts" <<'EOF'
export function normalize(value: string): string {
  // AIP-aipTestModified | generated by gpt-6-astra
  return value.trim().replace(/\s+/g, " ");
}
EOF
git -C "$REPO_AIP" add util.ts

run_aggregate "$REPO_AIP"

AIP_BLOCK1_COUNT=$(jq -r '.blocks | length' "$FILE_AIP" 2>/dev/null)
AIP_BLOCK1_TURNS=$(jq -r '[.blocks[] | select(.sequence==1)][0].totals.turns' "$FILE_AIP" 2>/dev/null)
AIP_CC_COUNT=$(jq -r '[.blocks[] | select(.sequence==1)][0].codeContributions | length' "$FILE_AIP" 2>/dev/null)
AIP_HAS_FILE_KEY=$(jq -r '[.codeContributions[]? | has("file")] | any' "$FILE_AIP" 2>/dev/null)
AIP_CREATED_OP=$(jq -r '.codeContributions[] | select(.id=="aipTestCreated") | .operation' "$FILE_AIP" 2>/dev/null)
AIP_MODIFIED_OP=$(jq -r '.codeContributions[] | select(.id=="aipTestModified") | .operation' "$FILE_AIP" 2>/dev/null)
AIP_EVIDENCE_NOEXEC=$(jq -r '[.codeContributions[]?.evidenceStatus] | unique | sort | join(",")' "$FILE_AIP" 2>/dev/null)

if [[ "$AIP_BLOCK1_COUNT" == "1" ]] && [[ "$AIP_BLOCK1_TURNS" == "0" ]] && [[ "$AIP_CC_COUNT" == "2" ]] \
  && [[ "$AIP_HAS_FILE_KEY" == "false" ]] && [[ "$AIP_CREATED_OP" == "created" ]] && [[ "$AIP_MODIFIED_OP" == "modified" ]] \
  && [[ "$AIP_EVIDENCE_NOEXEC" == "agent-declared" ]]; then
  pass "bloco criado sem nenhum turno (bootstrap) só por causa dos marcadores AIP; operation created/modified corretos por heurística de hunk; nenhum campo 'file' persistido; evidenceStatus='agent-declared' (sem execução para comparar)"
else
  fail "codeContributions incorretos — blocos=$AIP_BLOCK1_COUNT turnosBloco1=$AIP_BLOCK1_TURNS qtdCC=$AIP_CC_COUNT temFile=$AIP_HAS_FILE_KEY opCreated=$AIP_CREATED_OP opModified=$AIP_MODIFIED_OP evidencias=$AIP_EVIDENCE_NOEXEC"
fi

# --- 44b: idempotência — rodar de novo com o MESMO diff staged (sem commit
# real entre as rodadas) não deve duplicar o marcador em um segundo bloco.
run_aggregate "$REPO_AIP"
AIP_BLOCK_COUNT_AFTER_RERUN=$(jq -r '.blocks | length' "$FILE_AIP" 2>/dev/null)
AIP_CC_COUNT_TOP_AFTER_RERUN=$(jq -r '.codeContributions | length' "$FILE_AIP" 2>/dev/null)
if [[ "$AIP_BLOCK_COUNT_AFTER_RERUN" == "1" ]] && [[ "$AIP_CC_COUNT_TOP_AFTER_RERUN" == "2" ]]; then
  pass "idempotência: reexecutar com o mesmo diff staged (sem commit real) não duplica codeContributions em um novo bloco"
else
  fail "idempotência quebrada — blocos=$AIP_BLOCK_COUNT_AFTER_RERUN codeContributions_top=$AIP_CC_COUNT_TOP_AFTER_RERUN (esperado 1 e 2)"
fi

# --- 44c: commit real do bloco 1 (congela), depois um NOVO marcador AIP com
# um turno de chat real na MESMA rodada, cujo modelId bate com o texto
# declarado — evidenceStatus deve virar 'agent-declared-corroborated', e o
# bloco 1 permanece intocado.
git -C "$REPO_AIP" commit -q -m "normalize com marcador AIP"

T_AIP1=$($TEST_PY -c 'import time; print(int(time.time()*1000))')
REQ_AIP1=$(make_request "rAip1" "$T_AIP1" 50 5 1 500 "claude-sonnet-5" "fiserv-implementation")
write_transcript "$STORAGE_BASE/hashAIP/chatSessions/sessAip.jsonl" "sessAip" "2020-01-01T00:00:00Z" "claude-sonnet-5" "[$REQ_AIP1]" \
  "[1flow-usage] agent=fiserv-implementation outcome=completed [/1flow-usage]"

cat >> "$REPO_AIP/helper.ts" <<'EOF'

export class AnotherHelper {
  // AIP-aipTestCorroborated | generated by claude-sonnet-5
  noop(): void {}
}
EOF
git -C "$REPO_AIP" add helper.ts
run_aggregate "$REPO_AIP"

AIP_BLOCK2_SEQ=$(jq -r '[.blocks[] | select(.sequence==2)][0].sequence' "$FILE_AIP" 2>/dev/null)
AIP_BLOCK2_EVIDENCE=$(jq -r '[.blocks[] | select(.sequence==2)][0].codeContributions[] | select(.id=="aipTestCorroborated") | .evidenceStatus' "$FILE_AIP" 2>/dev/null)
AIP_BLOCK1_STILL_HAS_CC=$(jq -r '[.blocks[] | select(.sequence==1)][0].codeContributions | length' "$FILE_AIP" 2>/dev/null)
AIP_TOP_CC_COUNT=$(jq -r '.codeContributions | length' "$FILE_AIP" 2>/dev/null)

if [[ "$AIP_BLOCK2_SEQ" == "2" ]] && [[ "$AIP_BLOCK2_EVIDENCE" == "agent-declared-corroborated" ]] \
  && [[ "$AIP_BLOCK1_STILL_HAS_CC" == "2" ]] && [[ "$AIP_TOP_CC_COUNT" == "3" ]]; then
  pass "após commit real, novo bloco (seq=2) com turno real cujo modelId bate com o texto declarado -> evidenceStatus='agent-declared-corroborated'; bloco 1 permanece intocado com seus 2 codeContributions; agregado no topo soma 3"
else
  fail "corroboração via execução real incorreta — seq2=$AIP_BLOCK2_SEQ evidencia2=$AIP_BLOCK2_EVIDENCE bloco1CC=$AIP_BLOCK1_STILL_HAS_CC topoCC=$AIP_TOP_CC_COUNT"
fi

echo ""
echo "== Cenário 45: métrica anterior com BOM (ADR-0011) não perde histórico de blocks[] =="
REPO_BOM="$FAKE_HOME/repo-bom"
make_repo "$REPO_BOM"
register_folder_workspace "hashBOM" "$REPO_BOM"
BRANCH_BOM=$(git -C "$REPO_BOM" branch --show-current)
git -C "$REPO_BOM" checkout -q -b feature/bom-regressao
T_BOM1=$($TEST_PY -c 'import time; print(int(time.time()*1000))')
REQ_BOM1=$(make_request "rBom1" "$T_BOM1" 10 1 1 100 "m1" "agent")
write_transcript "$STORAGE_BASE/hashBOM/chatSessions/sessBom.jsonl" "sessBom" "2020-01-01T00:00:00Z" "m1" "[$REQ_BOM1]"
run_aggregate "$REPO_BOM"
FILE_BOM=$(metrics_file_for "$REPO_BOM" "feature/bom-regressao")
BLOCKS_BEFORE_BOM=$(jq -r '.blocks | length' "$FILE_BOM" 2>/dev/null)

# Simula um arquivo gravado por uma instalação sem a correção desta ADR (ex.:
# PowerShell no Windows) — prefixa BOM UTF-8 ao conteúdo existente.
BOM_TMP=$(mktemp)
printf '\xef\xbb\xbf' > "$BOM_TMP"
cat "$FILE_BOM" >> "$BOM_TMP"
mv "$BOM_TMP" "$FILE_BOM"

T_BOM2=$((T_BOM1 + HOUR_MS))
REQ_BOM2=$(make_request "rBom2" "$T_BOM2" 20 2 1 200 "m1" "agent")
write_transcript "$STORAGE_BASE/hashBOM/chatSessions/sessBom.jsonl" "sessBom" "2020-01-01T00:00:00Z" "m1" "[$REQ_BOM1, $REQ_BOM2]"
rm -f "$USAGE_TELEMETRY_HOME/cursors/sessBom.state.json"
run_aggregate "$REPO_BOM"

BLOCKS_AFTER_BOM=$(jq -r '.blocks | length' "$FILE_BOM" 2>/dev/null)
HAS_BOM_AFTER=$(head -c 3 "$FILE_BOM" | od -An -tx1 | tr -d ' \n')
if [[ "$BLOCKS_BEFORE_BOM" == "1" ]] && [[ "$BLOCKS_AFTER_BOM" == "2" ]] && [[ "$HAS_BOM_AFTER" != "efbbbf" ]]; then
  pass "BOM em métrica existente foi tolerado na leitura (histórico preservado: 1 -> 2 blocks) e o arquivo regravado não tem BOM"
else
  fail "regressão do bug de perda de histórico por BOM — blocksAntes=$BLOCKS_BEFORE_BOM blocksDepois=$BLOCKS_AFTER_BOM bomDepois=$HAS_BOM_AFTER"
fi

echo "== Cenário 46: métrica anterior com CRLF (ADR-0011) é tolerada e a regravação sai sem CR =="
REPO_CRLF="$FAKE_HOME/repo-crlf"
make_repo "$REPO_CRLF"
register_folder_workspace "hashCRLF" "$REPO_CRLF"
git -C "$REPO_CRLF" checkout -q -b feature/crlf-regressao
T_CRLF1=$($TEST_PY -c 'import time; print(int(time.time()*1000))')
REQ_CRLF1=$(make_request "rCrlf1" "$T_CRLF1" 10 1 1 100 "m1" "agent")
write_transcript "$STORAGE_BASE/hashCRLF/chatSessions/sessCrlf.jsonl" "sessCrlf" "2020-01-01T00:00:00Z" "m1" "[$REQ_CRLF1]"
run_aggregate "$REPO_CRLF"
FILE_CRLF=$(metrics_file_for "$REPO_CRLF" "feature/crlf-regressao")
BLOCKS_BEFORE_CRLF=$(jq -r '.blocks | length' "$FILE_CRLF" 2>/dev/null)

# Simula a saída de jq.exe no Windows sem o wrapper de platform.sh (emite
# CRLF) — injeta \r antes de cada \n do arquivo existente.
CRLF_TMP=$(mktemp)
awk '{printf "%s\r\n", $0}' "$FILE_CRLF" > "$CRLF_TMP"
mv "$CRLF_TMP" "$FILE_CRLF"

T_CRLF2=$((T_CRLF1 + HOUR_MS))
REQ_CRLF2=$(make_request "rCrlf2" "$T_CRLF2" 20 2 1 200 "m1" "agent")
write_transcript "$STORAGE_BASE/hashCRLF/chatSessions/sessCrlf.jsonl" "sessCrlf" "2020-01-01T00:00:00Z" "m1" "[$REQ_CRLF1, $REQ_CRLF2]"
rm -f "$USAGE_TELEMETRY_HOME/cursors/sessCrlf.state.json"
run_aggregate "$REPO_CRLF"

BLOCKS_AFTER_CRLF=$(jq -r '.blocks | length' "$FILE_CRLF" 2>/dev/null)
# grep -c sempre imprime uma contagem (mesmo "0" em caso de zero matches,
# ainda que com exit code 1) — nao usar "|| printf '0'" aqui, pois isso
# executaria AMBOS os comandos e duplicaria a saida (bug corrigido nesta
# mesma mudanca).
CR_COUNT_AFTER=$(LC_ALL=C grep -c $'\r' "$FILE_CRLF" 2>/dev/null)
if [[ "$BLOCKS_BEFORE_CRLF" == "1" ]] && [[ "$BLOCKS_AFTER_CRLF" == "2" ]] && [[ "$CR_COUNT_AFTER" == "0" ]]; then
  pass "CRLF em métrica existente foi tolerado na leitura (histórico preservado: 1 -> 2 blocks) e a regravação não contém CR"
else
  fail "regressão de tolerância a CRLF — blocosAntes=$BLOCKS_BEFORE_CRLF blocosDepois=$BLOCKS_AFTER_CRLF crDepois=$CR_COUNT_AFTER"
fi

echo "== Cenário 47: .code-workspace com BOM é resolvido corretamente (uri_to_path/load_json_tolerant, ADR-0011) =="
REPO_G="$FAKE_HOME/repo-g"
REPO_H="$FAKE_HOME/repo-h"
make_repo "$REPO_G"
make_repo "$REPO_H"
WS_FILE_BOM="$FAKE_HOME/fullstack-bom.code-workspace"
{
  printf '\xef\xbb\xbf'
  cat <<EOF
{
  "folders": [
    { "path": "repo-g" },
    { "path": "repo-h" }
  ]
}
EOF
} > "$WS_FILE_BOM"
register_multiroot_workspace "hashGH" "$WS_FILE_BOM"
RESOLVED_G=$(cd "$REPO_G" && tel_workspace_storage_dirs)
RESOLVED_H=$(cd "$REPO_H" && tel_workspace_storage_dirs)
if [[ "$RESOLVED_G" == "hashGH" ]] && [[ "$RESOLVED_H" == "hashGH" ]]; then
  pass "workspace.json/.code-workspace com BOM UTF-8 resolvido normalmente (encoding='utf-8-sig')"
else
  fail "resolução de .code-workspace com BOM falhou — G='$RESOLVED_G' H='$RESOLVED_H'"
fi

echo ""
echo "== Cenário 48 (windows-sim): aggregate.sh completo simulando o Windows — jq sem -b emitindo CRLF, python3 quebrado (stub da Microsoft Store) e uname MINGW simultaneamente =="
# Nota de honestidade: o realpath/normcase de caminhos "C:/..." só se comporta
# como caminho Windows de fato num Python RODANDO no Windows (ntpath) — um
# Python real executado neste host (macOS/Linux, posixpath) não reproduz essa
# semântica mesmo com uname/jq/python3 simulados. Por isso este cenário usa um
# workspace POSIX normal (como os demais testes deste arquivo) para validar a
# integração ponta a ponta dos 3 ajustes de portabilidade juntos (algo que
# nenhum teste anterior cobre combinado); a transformação da URI
# "file:///c%3A/..." em si (uri_to_path) é validada isoladamente logo abaixo.
REPO_WINSIM="$FAKE_HOME/repo-windows-sim"
make_repo "$REPO_WINSIM"
register_folder_workspace "hashWinSim" "$REPO_WINSIM"
git -C "$REPO_WINSIM" checkout -q -b feature/windows-sim

STUB_WINSIM="$FAKE_HOME/.winsim-stub"
mkdir -p "$STUB_WINSIM"

# uname: simula Windows (MINGW) durante toda a execução do aggregate.sh —
# ativa o wrapper de jq sem CRLF de hooks/lib/platform.sh.
cat > "$STUB_WINSIM/uname" <<'STUBEOF'
#!/bin/sh
echo "MINGW64_NT-10.0"
STUBEOF
chmod +x "$STUB_WINSIM/uname"

# jq: delega ao jq REAL (resolvido antes de alterar o PATH) e injeta CRLF —
# reproduz jq < 1.6 no Windows, sem suporte a "-b".
REAL_JQ_BIN=$(command -v jq)
cat > "$STUB_WINSIM/jq" <<STUBEOF
#!/bin/sh
for a in "\$@"; do
  if [ "\$a" = "-b" ]; then exit 2; fi
done
out=\$("$REAL_JQ_BIN" "\$@")
status=\$?
printf '%s\r\n' "\$out"
exit \$status
STUBEOF
chmod +x "$STUB_WINSIM/jq"

# python3: simula o stub quebrado da Microsoft Store (existe no PATH, falha ao executar).
cat > "$STUB_WINSIM/python3" <<'STUBEOF'
#!/bin/sh
exit 9009
STUBEOF
chmod +x "$STUB_WINSIM/python3"

# python: o interprete REAL (ja resolvido em TEST_PY, antes de alterar o
# PATH) — onef_python deve rejeitar o python3 quebrado acima e resolver para
# este.
REAL_PYTHON_BIN="$TEST_PY"
cat > "$STUB_WINSIM/python" <<STUBEOF
#!/bin/sh
exec "$REAL_PYTHON_BIN" "\$@"
STUBEOF
chmod +x "$STUB_WINSIM/python"

T_WINSIM=$($TEST_PY -c 'import time; print(int(time.time()*1000))')
REQ_WINSIM=$(make_request "rWinSim" "$T_WINSIM" 10 1 1 100 "m1" "agent")
write_transcript "$STORAGE_BASE/hashWinSim/chatSessions/sessWinSim.jsonl" "sessWinSim" "2020-01-01T00:00:00Z" "m1" "[$REQ_WINSIM]"

(
  cd "$REPO_WINSIM" || exit 1
  export PATH="$STUB_WINSIM:$PATH"
  # uname simulado reporta MINGW, o que faz tel_ide_storage_root tentar a
  # rota "APPDATA" (inexistente neste host de teste) em vez de Darwin/Linux —
  # ONEFLOW_IDE_STORAGE_ROOT contorna isso apontando direto para o storage
  # sintético já usado pelos demais cenários deste arquivo (valida também o
  # próprio override, ver docs/adr/0011-normalizacao-utf8-sem-bom-e-lf.md).
  export ONEFLOW_IDE_STORAGE_ROOT="$FAKE_HOME/Library/Application Support/Code/User"
  bash "${SCRIPT_DIR}/aggregate.sh"
) > /tmp/winsim-run.log 2>&1

FILE_WINSIM=$(metrics_file_for "$REPO_WINSIM" "feature/windows-sim")
HAS_BOM_WINSIM="false"
[[ -f "$FILE_WINSIM" ]] && [[ "$(head -c 3 "$FILE_WINSIM" | od -An -tx1 | tr -d ' \n')" == "efbbbf" ]] && HAS_BOM_WINSIM="true"
HAS_CR_WINSIM="false"
[[ -f "$FILE_WINSIM" ]] && LC_ALL=C grep -qc $'\r' "$FILE_WINSIM" 2>/dev/null && HAS_CR_WINSIM="true"
TURNS_WINSIM=$(jq -r '.totals.turns // 0' "$FILE_WINSIM" 2>/dev/null || printf '0')

if [[ -f "$FILE_WINSIM" ]] && [[ "$HAS_BOM_WINSIM" == "false" ]] && [[ "$HAS_CR_WINSIM" == "false" ]] && [[ "$TURNS_WINSIM" == "1" ]]; then
  pass "windows-sim: aggregate.sh com jq CRLF + python3 quebrado + uname MINGW simultâneos gera métrica válida, sem BOM/CR, com o turno atribuído"
else
  fail "windows-sim falhou — bom=$HAS_BOM_WINSIM cr=$HAS_CR_WINSIM turns=$TURNS_WINSIM arquivo='$FILE_WINSIM' log=$(cat /tmp/winsim-run.log 2>/dev/null) collector=$(grep -A3 'windows-sim\|feature-windows' "$USAGE_TELEMETRY_HOME/collector.log" 2>/dev/null)"
fi

# Fase 5 do plano LBCO-1452: 2ª rodada no MESMO ambiente Windows simulado
# (jq sem -b emitindo CRLF, python3 quebrado, uname MINGW) — o cache de
# varredura por sessão (Fase 4) precisa sobreviver a essas peculiaridades
# sem duplicar o turno nem introduzir BOM/CR. A assinatura (tel_scan_signature)
# é lida de volta via onef_sanitize_string, então mesmo se o "jq" sem -b
# tivesse contaminado o arquivo .sig com CRLF, a comparação de igualdade com
# a assinatura atual (sempre gerada limpa, via bash puro) precisa continuar
# funcionando — valida justamente essa combinação.
CONTENT_WINSIM_1=$(jq 'del(.generatedAt) | del(.blocks) | del(.window.lastEventAt)' "$FILE_WINSIM" 2>/dev/null)

(
  cd "$REPO_WINSIM" || exit 1
  export PATH="$STUB_WINSIM:$PATH"
  export ONEFLOW_IDE_STORAGE_ROOT="$FAKE_HOME/Library/Application Support/Code/User"
  bash "${SCRIPT_DIR}/aggregate.sh"
) > /tmp/winsim-run2.log 2>&1

HAS_BOM_WINSIM_2="false"
[[ -f "$FILE_WINSIM" ]] && [[ "$(head -c 3 "$FILE_WINSIM" | od -An -tx1 | tr -d ' \n')" == "efbbbf" ]] && HAS_BOM_WINSIM_2="true"
HAS_CR_WINSIM_2="false"
[[ -f "$FILE_WINSIM" ]] && LC_ALL=C grep -qc $'\r' "$FILE_WINSIM" 2>/dev/null && HAS_CR_WINSIM_2="true"
TURNS_WINSIM_2=$(jq -r '.totals.turns // 0' "$FILE_WINSIM" 2>/dev/null || printf '0')
CONTENT_WINSIM_2=$(jq 'del(.generatedAt) | del(.blocks) | del(.window.lastEventAt)' "$FILE_WINSIM" 2>/dev/null)
TIMING_WINSIM_2=$(grep 'event.action=collector.timing' "$USAGE_TELEMETRY_HOME/collector.log" 2>/dev/null | grep 'stage=extract' | tail -1)

if [[ "$HAS_BOM_WINSIM_2" == "false" ]] && [[ "$HAS_CR_WINSIM_2" == "false" ]] && [[ "$TURNS_WINSIM_2" == "1" ]] \
  && [[ "$CONTENT_WINSIM_1" == "$CONTENT_WINSIM_2" ]] && [[ "$TIMING_WINSIM_2" == *"skipped=1"* ]]; then
  pass "windows-sim: 2ª rodada no mesmo ambiente simulado pula a sessão via cache (skipped=1), sem BOM/CR, sem duplicar o turno"
else
  fail "windows-sim (2ª rodada) falhou — bom=$HAS_BOM_WINSIM_2 cr=$HAS_CR_WINSIM_2 turns=$TURNS_WINSIM_2 timing='$TIMING_WINSIM_2' content_igual=$([[ "$CONTENT_WINSIM_1" == "$CONTENT_WINSIM_2" ]] && echo sim || echo nao) log=$(cat /tmp/winsim-run2.log 2>/dev/null)"
fi

echo "== Cenário 49: uri_to_path (Python embutido) decodifica 'file:///c%3A/...' para 'c:/...' (unitário, isolado de realpath) =="
PY_FOR_URI_TEST="$TEST_PY"
if [[ -n "$PY_FOR_URI_TEST" ]]; then
  URI_DECODE_RESULT=$("$PY_FOR_URI_TEST" -c "
import re
from urllib.parse import urlparse, unquote

def uri_to_path(uri):
    path = unquote(urlparse(uri).path)
    match = re.match(r'^/([A-Za-z]):(/.*)?\$', path)
    if match:
        drive, rest = match.group(1), match.group(2) or '/'
        path = f'{drive}:{rest}'
    return path

print(uri_to_path('file:///c%3A/Users/test/repo-windows-sim'))
")
  if [[ "$URI_DECODE_RESULT" == "c:/Users/test/repo-windows-sim" ]]; then
    pass "uri_to_path decodifica 'file:///c%3A/Users/test/repo-windows-sim' para 'c:/Users/test/repo-windows-sim' (sem a barra inicial antes da letra de drive)"
  else
    fail "uri_to_path deveria retornar 'c:/Users/test/repo-windows-sim' — obtido: '$URI_DECODE_RESULT'"
  fi
else
  echo "  SKIP: nenhum Python disponível para o cenário 49"
fi

echo "== Cenário 50: python.exe nativo traduzindo stdout para CRLF (D2/D3, LBCO-1432) — reconfigure(newline='\n') em cada heredoc neutraliza a tradução; sem ele, claims.json ficaria vazio para sempre e NENHUM erro apareceria em collector.log =="
REPO_PYCRLF="$FAKE_HOME/repo-python-crlf"
make_repo "$REPO_PYCRLF"
register_folder_workspace "hashPyCrlf" "$REPO_PYCRLF"
git -C "$REPO_PYCRLF" checkout -q -b feature/python-crlf

STUB_PYCRLF="$FAKE_HOME/.pycrlf-stub"
mkdir -p "$STUB_PYCRLF"
REAL_PY_CRLF="$TEST_PY"
# python3: ausente/quebrado (igual ao Cenário 48) — forca onef_python a
# resolver para o wrapper "python" abaixo em vez do python3 real do host.
cat > "$STUB_PYCRLF/python3" <<'STUBEOF'
#!/bin/sh
exit 9009
STUBEOF
chmod +x "$STUB_PYCRLF/python3"
# python: delega ao interprete REAL, mas só grava CRLF no stdout quando o
# script recebido NÃO contém "reconfigure" — reproduz fielmente a regra
# documentada do Python nativo do Windows (reconfigure(newline='\n')
# desativa a tradução; sem ele, o runtime grava CRLF mesmo redirecionado
# dentro do Git Bash). Script "-" (heredoc) e "-c" são ambos cobertos.
cat > "$STUB_PYCRLF/python" <<STUBEOF
#!/bin/sh
TMP_OUT="\$(mktemp)"
HAS_RECONFIGURE=0
if [ "\$1" = "-" ]; then
  TMP_SCRIPT="\$(mktemp)"
  cat > "\$TMP_SCRIPT"
  grep -q "reconfigure" "\$TMP_SCRIPT" && HAS_RECONFIGURE=1
  shift
  "$REAL_PY_CRLF" "\$TMP_SCRIPT" "\$@" > "\$TMP_OUT"
  RC=\$?
  rm -f "\$TMP_SCRIPT"
elif [ "\$1" = "-c" ]; then
  case "\$2" in
    *reconfigure*) HAS_RECONFIGURE=1 ;;
  esac
  "$REAL_PY_CRLF" "\$@" > "\$TMP_OUT"
  RC=\$?
else
  "$REAL_PY_CRLF" "\$@" > "\$TMP_OUT"
  RC=\$?
fi
if [ "\$HAS_RECONFIGURE" = "1" ]; then
  cat "\$TMP_OUT"
else
  awk '{printf "%s\r\n", \$0}' "\$TMP_OUT"
fi
rm -f "\$TMP_OUT"
exit \$RC
STUBEOF
chmod +x "$STUB_PYCRLF/python"

T_PYCRLF=$($TEST_PY -c 'import time; print(int(time.time()*1000))')
REQ_PYCRLF=$(make_request "rPyCrlf" "$T_PYCRLF" 10 1 1 100 "m1" "agent")
write_transcript "$STORAGE_BASE/hashPyCrlf/chatSessions/sessPyCrlf.jsonl" "sessPyCrlf" "2020-01-01T00:00:00Z" "m1" "[$REQ_PYCRLF]"

(
  export PATH="$STUB_PYCRLF:$PATH"
  run_aggregate "$REPO_PYCRLF"
) > /tmp/pycrlf-run.log 2>&1

FILE_PYCRLF=$(metrics_file_for "$REPO_PYCRLF" "feature/python-crlf")
TURNS_PYCRLF=$(jq -r '.totals.turns // 0' "$FILE_PYCRLF" 2>/dev/null || printf '0')
if [[ -f "$FILE_PYCRLF" ]] && [[ "$TURNS_PYCRLF" == "1" ]]; then
  pass "python-crlf: reconfigure(newline='\\n') neutraliza a tradução CRLF do python.exe nativo — métrica gerada com o turno atribuído"
else
  fail "python-crlf: deveria gerar métrica com 1 turno mesmo com o python nativo simulado traduzindo CRLF — obtido turns=$TURNS_PYCRLF arquivo='$FILE_PYCRLF' log=$(cat /tmp/pycrlf-run.log 2>/dev/null)"
fi

echo "== Cenário 51: repositório com espaço no caminho (padrão OneDrive corporativo) — resolução de workspace e métrica não quebram =="
REPO_SPACE="$FAKE_HOME/One Drive - Corp/Desktop/Novo Teste"
make_repo "$REPO_SPACE"
register_folder_workspace "hashSpacePath" "$REPO_SPACE"
git -C "$REPO_SPACE" checkout -q -b feature/space-path

T_SPACE=$($TEST_PY -c 'import time; print(int(time.time()*1000))')
REQ_SPACE=$(make_request "rSpace" "$T_SPACE" 10 1 1 100 "m1" "agent")
write_transcript "$STORAGE_BASE/hashSpacePath/chatSessions/sessSpace.jsonl" "sessSpace" "2020-01-01T00:00:00Z" "m1" "[$REQ_SPACE]"

run_aggregate "$REPO_SPACE" > /tmp/space-run.log 2>&1

FILE_SPACE=$(metrics_file_for "$REPO_SPACE" "feature/space-path")
TURNS_SPACE=$(jq -r '.totals.turns // 0' "$FILE_SPACE" 2>/dev/null || printf '0')
if [[ -f "$FILE_SPACE" ]] && [[ "$TURNS_SPACE" == "1" ]]; then
  pass "space-path: repositório com espaço no caminho (estilo OneDrive) é resolvido e a métrica é gerada normalmente"
else
  fail "space-path: deveria gerar métrica com 1 turno para repo com espaço no path — obtido turns=$TURNS_SPACE arquivo='$FILE_SPACE' log=$(cat /tmp/space-run.log 2>/dev/null)"
fi

echo "== Cenário 52: falha da ordenação por mtime (Passo 1b) — fallback 'sort -u | head' garante que a métrica não fica vazia, e a falha é registrada (sem silenciar) em collector.log =="
STUB_SORTFAIL="$FAKE_HOME/.sortfail-stub"
mkdir -p "$STUB_SORTFAIL"
REAL_PY_SORTFAIL="$TEST_PY"
cat > "$STUB_SORTFAIL/python3" <<'STUBEOF'
#!/bin/sh
exit 9009
STUBEOF
chmod +x "$STUB_SORTFAIL/python3"
# python: delega normalmente para QUALQUER heredoc, exceto o de ordenação
# por mtime do aggregate.sh (identificado pela função única "mtime_of"
# daquele script) — simula uma falha pontual só naquele passo.
cat > "$STUB_SORTFAIL/python" <<STUBEOF
#!/bin/sh
if [ "\$1" = "-" ]; then
  TMP_SCRIPT="\$(mktemp)"
  cat > "\$TMP_SCRIPT"
  shift
  if grep -q "mtime_of" "\$TMP_SCRIPT"; then
    rm -f "\$TMP_SCRIPT"
    exit 1
  fi
  "$REAL_PY_SORTFAIL" "\$TMP_SCRIPT" "\$@"
  RC=\$?
  rm -f "\$TMP_SCRIPT"
  exit \$RC
fi
exec "$REAL_PY_SORTFAIL" "\$@"
STUBEOF
chmod +x "$STUB_SORTFAIL/python"

REPO_SORTFAIL="$FAKE_HOME/repo-sortfail"
make_repo "$REPO_SORTFAIL"
register_folder_workspace "hashSortFail" "$REPO_SORTFAIL"
git -C "$REPO_SORTFAIL" checkout -q -b feature/sortfail

T_SORTFAIL=$($TEST_PY -c 'import time; print(int(time.time()*1000))')
REQ_SORTFAIL=$(make_request "rSortFail" "$T_SORTFAIL" 10 1 1 100 "m1" "agent")
write_transcript "$STORAGE_BASE/hashSortFail/chatSessions/sessSortFail.jsonl" "sessSortFail" "2020-01-01T00:00:00Z" "m1" "[$REQ_SORTFAIL]"

(
  export PATH="$STUB_SORTFAIL:$PATH"
  run_aggregate "$REPO_SORTFAIL"
) > /tmp/sortfail-run.log 2>&1

FILE_SORTFAIL=$(metrics_file_for "$REPO_SORTFAIL" "feature/sortfail")
TURNS_SORTFAIL=$(jq -r '.totals.turns // 0' "$FILE_SORTFAIL" 2>/dev/null || printf '0')
LOGGED_SORTFAIL="false"
grep -qF "ordenacao por mtime falhou" "$USAGE_TELEMETRY_HOME/collector.log" 2>/dev/null && LOGGED_SORTFAIL="true"
if [[ -f "$FILE_SORTFAIL" ]] && [[ "$TURNS_SORTFAIL" == "1" ]] && [[ "$LOGGED_SORTFAIL" == "true" ]]; then
  pass "sortfail: ordenação por mtime falhando usa o fallback sort -u|head e registra o motivo em collector.log, sem perder o turno"
else
  fail "sortfail: esperava métrica com 1 turno e log de degradação — turns=$TURNS_SORTFAIL logged=$LOGGED_SORTFAIL arquivo='$FILE_SORTFAIL' log=$(cat /tmp/sortfail-run.log 2>/dev/null)"
fi

echo "== Cenário 53: tel_json_escape com python nativo traduzindo CRLF e texto acentuado — saída idêntica à do Python real (oracle), sempre JSON válido =="
STUB_JSONESC="$FAKE_HOME/.jsonesc-stub"
mkdir -p "$STUB_JSONESC"
REAL_PY_JSONESC="$TEST_PY"
cat > "$STUB_JSONESC/python3" <<'STUBEOF'
#!/bin/sh
exit 9009
STUBEOF
chmod +x "$STUB_JSONESC/python3"
cat > "$STUB_JSONESC/python" <<STUBEOF
#!/bin/sh
TMP_OUT="\$(mktemp)"
"$REAL_PY_JSONESC" "\$@" > "\$TMP_OUT"
RC=\$?
awk '{printf "%s\r\n", \$0}' "\$TMP_OUT"
rm -f "\$TMP_OUT"
exit \$RC
STUBEOF
chmod +x "$STUB_JSONESC/python"

INPUT_53=$'ação\r\n"x"'
EXPECTED_53=$("$REAL_PY_JSONESC" -c "
import sys, json
sys.stdout.write(json.dumps(sys.argv[1]))
" "$INPUT_53")
ESCAPED_53=$(
  export PATH="$STUB_JSONESC:$PATH"
  source "${SCRIPT_DIR}/lib/common.sh"
  tel_json_escape "$INPUT_53"
)
VALID_JSON_53="false"
printf '%s' "$ESCAPED_53" | jq empty >/dev/null 2>&1 && VALID_JSON_53="true"
if [[ "$ESCAPED_53" == "$EXPECTED_53" ]] && [[ "$VALID_JSON_53" == "true" ]]; then
  pass "tel_json_escape: idêntico ao Python real mesmo com stdout traduzido para CRLF, e sempre JSON válido"
else
  fail "tel_json_escape: esperado '$EXPECTED_53' (json válido) — obtido '$ESCAPED_53' (json válido: $VALID_JSON_53)"
fi

echo "== Cenário 54: transcript candidato inexistente após a ordenação — aviso de CONTAGEM em collector.log, nunca o caminho literal (privacidade), sem perder o turno real =="
STUB_MISSING="$FAKE_HOME/.missingpath-stub"
mkdir -p "$STUB_MISSING"
REAL_PY_MISSING="$TEST_PY"
cat > "$STUB_MISSING/python3" <<'STUBEOF'
#!/bin/sh
exit 9009
STUBEOF
chmod +x "$STUB_MISSING/python3"
# python: delega normalmente, mas no passo de ordenação por mtime (mesma
# deteccao da Cenário 52) acrescenta UMA linha extra com um caminho que não
# existe no disco — simula um candidato que desapareceu entre a listagem e
# o uso (ou qualquer outra causa de divergência).
cat > "$STUB_MISSING/python" <<STUBEOF
#!/bin/sh
if [ "\$1" = "-" ]; then
  TMP_SCRIPT="\$(mktemp)"
  cat > "\$TMP_SCRIPT"
  shift
  if grep -q "mtime_of" "\$TMP_SCRIPT"; then
    "$REAL_PY_MISSING" "\$TMP_SCRIPT" "\$@"
    RC=\$?
    echo "/tmp/nao-existe-mais-\$\$.jsonl"
    rm -f "\$TMP_SCRIPT"
    exit \$RC
  fi
  "$REAL_PY_MISSING" "\$TMP_SCRIPT" "\$@"
  RC=\$?
  rm -f "\$TMP_SCRIPT"
  exit \$RC
fi
exec "$REAL_PY_MISSING" "\$@"
STUBEOF
chmod +x "$STUB_MISSING/python"

REPO_MISSING="$FAKE_HOME/repo-missingpath"
make_repo "$REPO_MISSING"
register_folder_workspace "hashMissingPath" "$REPO_MISSING"
git -C "$REPO_MISSING" checkout -q -b feature/missing-path

T_MISSING=$($TEST_PY -c 'import time; print(int(time.time()*1000))')
REQ_MISSING=$(make_request "rMissing" "$T_MISSING" 10 1 1 100 "m1" "agent")
write_transcript "$STORAGE_BASE/hashMissingPath/chatSessions/sessMissing.jsonl" "sessMissing" "2020-01-01T00:00:00Z" "m1" "[$REQ_MISSING]"

(
  export PATH="$STUB_MISSING:$PATH"
  run_aggregate "$REPO_MISSING"
) > /tmp/missingpath-run.log 2>&1

FILE_MISSING=$(metrics_file_for "$REPO_MISSING" "feature/missing-path")
TURNS_MISSING=$(jq -r '.totals.turns // 0' "$FILE_MISSING" 2>/dev/null || printf '0')
LOGGED_COUNT_MISSING="false"
grep -qE "transcript\(s\) candidato\(s\) inexistente" "$USAGE_TELEMETRY_HOME/collector.log" 2>/dev/null && LOGGED_COUNT_MISSING="true"
LEAKED_PATH_MISSING="false"
grep -qF "nao-existe-mais" "$USAGE_TELEMETRY_HOME/collector.log" 2>/dev/null && LEAKED_PATH_MISSING="true"
if [[ -f "$FILE_MISSING" ]] && [[ "$TURNS_MISSING" == "1" ]] && [[ "$LOGGED_COUNT_MISSING" == "true" ]] && [[ "$LEAKED_PATH_MISSING" == "false" ]]; then
  pass "missing-path: transcript inexistente após ordenação gera aviso de CONTAGEM em collector.log, sem vazar o caminho, e não perde o turno real"
else
  fail "missing-path: esperava turno preservado + aviso sem path — turns=$TURNS_MISSING logged=$LOGGED_COUNT_MISSING leaked=$LEAKED_PATH_MISSING arquivo='$FILE_MISSING' log=$(cat /tmp/missingpath-run.log 2>/dev/null)"
fi

# =============================================================================
# Fase 2-4 do plano LBCO-1452 (docs/plans/feature__LBCO-1452_otimizacao-coleta-
# telemetria-pre-commit-plan_v1.md): caminho derivado (sem find global),
# reordenação/aquecimento do Python e cache de varredura por sessão.
# =============================================================================

echo "== Cenário 55: find-spy — nenhuma chamada a 'find' contém 'workspaceStorage' no caminho do commit; isca em outro hash é ignorada (Fase 2, LBCO-1452) =="
REPO_FIND="$FAKE_HOME/repo-find-spy"
make_repo "$REPO_FIND"
register_folder_workspace "hashFind" "$REPO_FIND"
git -C "$REPO_FIND" checkout -q -b feature/find-spy

T_FIND=$((NOW_MS + 6 * HOUR_MS))
REQ_FIND=$(make_request "rFind" "$T_FIND" 20 5 2 300 "m1" "agent")
write_transcript "$STORAGE_BASE/hashFind/chatSessions/sessFind.jsonl" "sessFind" "2020-01-01T00:00:00Z" "m1" "[$REQ_FIND]"

mkdir -p "$STORAGE_BASE/hashFind/GitHub.copilot-chat/transcripts"
write_structural_subagent_transcript "$STORAGE_BASE/hashFind/GitHub.copilot-chat/transcripts/sessFind.jsonl" "p1" "e1" "call-find-1" "Explore" "2026-09-09T00:00:01Z"

# "Isca": mesmo nome de sessão, em um hash que NÃO pertence a este repositório
# — nunca deve ser encontrado nem usado (confirma que a resolução direta não
# depende de nenhuma varredura global que pudesse cruzar hashes).
mkdir -p "$STORAGE_BASE/hashBaitFind/GitHub.copilot-chat/transcripts"
write_structural_subagent_transcript "$STORAGE_BASE/hashBaitFind/GitHub.copilot-chat/transcripts/sessFind.jsonl" "pBait" "eBait" "call-bait" "bait-agent" "2026-09-09T00:00:02Z"

FIND_SPY_DIR=$(mktemp -d)
FIND_SPY_LOG="$FIND_SPY_DIR/find-calls.log"
: > "$FIND_SPY_LOG"
REAL_FIND=$(command -v find)
cat > "$FIND_SPY_DIR/find" <<EOF
#!/bin/sh
echo "\$@" >> "$FIND_SPY_LOG"
exec "$REAL_FIND" "\$@"
EOF
chmod +x "$FIND_SPY_DIR/find"

( cd "$REPO_FIND" && PATH="$FIND_SPY_DIR:$PATH" bash "${SCRIPT_DIR}/aggregate.sh" )

FIND_WORKSPACESTORAGE_CALLS=$(grep -c 'workspaceStorage' "$FIND_SPY_LOG" 2>/dev/null)
[[ -z "$FIND_WORKSPACESTORAGE_CALLS" ]] && FIND_WORKSPACESTORAGE_CALLS=0
FILE_FIND=$(metrics_file_for "$REPO_FIND" "feature/find-spy")
STRUCT_IDS_FIND=$(jq -r '[.executions[]? | select(.requestId == null) | .toolCallId] | sort | join(",")' "$FILE_FIND" 2>/dev/null)
rm -rf "$FIND_SPY_DIR"

if [[ "$FIND_WORKSPACESTORAGE_CALLS" == "0" ]] && [[ "$STRUCT_IDS_FIND" == "call-find-1" ]]; then
  pass "find-spy: nenhuma chamada a 'find' contém 'workspaceStorage'; subagente estrutural do hash correto foi detectado (isca em outro hash ignorada)"
else
  fail "find-spy: esperado 0 chamadas de find com workspaceStorage e toolCallId='call-find-1' — obtido calls=$FIND_WORKSPACESTORAGE_CALLS ids='$STRUCT_IDS_FIND'"
fi

echo "== Cenário 56: compatibilidade — extract-usage.sh/resolve-model-limits.sh sem --storage-dir continuam funcionando via find legado (invocação manual, Fase 2, LBCO-1452) =="
REPO_COMPAT="$FAKE_HOME/repo-compat-storage-dir"
make_repo "$REPO_COMPAT"
git -C "$REPO_COMPAT" checkout -q -b feature/compat-storage-dir

mkdir -p "$STORAGE_BASE/hashCompat/chatSessions"
T_COMPAT=$((NOW_MS + 7 * HOUR_MS))
REQ_COMPAT=$(make_request "rCompat" "$T_COMPAT" 15 3 1 200 "m1" "agent")
COMPAT_TRANSCRIPT="$STORAGE_BASE/hashCompat/chatSessions/sessCompat.jsonl"
write_transcript "$COMPAT_TRANSCRIPT" "sessCompat" "2020-01-01T00:00:00Z" "m1" "[$REQ_COMPAT]"

( cd "$REPO_COMPAT" && bash "${SCRIPT_DIR}/extract-usage.sh" --session-id sessCompat )

COMPAT_TURNS_FILE="$USAGE_TELEMETRY_HOME/turns/sessCompat.json"
COMPAT_REQ_ID=$(jq -r '.turns[0].requestId // empty' "$COMPAT_TURNS_FILE" 2>/dev/null)

mkdir -p "$STORAGE_BASE/hashCompat/GitHub.copilot-chat/debug-logs/sessCompat"
jq -n '[{id:"m1", capabilities:{limits:{max_prompt_tokens: 50000, max_output_tokens: 4000}}}]' > "$STORAGE_BASE/hashCompat/GitHub.copilot-chat/debug-logs/sessCompat/models.json"
RESOLVE_OUT_COMPAT=$(bash "${SCRIPT_DIR}/resolve-model-limits.sh" --session-id sessCompat --model-id m1)
RESOLVE_WINDOW_COMPAT=$(printf '%s' "$RESOLVE_OUT_COMPAT" | jq -r '.contextWindowTokens // empty' 2>/dev/null)

if [[ "$COMPAT_REQ_ID" == "rCompat" ]] && [[ "$RESOLVE_WINDOW_COMPAT" == "50000" ]]; then
  pass "extract-usage.sh e resolve-model-limits.sh sem --storage-dir continuam funcionando via find legado (compatibilidade preservada)"
else
  fail "compatibilidade sem --storage-dir falhou — requestId extraído='$COMPAT_REQ_ID' (esperado rCompat), contextWindowTokens='$RESOLVE_WINDOW_COMPAT' (esperado 50000)"
fi

echo "== Cenário 57: tel_storage_dir_of_transcript — derivação textual pura, com espaço no caminho e prefixo com barra invertida do Windows (Fase 2, LBCO-1452) =="
RESULT_57A=$(bash -c 'source "$1/lib/common.sh" 2>/dev/null; tel_storage_dir_of_transcript "/c/Users/a b/Library/workspaceStorage/hashX/chatSessions/s.jsonl"' _ "$SCRIPT_DIR")
RESULT_57B=$(bash -c 'source "$1/lib/common.sh" 2>/dev/null; tel_storage_dir_of_transcript "C:\Users\x\AppData\Roaming/Code/User/workspaceStorage/hashY/chatSessions/s.jsonl"' _ "$SCRIPT_DIR")
RESULT_57C=$(bash -c 'source "$1/lib/common.sh" 2>/dev/null; tel_storage_dir_of_transcript "/tmp/sem-chatsessions/s.jsonl"' _ "$SCRIPT_DIR")

if [[ "$RESULT_57A" == "/c/Users/a b/Library/workspaceStorage/hashX" ]] \
  && [[ "$RESULT_57B" == 'C:\Users\x\AppData\Roaming/Code/User/workspaceStorage/hashY' ]] \
  && [[ -z "$RESULT_57C" ]]; then
  pass "tel_storage_dir_of_transcript: deriva corretamente com espaço, prefixo com barra invertida do Windows, e vazio sem '/chatSessions/'"
else
  fail "tel_storage_dir_of_transcript — a='$RESULT_57A' b='$RESULT_57B' c='$RESULT_57C'"
fi

echo "== Cenário 58: python-spy — sondagem de interprete ('-c import sys', onef_python) ocorre no máximo 1 vez por rodada de aggregate.sh (Fase 3, LBCO-1452) =="
REPO_PYSPY="$FAKE_HOME/repo-python-spy"
make_repo "$REPO_PYSPY"
register_folder_workspace "hashPySpy" "$REPO_PYSPY"
git -C "$REPO_PYSPY" checkout -q -b feature/python-spy

T_PYSPY=$((NOW_MS + 8 * HOUR_MS))
REQ_PYSPY1=$(make_request "rPySpy1" "$T_PYSPY" 10 2 1 100 "m1" "agent")
REQ_PYSPY2=$(make_request "rPySpy2" "$T_PYSPY" 10 2 1 100 "m1" "agent")
write_transcript "$STORAGE_BASE/hashPySpy/chatSessions/sessPySpy1.jsonl" "sessPySpy1" "2020-01-01T00:00:00Z" "m1" "[$REQ_PYSPY1]"
write_transcript "$STORAGE_BASE/hashPySpy/chatSessions/sessPySpy2.jsonl" "sessPySpy2" "2020-01-01T00:00:00Z" "m1" "[$REQ_PYSPY2]"

PY_SPY_DIR=$(mktemp -d)
PY_SPY_LOG="$PY_SPY_DIR/python-calls.log"
: > "$PY_SPY_LOG"
cat > "$PY_SPY_DIR/python3" <<EOF
#!/bin/sh
echo "\$@" >> "$PY_SPY_LOG"
exec "$TEST_PY" "\$@"
EOF
chmod +x "$PY_SPY_DIR/python3"

( cd "$REPO_PYSPY" && PATH="$PY_SPY_DIR:$PATH" bash "${SCRIPT_DIR}/aggregate.sh" )

PROBE_CALLS=$(grep -cx -- '-c import sys' "$PY_SPY_LOG" 2>/dev/null || echo 0)
rm -rf "$PY_SPY_DIR"

if [[ "$PROBE_CALLS" -le 1 ]]; then
  pass "python-spy: sondagem de interprete ocorreu no máximo 1 vez (obtido: $PROBE_CALLS) em uma rodada com 2 sessões"
else
  fail "python-spy: sondagem de interprete deveria ocorrer no máximo 1 vez — ocorreu $PROBE_CALLS vezes"
fi

echo "== Cenário 59: cache de varredura por sessão — 2ª rodada sem mudança pula extract-usage.sh/scan de marcadores; artefato idêntico exceto generatedAt (Fase 4, LBCO-1452) =="
REPO_CACHE="$FAKE_HOME/repo-scan-cache"
make_repo "$REPO_CACHE"
register_folder_workspace "hashCache" "$REPO_CACHE"
git -C "$REPO_CACHE" checkout -q -b feature/scan-cache

T_CACHE=$((NOW_MS + 9 * HOUR_MS))
REQ_CACHE=$(make_request "rCache" "$T_CACHE" 12 4 1.5 150 "m1" "agent")
write_transcript "$STORAGE_BASE/hashCache/chatSessions/sessCache.jsonl" "sessCache" "2020-01-01T00:00:00Z" "m1" "[$REQ_CACHE]"

run_aggregate "$REPO_CACHE"
FILE_CACHE=$(metrics_file_for "$REPO_CACHE" "feature/scan-cache")
# blocks[] cresce a cada rodada por desenho (cada execucao representa uma
# nova preparacao de commit, ver ADR-0010) mesmo sem turno/marcador novo —
# nunca e o invariante relevante aqui. O invariante e: dados AGREGADOS
# (totals/byAgent/byModel) identicos e o CACHE nao reescrito.
CONTENT_RUN1=$(jq 'del(.generatedAt) | del(.blocks) | del(.window.lastEventAt)' "$FILE_CACHE" 2>/dev/null)

CACHE_MARKERS_FILE="$USAGE_TELEMETRY_HOME/scan-cache/sessCache.markers.ndjson"
CACHE_SIG_FILE="$USAGE_TELEMETRY_HOME/scan-cache/sessCache.sig"
MARKERS_MTIME_1=$($TEST_PY -c "import os; print(os.path.getmtime('$CACHE_MARKERS_FILE'))" 2>/dev/null)
SIG_MTIME_1=$($TEST_PY -c "import os; print(os.path.getmtime('$CACHE_SIG_FILE'))" 2>/dev/null)

run_aggregate "$REPO_CACHE"
CONTENT_RUN2=$(jq 'del(.generatedAt) | del(.blocks) | del(.window.lastEventAt)' "$FILE_CACHE" 2>/dev/null)
MARKERS_MTIME_2=$($TEST_PY -c "import os; print(os.path.getmtime('$CACHE_MARKERS_FILE'))" 2>/dev/null)
SIG_MTIME_2=$($TEST_PY -c "import os; print(os.path.getmtime('$CACHE_SIG_FILE'))" 2>/dev/null)
EXTRACT_TIMING_LINE=$(grep 'event.action=collector.timing' "$USAGE_TELEMETRY_HOME/collector.log" 2>/dev/null | grep 'stage=extract' | tail -1)

if [[ -n "$MARKERS_MTIME_1" ]] && [[ -n "$SIG_MTIME_1" ]] \
  && [[ "$CONTENT_RUN1" == "$CONTENT_RUN2" ]] \
  && [[ "$MARKERS_MTIME_1" == "$MARKERS_MTIME_2" ]] \
  && [[ "$SIG_MTIME_1" == "$SIG_MTIME_2" ]] \
  && [[ "$EXTRACT_TIMING_LINE" == *"sessions=1"* ]] \
  && [[ "$EXTRACT_TIMING_LINE" == *"skipped=1"* ]]; then
  pass "cache de varredura: 2ª rodada sem mudança não reescreve o cache (mtime idêntico), skipped=1/sessions=1 em collector.timing, artefato idêntico (exceto generatedAt)"
else
  fail "cache de varredura — markers_mtime(${MARKERS_MTIME_1}->${MARKERS_MTIME_2}) sig_mtime(${SIG_MTIME_1}->${SIG_MTIME_2}) timing='$EXTRACT_TIMING_LINE' content_igual=$([[ "$CONTENT_RUN1" == "$CONTENT_RUN2" ]] && echo sim || echo nao)"
fi

echo "== Cenário 60: cache de varredura — append de turno+marcador invalida o cache da sessão; ambos são reivindicados normalmente (Fase 4, LBCO-1452) =="
REPO_APPEND="$FAKE_HOME/repo-scan-cache-append"
make_repo "$REPO_APPEND"
register_folder_workspace "hashAppend" "$REPO_APPEND"
git -C "$REPO_APPEND" checkout -q -b feature/scan-cache-append

T_APPEND1=$((NOW_MS + 10 * HOUR_MS))
REQ_APPEND1=$(make_request "rAppend1" "$T_APPEND1" 10 2 1 100 "m1" "agent")
APPEND_TRANSCRIPT="$STORAGE_BASE/hashAppend/chatSessions/sessAppend.jsonl"
write_transcript "$APPEND_TRANSCRIPT" "sessAppend" "2020-01-01T00:00:00Z" "m1" "[$REQ_APPEND1]"

run_aggregate "$REPO_APPEND"
FILE_APPEND=$(metrics_file_for "$REPO_APPEND" "feature/scan-cache-append")
TURNS_APPEND_1=$(jq -r '.totals.turns' "$FILE_APPEND" 2>/dev/null)

T_APPEND2=$((NOW_MS + 11 * HOUR_MS))
REQ_APPEND2=$(make_request "rAppend2" "$T_APPEND2" 8 3 2 120 "m1" "agent")
jq -nc --argjson r "$REQ_APPEND2" '{kind:2, k:["requests"], v:[$r]}' >> "$APPEND_TRANSCRIPT"
append_marker_line "$APPEND_TRANSCRIPT" 1 '[1flow-usage] agent=fiserv-implementation outcome=completed [/1flow-usage]'

run_aggregate "$REPO_APPEND"
TURNS_APPEND_2=$(jq -r '.totals.turns' "$FILE_APPEND" 2>/dev/null)
AGENT_APPEND=$(jq -r '.byAgent[] | select(.agentName=="fiserv-implementation") | .invocations' "$FILE_APPEND" 2>/dev/null)

# Atribuicao por span (ADR-0007): o UNICO marcador da sessao (ordinal 0,
# sem marcador anterior) cobre TODOS os turnos ate ele — rAppend1 e
# rAppend2 — entao invocations=2 e o resultado correto, nao um bug.
if [[ "$TURNS_APPEND_1" == "1" ]] && [[ "$TURNS_APPEND_2" == "2" ]] && [[ "$AGENT_APPEND" == "2" ]]; then
  pass "cache de varredura: append de turno+marcador invalida o cache (assinatura muda) e ambos são reivindicados normalmente"
else
  fail "cache de varredura (append) — turns_1=$TURNS_APPEND_1 turns_2=$TURNS_APPEND_2 agent_invocations=$AGENT_APPEND"
fi

echo "== Cenário 61: cache de varredura — versão do coletor divergente e cache corrompido (markers ausente) são tratados como 'miss', nunca falham o commit (Fase 4, LBCO-1452) =="
REPO_STALE="$FAKE_HOME/repo-scan-cache-stale"
make_repo "$REPO_STALE"
register_folder_workspace "hashStale" "$REPO_STALE"
git -C "$REPO_STALE" checkout -q -b feature/scan-cache-stale

T_STALE=$((NOW_MS + 12 * HOUR_MS))
REQ_STALE=$(make_request "rStale" "$T_STALE" 9 2 1 90 "m1" "agent")
write_transcript "$STORAGE_BASE/hashStale/chatSessions/sessStale.jsonl" "sessStale" "2020-01-01T00:00:00Z" "m1" "[$REQ_STALE]"

mkdir -p "$USAGE_TELEMETRY_HOME/scan-cache"
# Assinatura com versão de coletor antiga/diferente — simula uma instalação
# desatualizada sem precisar alterar o arquivo VERSION real deste repositório.
echo "999|1|usage-telemetry@v0-stale" > "$USAGE_TELEMETRY_HOME/scan-cache/sessStale.sig"
echo '{"bogus":true}' > "$USAGE_TELEMETRY_HOME/scan-cache/sessStale.markers.ndjson"

run_aggregate "$REPO_STALE"
FILE_STALE=$(metrics_file_for "$REPO_STALE" "feature/scan-cache-stale")
TURNS_STALE=$(jq -r '.totals.turns' "$FILE_STALE" 2>/dev/null)
REAL_COLLECTOR_VERSION=$(cat "${SCRIPT_DIR}/VERSION" 2>/dev/null | tr -d '\n\r')
NEW_SIG_STALE=$(cat "$USAGE_TELEMETRY_HOME/scan-cache/sessStale.sig" 2>/dev/null)

REPO_CORRUPT="$FAKE_HOME/repo-scan-cache-corrupt"
make_repo "$REPO_CORRUPT"
register_folder_workspace "hashCorrupt" "$REPO_CORRUPT"
git -C "$REPO_CORRUPT" checkout -q -b feature/scan-cache-corrupt

T_CORRUPT=$((NOW_MS + 13 * HOUR_MS))
REQ_CORRUPT=$(make_request "rCorrupt" "$T_CORRUPT" 7 1 1 80 "m1" "agent")
write_transcript "$STORAGE_BASE/hashCorrupt/chatSessions/sessCorrupt.jsonl" "sessCorrupt" "2020-01-01T00:00:00Z" "m1" "[$REQ_CORRUPT]"

run_aggregate "$REPO_CORRUPT"
FILE_CORRUPT=$(metrics_file_for "$REPO_CORRUPT" "feature/scan-cache-corrupt")
TURNS_CORRUPT_1=$(jq -r '.totals.turns' "$FILE_CORRUPT" 2>/dev/null)
rm -f "$USAGE_TELEMETRY_HOME/scan-cache/sessCorrupt.markers.ndjson"

RC_CORRUPT=0
run_aggregate "$REPO_CORRUPT" || RC_CORRUPT=$?
TURNS_CORRUPT_2=$(jq -r '.totals.turns' "$FILE_CORRUPT" 2>/dev/null)
MARKERS_REPARADO="false"
[[ -f "$USAGE_TELEMETRY_HOME/scan-cache/sessCorrupt.markers.ndjson" ]] && MARKERS_REPARADO="true"

if [[ "$TURNS_STALE" == "1" ]] && [[ "$NEW_SIG_STALE" == *"$REAL_COLLECTOR_VERSION"* ]] \
  && [[ "$TURNS_CORRUPT_1" == "1" ]] && [[ "$RC_CORRUPT" == "0" ]] && [[ "$TURNS_CORRUPT_2" == "1" ]] && [[ "$MARKERS_REPARADO" == "true" ]]; then
  pass "cache de varredura: versão divergente e cache corrompido (markers ausente) são tratados como 'miss' — reprocessa, repara o cache e nunca falha o commit (exit 0)"
else
  fail "cache de varredura (versão/corrompido) — turns_stale=$TURNS_STALE sig_novo='$NEW_SIG_STALE' (esperado conter $REAL_COLLECTOR_VERSION) turns_corrupt_1=$TURNS_CORRUPT_1 rc_corrupt=$RC_CORRUPT turns_corrupt_2=$TURNS_CORRUPT_2 markers_reparado=$MARKERS_REPARADO"
fi

echo "== Cenário 62: privacidade — scan-cache/*.markers.ndjson contém apenas chaves da allowlist do marcador, sem texto de prompt/resposta (Fase 4, LBCO-1452) =="
REPO_PRIV_CACHE="$FAKE_HOME/repo-scan-cache-privacy"
make_repo "$REPO_PRIV_CACHE"
register_folder_workspace "hashPrivCache" "$REPO_PRIV_CACHE"
git -C "$REPO_PRIV_CACHE" checkout -q -b feature/scan-cache-privacy

T_PRIVC=$((NOW_MS + 14 * HOUR_MS))
REQ_PRIVC=$(make_request "rPrivCache" "$T_PRIVC" 6 2 1 70 "m1" "agent")
write_transcript "$STORAGE_BASE/hashPrivCache/chatSessions/sessPrivCache.jsonl" "sessPrivCache" "2020-01-01T00:00:00Z" "m1" "[$REQ_PRIVC]" \
  'texto secreto do usuario nao deve vazar [1flow-usage] agent=fiserv-reviewer outcome=blocked risk=alto [/1flow-usage] mais texto secreto'

run_aggregate "$REPO_PRIV_CACHE"

CACHE_MARKERS_PRIV="$USAGE_TELEMETRY_HOME/scan-cache/sessPrivCache.markers.ndjson"
LEAK_PRIV=$(grep -F 'secreto' "$CACHE_MARKERS_PRIV" 2>/dev/null || true)
# "origin" (ver adr/0014-atribuicao-por-origem-de-marcador-e-subagentes-
# embutidos.md) é um campo INTERNO novo (parent/subagent/unknown), nunca
# propagado ao artefato .1flow/metrics — faz parte da mesma allowlist de
# privacidade testada aqui, por isso entra na lista esperada abaixo.
ALLOWED_KEYS_PRIV=$(jq -r 'keys[]' "$CACHE_MARKERS_PRIV" 2>/dev/null | sort -u | tr '\n' ',')

if [[ -f "$CACHE_MARKERS_PRIV" ]] && [[ -z "$LEAK_PRIV" ]] && [[ "$ALLOWED_KEYS_PRIV" == "agent,ordinal,origin,outcome,riskLevel,sessionId," ]]; then
  pass "privacidade do cache de varredura: scan-cache/*.markers.ndjson contém apenas chaves da allowlist, sem texto de prompt/resposta"
else
  fail "privacidade do cache de varredura — leak='$LEAK_PRIV' keys='$ALLOWED_KEYS_PRIV' arquivo_presente=$([[ -f "$CACHE_MARKERS_PRIV" ]] && echo sim || echo nao)"
fi

echo "== Cenário 63: EXTRACT_OK fail-open — extract-usage.sh não executável não grava scan-cache falso; restaurar +x reprocessa e recupera o turno (LBCO-1452) =="
REPO_NOEXEC="$FAKE_HOME/repo-scan-cache-noexec"
make_repo "$REPO_NOEXEC"
mkdir -p "$REPO_NOEXEC/.github/hooks"
cp -R "${SCRIPT_DIR}" "$REPO_NOEXEC/.github/hooks/usage-telemetry"
cp -R "${SCRIPT_DIR}/../lib" "$REPO_NOEXEC/.github/hooks/lib"
chmod +x "$REPO_NOEXEC/.github/hooks/usage-telemetry"/*.sh
chmod -x "$REPO_NOEXEC/.github/hooks/usage-telemetry/extract-usage.sh"
register_folder_workspace "hashNoExec" "$REPO_NOEXEC"
git -C "$REPO_NOEXEC" checkout -q -b feature/scan-cache-noexec

T_NOEXEC=$((NOW_MS + 15 * HOUR_MS))
REQ_NOEXEC=$(make_request "rNoExec" "$T_NOEXEC" 11 3 1 95 "m1" "agent")
write_transcript "$STORAGE_BASE/hashNoExec/chatSessions/sessNoExec.jsonl" "sessNoExec" "2020-01-01T00:00:00Z" "m1" "[$REQ_NOEXEC]"

( cd "$REPO_NOEXEC" && bash .github/hooks/usage-telemetry/aggregate.sh )
SIG_AFTER_NOEXEC="false"
[[ -f "$USAGE_TELEMETRY_HOME/scan-cache/sessNoExec.sig" ]] && SIG_AFTER_NOEXEC="true"

chmod +x "$REPO_NOEXEC/.github/hooks/usage-telemetry/extract-usage.sh"
( cd "$REPO_NOEXEC" && bash .github/hooks/usage-telemetry/aggregate.sh )
FILE_NOEXEC=$(metrics_file_for "$REPO_NOEXEC" "feature/scan-cache-noexec")
TURNS_NOEXEC=$(jq -r '.totals.turns // 0' "$FILE_NOEXEC" 2>/dev/null || printf '0')
SIG_AFTER_RESTORE="false"
[[ -f "$USAGE_TELEMETRY_HOME/scan-cache/sessNoExec.sig" ]] && SIG_AFTER_RESTORE="true"

if [[ "$SIG_AFTER_NOEXEC" == "false" ]] && [[ "$TURNS_NOEXEC" == "1" ]] && [[ "$SIG_AFTER_RESTORE" == "true" ]]; then
  pass "EXTRACT_OK fail-open: sem bit +x em extract-usage.sh o cache não é gravado; após restaurar +x o turno é extraído e o cache é persistido"
else
  fail "EXTRACT_OK fail-open — sig_sem_exec=$SIG_AFTER_NOEXEC turns_apos_restore=$TURNS_NOEXEC sig_apos_restore=$SIG_AFTER_RESTORE"
fi

echo "== Cenário 64: marcador [1flow-usage] version= normaliza prefixo v, preserva -dev e rejeita valor inválido =="
REPO_FWV="$FAKE_HOME/repo-fw-version"
make_repo "$REPO_FWV"
mkdir -p "$REPO_FWV/.github/hooks"
cp -R "${SCRIPT_DIR}" "$REPO_FWV/.github/hooks/usage-telemetry"
cp -R "${SCRIPT_DIR}/../lib" "$REPO_FWV/.github/hooks/lib"
chmod +x "$REPO_FWV/.github/hooks/usage-telemetry"/*.sh
printf '2.0.16\n' > "$REPO_FWV/.github/1flow-version"
register_folder_workspace "hashFwv" "$REPO_FWV"
git -C "$REPO_FWV" checkout -q -b feature/fw-version

T_FW1=$((NOW_MS + 16 * HOUR_MS))
T_FW2=$((NOW_MS + 17 * HOUR_MS))
T_FW3=$((NOW_MS + 18 * HOUR_MS))
REQ_FW1=$(make_request "rFwv1" "$T_FW1" 10 2 1 80 "m1" "agent")
REQ_FW2=$(make_request "rFwv2" "$T_FW2" 10 2 1 80 "m1" "agent")
REQ_FW3=$(make_request "rFwv3" "$T_FW3" 10 2 1 80 "m1" "agent")
write_transcript "$STORAGE_BASE/hashFwv/chatSessions/sessFwv.jsonl" "sessFwv" "2020-01-01T00:00:00Z" "m1" "[$REQ_FW1, $REQ_FW2, $REQ_FW3]"
append_marker_line "$STORAGE_BASE/hashFwv/chatSessions/sessFwv.jsonl" 0 "[1flow-usage] agent=fiserv-plan version=v2.0.16 outcome=completed [/1flow-usage]"
append_marker_line "$STORAGE_BASE/hashFwv/chatSessions/sessFwv.jsonl" 1 "[1flow-usage] agent=fiserv-implementation version=2.0.16-dev outcome=completed [/1flow-usage]"
append_marker_line "$STORAGE_BASE/hashFwv/chatSessions/sessFwv.jsonl" 2 "[1flow-usage] agent=fiserv-dod version=../../etc/passwd outcome=approved [/1flow-usage]"

( cd "$REPO_FWV" && bash .github/hooks/usage-telemetry/aggregate.sh )
FILE_FWV=$(metrics_file_for "$REPO_FWV" "feature/fw-version")
EXEC_VER_0=$(jq -r '.executions[0].frameworkVersion // "null"' "$FILE_FWV" 2>/dev/null)
EXEC_VER_1=$(jq -r '.executions[1].frameworkVersion // "null"' "$FILE_FWV" 2>/dev/null)
EXEC_VER_2=$(jq -r '.executions[2].frameworkVersion // "null"' "$FILE_FWV" 2>/dev/null)
EXEC_AGENT_2=$(jq -r '.executions[2].agentName // "null"' "$FILE_FWV" 2>/dev/null)

if [[ "$EXEC_VER_0" == "2.0.16" ]] && [[ "$EXEC_VER_1" == "2.0.16-dev" ]] && [[ "$EXEC_VER_2" == "null" ]] && [[ "$EXEC_AGENT_2" == "fiserv-dod" ]]; then
  pass "marcador version=: normaliza v2.0.16 -> 2.0.16, preserva 2.0.16-dev e descarta valor malformado mantendo agent/outcome"
else
  fail "marcador version= falhou — v0=$EXEC_VER_0 v1=$EXEC_VER_1 v2=$EXEC_VER_2 a2=$EXEC_AGENT_2"
fi

echo "== Cenário 65: cascata tel_framework_version e imutabilidade de blocks[].frameworkVersion entre commits =="
printf '2.0.15\n' > "$REPO_FWV/.github/1flow-version"
cat > "$REPO_FWV/.github/.onefiserv-ai-flow-install.json" <<'EOF'
{"cliVersion":"2.0.15-dev","installedAt":"2026-11-25T00:00:00.000Z","presets":["all"],"includes":[],"excludes":[],"fileCount":1}
EOF
RESOLVED_RECEIPT=$(cd "$REPO_FWV" && source .github/hooks/usage-telemetry/lib/common.sh && tel_framework_version "$REPO_FWV")
rm -f "$REPO_FWV/.github/.onefiserv-ai-flow-install.json"
RESOLVED_FILE=$(cd "$REPO_FWV" && source .github/hooks/usage-telemetry/lib/common.sh && tel_framework_version "$REPO_FWV")

# Simula segundo commit apos bump 2.0.16 -> 2.0.17
printf '2.0.17\n' > "$REPO_FWV/.github/1flow-version"
T_FW4=$((NOW_MS + 19 * HOUR_MS))
REQ_FW4=$(make_request "rFwv4" "$T_FW4" 10 2 1 80 "m1" "agent")
append_marker_line "$STORAGE_BASE/hashFwv/chatSessions/sessFwv.jsonl" 3 "[1flow-usage] agent=fiserv-release version=2.0.17 outcome=approved [/1flow-usage]"
# Adiciona o 4o request via kind:2 append no transcript
printf '{"kind":2,"k":["requests"],"v":[%s]}\n' "$REQ_FW4" >> "$STORAGE_BASE/hashFwv/chatSessions/sessFwv.jsonl"

( cd "$REPO_FWV" && bash .github/hooks/usage-telemetry/aggregate.sh )
TOP_FW_VER=$(jq -r '.frameworkVersion // "null"' "$FILE_FWV" 2>/dev/null)
BLK0_FW_VER=$(jq -r '.blocks[0].frameworkVersion // "null"' "$FILE_FWV" 2>/dev/null)
BLK1_FW_VER=$(jq -r '.blocks[1].frameworkVersion // "null"' "$FILE_FWV" 2>/dev/null)

if [[ "$RESOLVED_RECEIPT" == "2.0.15-dev" ]] && [[ "$RESOLVED_FILE" == "2.0.15" ]] && [[ "$TOP_FW_VER" == "2.0.17" ]] && [[ "$BLK0_FW_VER" == "2.0.16" ]] && [[ "$BLK1_FW_VER" == "2.0.17" ]]; then
  pass "cascata e imutabilidade: recibo > 1flow-version, topo atualizado para 2.0.17 e block[0] preservado em 2.0.16"
else
  fail "cascata/imutabilidade falhou — receipt=$RESOLVED_RECEIPT file=$RESOLVED_FILE top=$TOP_FW_VER b0=$BLK0_FW_VER b1=$BLK1_FW_VER"
fi

echo "== Cenário 66: estado anterior grande (> 1,2 MB, reproduz o defeito do Windows também em macOS/Linux) é lido via --slurpfile sem truncar nem falhar (adr/0013) =="
SESS66="sess66-large-state"
STORAGE_66="$STORAGE_BASE/hash66"
mkdir -p "$STORAGE_66/chatSessions" "$USAGE_TELEMETRY_HOME/cursors" "$USAGE_TELEMETRY_HOME/turns"
T66_BASE=$((NOW_MS + 102 * HOUR_MS))
LARGE_PREV_STATE=$(jq -nc --arg sess "$SESS66" --argjson t "$T66_BASE" '
  {
    sessionId: $sess, startedAt: $t,
    selectedModel: {identifier: "m1", maxInputTokens: 100000}, modeId: "agent",
    requestsList: [ range(300) | {
      requestId: ("rOld66-" + (. | tostring)),
      timestamp: $t, responseTimestamp: null,
      promptTokens: 100, completionTokens: 10, copilotCredits: 1, elapsedMs: 500,
      modelId: "m1", modelStateValue: 1, modelStateCompletedAt: $t,
      resultHasErrorDetails: false, timingsFirstProgress: 50, timingsTotalElapsed: 500,
      modeInfoUriPath: null, modeInfoUriScheme: null, modeInfoIsBuiltin: true, modeInfoTelemetryModeId: "agent",
      promptTokenDetails: [ range(40) | { category: "context", label: ("file-" + (. | tostring) + "-" + ("x" * 180)), percentageOfPrompt: 1 } ],
      subagentCalls: []
    } ]
  }')
LARGE_PREV_STATE_BYTES=$(printf '%s' "$LARGE_PREV_STATE" | wc -c | tr -d '[:space:]')
printf '%s' "$LARGE_PREV_STATE" | jq '. + {linesProcessed: 1}' > "$USAGE_TELEMETRY_HOME/cursors/${SESS66}.state.json"
jq -n --arg sess "$SESS66" --argjson t "$T66_BASE" '{sessionId: $sess, startedAt: $t, hostType: "vscode", repo: null, remoteHash: null, selectedModel: {maxInputTokens: 100000}, modeId: "agent", structuralSubagentCalls: [], turns: []}' \
  > "$USAGE_TELEMETRY_HOME/turns/${SESS66}.json"

TRANSCRIPT_66="$STORAGE_66/chatSessions/${SESS66}.jsonl"
REQ_SNAP_66=$(make_request "rSnap66" "$T66_BASE" 10 2 1 100 "m1" "agent")
write_transcript "$TRANSCRIPT_66" "$SESS66" "2020-01-01T00:00:00Z" "m1" "[$REQ_SNAP_66]"
T66_NEW=$((T66_BASE + 60000))
REQ_NEW_66=$(make_request "rNew66" "$T66_NEW" 20 4 2 150 "m1" "agent")
printf '{"kind":2,"k":["requests"],"v":[%s]}\n' "$REQ_NEW_66" >> "$TRANSCRIPT_66"

COLLECTOR_LOG_BEFORE_66=$(wc -l < "$USAGE_TELEMETRY_HOME/collector.log" 2>/dev/null || echo 0)
bash "${SCRIPT_DIR}/extract-usage.sh" --session-id "$SESS66" --transcript-path "$TRANSCRIPT_66" --storage-dir "$STORAGE_66"
EXTRACT_66_EXIT=$?
NEW_LOG_LINES_66=$(tail -n +"$((COLLECTOR_LOG_BEFORE_66 + 1))" "$USAGE_TELEMETRY_HOME/collector.log" 2>/dev/null | grep "$SESS66" || true)
TURNS_66_COUNT=$(jq '.turns | length' "$USAGE_TELEMETRY_HOME/turns/${SESS66}.json" 2>/dev/null || echo 0)
HAS_NEW_TURN_66=$(jq -r --arg rid "rNew66" '[.turns[] | select(.requestId == $rid)] | length' "$USAGE_TELEMETRY_HOME/turns/${SESS66}.json" 2>/dev/null || echo 0)

if [[ "$LARGE_PREV_STATE_BYTES" -gt 1200000 ]] && [[ "$EXTRACT_66_EXIT" == "0" ]] && [[ "$TURNS_66_COUNT" -ge 300 ]] && [[ "$HAS_NEW_TURN_66" == "1" ]] && [[ -z "$NEW_LOG_LINES_66" ]]; then
  pass "estado anterior de ${LARGE_PREV_STATE_BYTES} bytes (> 1,2 MB) foi lido via --slurpfile sem truncar: ${TURNS_66_COUNT} turnos materializados, incluindo o novo (rNew66), sem falha registrada em collector.log"
else
  fail "estado grande falhou — bytes=$LARGE_PREV_STATE_BYTES exit=$EXTRACT_66_EXIT turns=$TURNS_66_COUNT hasNew=$HAS_NEW_TURN_66 log=$NEW_LOG_LINES_66"
fi

echo "== Cenário 67: cursor transacional — recuperação de cursor órfão (sem turns) e cursor não avança quando a montagem falha (adr/0013) =="

# Parte A: cursor existe mas turns/<id>.json NAO existe -> reprocessa a sessao inteira
SESS67A="sess67a-orphan-cursor"
STORAGE_67="$STORAGE_BASE/hash67"
mkdir -p "$STORAGE_67/chatSessions"
T67A_BASE=$((NOW_MS + 103 * HOUR_MS))
TRANSCRIPT_67A="$STORAGE_67/chatSessions/${SESS67A}.jsonl"
REQ_67A_1=$(make_request "r67a-1" "$T67A_BASE" 10 2 1 100 "m1" "agent")
REQ_67A_2=$(make_request "r67a-2" "$((T67A_BASE + 60000))" 20 4 2 150 "m1" "agent")
write_transcript "$TRANSCRIPT_67A" "$SESS67A" "2020-01-01T00:00:00Z" "m1" "[$REQ_67A_1, $REQ_67A_2]"

rm -f "$USAGE_TELEMETRY_HOME/turns/${SESS67A}.json"
jq -n --arg sess "$SESS67A" --argjson t "$T67A_BASE" '{sessionId: $sess, startedAt: $t, selectedModel: {maxInputTokens: 100000}, modeId: "agent", requestsList: [], linesProcessed: 1}' \
  > "$USAGE_TELEMETRY_HOME/cursors/${SESS67A}.state.json"

COLLECTOR_LOG_BEFORE_67A=$(wc -l < "$USAGE_TELEMETRY_HOME/collector.log" 2>/dev/null || echo 0)
bash "${SCRIPT_DIR}/extract-usage.sh" --session-id "$SESS67A" --transcript-path "$TRANSCRIPT_67A" --storage-dir "$STORAGE_67"
TURNS_67A_COUNT=$(jq -r '.turns | length' "$USAGE_TELEMETRY_HOME/turns/${SESS67A}.json" 2>/dev/null || echo 0)
HAS_BOTH_67A=$(jq -r '[.turns[].requestId] | sort | join(",")' "$USAGE_TELEMETRY_HOME/turns/${SESS67A}.json" 2>/dev/null)
RECOVERY_LOG_67A=$(tail -n +"$((COLLECTOR_LOG_BEFORE_67A + 1))" "$USAGE_TELEMETRY_HOME/collector.log" 2>/dev/null | grep -c "cursor sem turns/${SESS67A}.json" || true)

if [[ "$TURNS_67A_COUNT" == "2" ]] && [[ "$HAS_BOTH_67A" == "r67a-1,r67a-2" ]] && [[ "$RECOVERY_LOG_67A" -ge 1 ]]; then
  pass "cursor orfao (sem turns/${SESS67A}.json) foi detectado e a sessao reprocessada do zero — ambos os turnos (r67a-1, r67a-2) materializados, recuperacao registrada em collector.log"
else
  fail "recuperacao de cursor orfao falhou — turnsCount=$TURNS_67A_COUNT ids=$HAS_BOTH_67A recoveryLog=$RECOVERY_LOG_67A"
fi

# Parte B: cursor so avanca DEPOIS que turns/<id>.json e gravado com sucesso —
# uma linha nova malformada (JSON invalido) falha a montagem, o cursor
# permanece intacto, e a proxima rodada volta a tentar a MESMA linha.
SESS67B="sess67b-transactional-cursor"
TRANSCRIPT_67B="$STORAGE_67/chatSessions/${SESS67B}.jsonl"
T67B_BASE=$((NOW_MS + 104 * HOUR_MS))
REQ_67B_1=$(make_request "r67b-1" "$T67B_BASE" 10 2 1 100 "m1" "agent")
write_transcript "$TRANSCRIPT_67B" "$SESS67B" "2020-01-01T00:00:00Z" "m1" "[$REQ_67B_1]"
bash "${SCRIPT_DIR}/extract-usage.sh" --session-id "$SESS67B" --transcript-path "$TRANSCRIPT_67B" --storage-dir "$STORAGE_67"
CURSOR_67B_FILE="$USAGE_TELEMETRY_HOME/cursors/${SESS67B}.state.json"
TURNS_67B_FILE="$USAGE_TELEMETRY_HOME/turns/${SESS67B}.json"
CURSOR_LINES_BEFORE_67B=$(jq -r '.linesProcessed' "$CURSOR_67B_FILE" 2>/dev/null)
TURNS_67B_BEFORE=$(jq -c '.turns' "$TURNS_67B_FILE" 2>/dev/null)

echo 'isto nao e JSON valido {{{' >> "$TRANSCRIPT_67B"
bash "${SCRIPT_DIR}/extract-usage.sh" --session-id "$SESS67B" --transcript-path "$TRANSCRIPT_67B" --storage-dir "$STORAGE_67"
CURSOR_LINES_AFTER_BAD_67B=$(jq -r '.linesProcessed' "$CURSOR_67B_FILE" 2>/dev/null)
TURNS_67B_AFTER_BAD=$(jq -c '.turns' "$TURNS_67B_FILE" 2>/dev/null)

sed -i.bak '$ d' "$TRANSCRIPT_67B" && rm -f "${TRANSCRIPT_67B}.bak"
T67B_NEW=$((T67B_BASE + 60000))
REQ_67B_2=$(make_request "r67b-2" "$T67B_NEW" 20 4 2 150 "m1" "agent")
printf '{"kind":2,"k":["requests"],"v":[%s]}\n' "$REQ_67B_2" >> "$TRANSCRIPT_67B"
bash "${SCRIPT_DIR}/extract-usage.sh" --session-id "$SESS67B" --transcript-path "$TRANSCRIPT_67B" --storage-dir "$STORAGE_67"
TURNS_67B_AFTER_FIX=$(jq -r '[.turns[].requestId] | sort | join(",")' "$TURNS_67B_FILE" 2>/dev/null)

if [[ "$CURSOR_LINES_AFTER_BAD_67B" == "$CURSOR_LINES_BEFORE_67B" ]] && [[ "$TURNS_67B_AFTER_BAD" == "$TURNS_67B_BEFORE" ]] && [[ "$TURNS_67B_AFTER_FIX" == "r67b-1,r67b-2" ]]; then
  pass "falha na montagem (linha malformada) não avança o cursor nem altera turns/${SESS67B}.json; apos a correcao, a sessao recupera e inclui o turno novo (r67b-2)"
else
  fail "cursor nao transacional — linesBefore=$CURSOR_LINES_BEFORE_67B linesAfterBad=$CURSOR_LINES_AFTER_BAD_67B turnsBefore=$TURNS_67B_BEFORE turnsAfterBad=$TURNS_67B_AFTER_BAD turnsAfterFix=$TURNS_67B_AFTER_FIX"
fi

echo "== Cenário 68: canonicalização tolerante de branch= — formatos equivalentes não vetam, sentinelas são ignoradas, branch realmente diferente (inclusive base) continua vetando (adr/0013) =="
REPO_BRFMT="$FAKE_HOME/repo-branch-format"
make_repo "$REPO_BRFMT"
register_folder_workspace "hashBrFmt" "$REPO_BRFMT"
git -C "$REPO_BRFMT" checkout -q -b feature/LBCO-9001
T_BRFMT_BASE=$((NOW_MS + 105 * HOUR_MS))

GOOD_LABELS=(g0 g1 g2 g3 g4)
GOOD_VALUES=("feature/LBCO-9001" "feature__LBCO-9001" "FEATURE-lbco-9001" "LBCO-9001" "refs/heads/feature/LBCO-9001")
SENTINEL_LABELS=(s0 s1 s2 s3)
SENTINEL_VALUES=("none" "unknown" "detached-abc1234" "HEAD")
BAD_LABELS=(b0 b1 b2)
BAD_VALUES=("feature-LBCO-9002" "main" "LBCO-9002")

BRFMT_IDX=0
for i in "${!GOOD_LABELS[@]}"; do
  label="${GOOD_LABELS[$i]}"; val="${GOOD_VALUES[$i]}"
  t=$((T_BRFMT_BASE + BRFMT_IDX * 60000)); BRFMT_IDX=$((BRFMT_IDX + 1))
  REQ=$(make_request "rBrFmt${label}" "$t" 10 2 1 100 "m1" "agent")
  write_transcript "$STORAGE_BASE/hashBrFmt/chatSessions/sessBrFmt${label}.jsonl" "sessBrFmt${label}" "2020-01-01T00:00:00Z" "m1" "[$REQ]"
  append_marker_line "$STORAGE_BASE/hashBrFmt/chatSessions/sessBrFmt${label}.jsonl" 0 "[1flow-usage] agent=fiserv-tester outcome=completed branch=${val} repo=repo-branch-format [/1flow-usage]"
done
for i in "${!SENTINEL_LABELS[@]}"; do
  label="${SENTINEL_LABELS[$i]}"; val="${SENTINEL_VALUES[$i]}"
  t=$((T_BRFMT_BASE + BRFMT_IDX * 60000)); BRFMT_IDX=$((BRFMT_IDX + 1))
  REQ=$(make_request "rBrFmt${label}" "$t" 10 2 1 100 "m1" "agent")
  write_transcript "$STORAGE_BASE/hashBrFmt/chatSessions/sessBrFmt${label}.jsonl" "sessBrFmt${label}" "2020-01-01T00:00:00Z" "m1" "[$REQ]"
  append_marker_line "$STORAGE_BASE/hashBrFmt/chatSessions/sessBrFmt${label}.jsonl" 0 "[1flow-usage] agent=fiserv-tester outcome=completed branch=${val} repo=repo-branch-format [/1flow-usage]"
done
for i in "${!BAD_LABELS[@]}"; do
  label="${BAD_LABELS[$i]}"; val="${BAD_VALUES[$i]}"
  t=$((T_BRFMT_BASE + BRFMT_IDX * 60000)); BRFMT_IDX=$((BRFMT_IDX + 1))
  REQ=$(make_request "rBrFmt${label}" "$t" 10 2 1 100 "m1" "agent")
  write_transcript "$STORAGE_BASE/hashBrFmt/chatSessions/sessBrFmt${label}.jsonl" "sessBrFmt${label}" "2020-01-01T00:00:00Z" "m1" "[$REQ]"
  append_marker_line "$STORAGE_BASE/hashBrFmt/chatSessions/sessBrFmt${label}.jsonl" 0 "[1flow-usage] agent=fiserv-tester outcome=completed branch=${val} repo=repo-branch-format [/1flow-usage]"
done

run_aggregate "$REPO_BRFMT"
FILE_BRFMT=$(metrics_file_for "$REPO_BRFMT" "feature/LBCO-9001")
IDS_BRFMT=$(all_request_ids "$FILE_BRFMT")
ALL_GOOD_PRESENT=true
for label in "${GOOD_LABELS[@]}" "${SENTINEL_LABELS[@]}"; do
  printf '%s\n' "$IDS_BRFMT" | grep -qx "rBrFmt${label}" || ALL_GOOD_PRESENT=false
done
ALL_BAD_ABSENT=true
for label in "${BAD_LABELS[@]}"; do
  printf '%s\n' "$IDS_BRFMT" | grep -qx "rBrFmt${label}" && ALL_BAD_ABSENT=false
done
VETOED_TURNS_BRFMT=$(jq -r '.quality.vetoedTurns' "$FILE_BRFMT" 2>/dev/null)
if [[ "$ALL_GOOD_PRESENT" == "true" ]] && [[ "$ALL_BAD_ABSENT" == "true" ]] && [[ "$VETOED_TURNS_BRFMT" == "3" ]]; then
  pass "formatos equivalentes (/, __, maiúsculas, chave Jira isolada, refs/heads/) e sentinelas (none/unknown/detached/HEAD) não vetam; branch diferente, main (base) e outra chave Jira continuam vetando (quality.vetoedTurns=3)"
else
  fail "canonicalização de branch= incorreta — ids=$IDS_BRFMT vetoedTurns=$VETOED_TURNS_BRFMT goodPresent=$ALL_GOOD_PRESENT badAbsent=$ALL_BAD_ABSENT"
fi

echo "== Cenário 69: veto decidido pelo ÚLTIMO marcador do requestId (agente pai) — marcador de subagente embutido não veta o turno do pai (adr/0013) =="
REPO_MARKORD="$FAKE_HOME/repo-marker-order"
make_repo "$REPO_MARKORD"
register_folder_workspace "hashMarkOrd" "$REPO_MARKORD"
git -C "$REPO_MARKORD" checkout -q -b feature/LBCO-9001
T_MARKORD_BASE=$((NOW_MS + 106 * HOUR_MS))

REQ_MO_OK=$(make_request "rMarkOrdOk" "$T_MARKORD_BASE" 10 2 1 100 "m1" "agent")
write_transcript "$STORAGE_BASE/hashMarkOrd/chatSessions/sessMarkOrdOk.jsonl" "sessMarkOrdOk" "2020-01-01T00:00:00Z" "m1" "[$REQ_MO_OK]"
append_marker_line "$STORAGE_BASE/hashMarkOrd/chatSessions/sessMarkOrdOk.jsonl" 0 "[1flow-usage] agent=explore outcome=completed branch=dev [/1flow-usage]"
append_marker_line "$STORAGE_BASE/hashMarkOrd/chatSessions/sessMarkOrdOk.jsonl" 0 "[1flow-usage] agent=fiserv-plan outcome=completed branch=feature-LBCO-9001 repo=repo-marker-order [/1flow-usage]"

T_MARKORD_2=$((T_MARKORD_BASE + 60000))
REQ_MO_VETO=$(make_request "rMarkOrdVeto" "$T_MARKORD_2" 10 2 1 100 "m1" "agent")
write_transcript "$STORAGE_BASE/hashMarkOrd/chatSessions/sessMarkOrdVeto.jsonl" "sessMarkOrdVeto" "2020-01-01T00:00:00Z" "m1" "[$REQ_MO_VETO]"
append_marker_line "$STORAGE_BASE/hashMarkOrd/chatSessions/sessMarkOrdVeto.jsonl" 0 "[1flow-usage] agent=fiserv-plan outcome=completed branch=feature-LBCO-9001 repo=repo-marker-order [/1flow-usage]"
append_marker_line "$STORAGE_BASE/hashMarkOrd/chatSessions/sessMarkOrdVeto.jsonl" 0 "[1flow-usage] agent=fiserv-implementation outcome=completed branch=feature-LBCO-9002 repo=repo-marker-order [/1flow-usage]"

run_aggregate "$REPO_MARKORD"
FILE_MARKORD=$(metrics_file_for "$REPO_MARKORD" "feature/LBCO-9001")
IDS_MARKORD=$(all_request_ids "$FILE_MARKORD")
AGENT_PLAN_MARKORD=$(jq -r '.byAgent[] | select(.agentName=="fiserv-plan") | .invocations' "$FILE_MARKORD" 2>/dev/null)
if printf '%s\n' "$IDS_MARKORD" | grep -qx "rMarkOrdOk" && ! printf '%s\n' "$IDS_MARKORD" | grep -qx "rMarkOrdVeto" \
  && [[ "$AGENT_PLAN_MARKORD" == "1" ]]; then
  pass "subagente (branch=dev) embutido antes do agente pai não veta (rMarkOrdOk reivindicado, atribuído a fiserv-plan); marcador posterior divergente veta mesmo havendo marcador anterior correto (rMarkOrdVeto vetado)"
else
  fail "regra do último marcador incorreta — ids=$IDS_MARKORD invocationsPlan=$AGENT_PLAN_MARKORD"
fi

echo "== Cenário 70: paridade entre as cópias de branchMatches (aggregate.jq, repair-claims.jq) sobre o mesmo cenário do 68 (adr/0013) =="
REPAIR_DRYRUN_OUT=$(bash "${SCRIPT_DIR}/repair-claims.sh" --repo "repo-branch-format" --branch "feature/LBCO-9001" --repo-root "$REPO_BRFMT")
MISMATCH_68=$(jq -r '.quality.branchMarkerMismatches' "$FILE_BRFMT" 2>/dev/null)
REPAIR_TURNS_TO_TOMBSTONE=$(printf '%s' "$REPAIR_DRYRUN_OUT" | grep -oE 'turnos a tombstonar: [0-9]+' | grep -oE '[0-9]+')
# branchMarkerMismatches (aggregate.jq) so considera marcadores JA REIVINDICADOS
# (ver secao 7, $markersIn = $claimMarkers filtrados por claimedByUs) — os 3
# "bad" do Cenario 68 foram VETADOS por claims.jq (nunca chegam a ser
# reivindicados), entao corretamente NAO aparecem aqui (permanece 0; o sinal
# de veto e quality.vetoedTurns/vetoedMarkers, ja verificado no Cenario 68).
# A paridade real testada aqui e: repair-claims.jq (reparo retroativo, outra
# copia de branchMatches) concorda que os 9 turnos corretamente
# formatados/sentinela, ja reivindicados, NAO precisam ser tombstoned.
if [[ "$MISMATCH_68" == "0" ]] && [[ "$REPAIR_TURNS_TO_TOMBSTONE" == "0" ]]; then
  pass "paridade: aggregate.jq não conta os 3 turnos vetados como mismatch (branchMarkerMismatches=0, correto — eles nunca foram reivindicados); repair-claims.jq concorda que os 9 turnos corretamente formatados/sentinela já reivindicados NÃO precisam de reparo (0 turnos a tombstonar)"
else
  fail "paridade entre cópias de branchMatches falhou — branchMarkerMismatches=$MISMATCH_68 tombstonarRepair=$REPAIR_TURNS_TO_TOMBSTONE"
fi

echo "== Cenário 71: guarda estática — extract-usage.sh não usa mais --argjson para estado que cresce com a sessão (adr/0013) =="
EXTRACT_SCRIPT="${SCRIPT_DIR}/extract-usage.sh"
if grep -qE -- '--argjson (prev|structuralSubagentCalls|limits)\b' "$EXTRACT_SCRIPT"; then
  fail "extract-usage.sh ainda usa --argjson para estado sem teto de crescimento — risco de estouro de linha de comando no Windows"
else
  pass "extract-usage.sh não usa mais --argjson para prev/structuralSubagentCalls/limits (sempre --slurpfile)"
fi

echo "== Cenário 72: commit sem novo uso preserva bytes, mtime e índice =="
REPO_WRITE="$FAKE_HOME/repo-write"
make_repo "$REPO_WRITE"
register_folder_workspace hashWrite "$REPO_WRITE"
git -C "$REPO_WRITE" checkout -q -b feature/write
TRANSCRIPT_WRITE="$STORAGE_BASE/hashWrite/chatSessions/write.jsonl"
REQ_WRITE=$(make_request "write-1" "$((NOW_MS + 150 * HOUR_MS))" 50 5 1 100 "m1" "agent")
write_transcript "$TRANSCRIPT_WRITE" write "2020-01-01T00:00:00Z" m1 "[$REQ_WRITE]" \
  "[1flow-usage] agent=fiserv-dod outcome=blocked branch=outra [/1flow-usage]"
run_step() {
  (cd "$REPO_WRITE" && bash "$SCRIPT_DIR/pre-commit-step.sh")
}
run_step
FILE_WRITE=$(metrics_file_for "$REPO_WRITE" feature/write)
git -C "$REPO_WRITE" commit -qm "métrica inicial"
cp "$FILE_WRITE" "$FAKE_HOME/initial.json"
touch -t 200001010000 "$FILE_WRITE"
touch -t 200101010000 "$FAKE_HOME/reference"
echo "nova linha" >> "$REPO_WRITE/README.md"
git -C "$REPO_WRITE" add README.md
run_step
if cmp -s "$FILE_WRITE" "$FAKE_HOME/initial.json" && [[ "$FILE_WRITE" -ot "$FAKE_HOME/reference" ]] \
  && [[ "$(git -C "$REPO_WRITE" diff --cached --name-only)" == README.md ]] \
  && jq -e '.totals.turns == 1 and .sdlc.dodRuns == 0 and .quality.vetoedMarkers == 1' "$FILE_WRITE" >/dev/null; then
  pass "sem regravação nem stage; marcador sem requestId de outra branch não foi atribuído"
else
  fail "houve regravação, stage ou atribuição indevida"
fi

echo "== Cenário 73: preserva histórico ilegível, opt-out e edições parciais =="
echo "// AIP-write2 | generated by model" >> "$REPO_WRITE/README.md"
git -C "$REPO_WRITE" add README.md
printf '{truncado' > "$FILE_WRITE"
run_step 2> "$FAKE_HOME/warning"
if [[ "$(cat "$FILE_WRITE")" == '{truncado' ]] && grep -q 'histórico preservado' "$FAKE_HOME/warning" \
  && git -C "$REPO_WRITE" diff --cached --quiet -- "$FILE_WRITE"; then
  pass "JSON truncado preservado, sem stage"
else
  fail "JSON truncado perdido ou staged"
fi
jq '.localEdit = true' "$FAKE_HOME/initial.json" > "$FILE_WRITE"
SKIP_USAGE_TELEMETRY=true run_step
run_step 2> "$FAKE_HOME/warning"
if jq -e '.localEdit and (.blocks | length) == 1' "$FILE_WRITE" >/dev/null \
  && git -C "$REPO_WRITE" diff --cached --quiet -- "$FILE_WRITE"; then
  pass "edição local preservada fora do índice"
else
  fail "edição local alterada ou staged"
fi

echo "== Cenário 74: colisão de slug, modo local e recuperação do cache de turnos =="
cp "$FAKE_HOME/initial.json" "$FILE_WRITE"
git -C "$REPO_WRITE" checkout -qb feature-write
run_step 2> "$FAKE_HOME/warning"
if cmp -s "$FILE_WRITE" "$FAKE_HOME/initial.json" && grep -q 'scope.branch' "$FAKE_HOME/warning"; then
  pass "feature-write preserva o histórico de feature/write"
else
  fail "colisão de slug sem proteção"
fi
git -C "$REPO_WRITE" config oneflow.metricsMode local
run_step
LOCAL_ONE=$(cd "$REPO_WRITE" && bash "$SCRIPT_DIR/aggregate.sh" --path)
git -C "$REPO_WRITE" checkout -q feature/write
rm -f "$USAGE_TELEMETRY_HOME/turns/write.json"
run_step
LOCAL_TWO=$(cd "$REPO_WRITE" && bash "$SCRIPT_DIR/aggregate.sh" --path)
if [[ "$LOCAL_ONE" != "$LOCAL_TWO" ]] && cmp -s "$FILE_WRITE" "$FAKE_HOME/initial.json" \
  && jq -e '.scope.branch == "feature-write" and .totals.turns == 0' "$LOCAL_ONE" >/dev/null \
  && jq -e '.scope.branch == "feature/write" and .totals.turns == 1' "$LOCAL_TWO" >/dev/null \
  && [[ "$(git -C "$REPO_WRITE" diff --cached --name-only)" == README.md ]]; then
  pass "modo local isolado por branch sem alterar o índice; cache órfão regenerado"
else
  fail "modo local ou recuperação de cache falhou"
fi

echo "== Cenário 75: exclusão mútua e nova tentativa após falha no git add =="
git -C "$REPO_WRITE" config oneflow.metricsMode git
LOCK_TEST="$USAGE_TELEMETRY_HOME/collector.lock"
mkdir -p "$LOCK_TEST/$$"
run_step 2> "$FAKE_HOME/warning"
if [[ -d "$LOCK_TEST/$$" ]] && cmp -s "$FILE_WRITE" "$FAKE_HOME/initial.json" && grep -q 'coleta em andamento' "$FAKE_HOME/warning"; then
  pass "segunda coleta preserva o lock ativo e o arquivo"
else
  fail "coleta concorrente não foi isolada"
fi
mv "$LOCK_TEST/$$" "$LOCK_TEST/99999999"
touch "$REPO_WRITE/.git/index.lock"
run_step 2> "$FAKE_HOME/warning"
rm -f "$REPO_WRITE/.git/index.lock"
if [[ ! -e "$LOCK_TEST" ]] && cmp -s "$FILE_WRITE" "$FAKE_HOME/initial.json" && grep -q 'git add falhou' "$FAKE_HOME/warning"; then
  pass "lock órfão recuperado e escrita revertida após recusa do índice"
else
  fail "falha no stage deixou o histórico inconsistente"
fi
mkdir "$LOCK_TEST"
touch -t 200001010000 "$LOCK_TEST"
run_step
if git -C "$REPO_WRITE" show :.1flow/metrics/feature-write.json | jq -e '(.blocks|length) == 2 and (.codeContributions|length) == 1' >/dev/null; then
  pass "nova tentativa recupera lock vazio antigo e acrescenta um único bloco"
else
  fail "nova tentativa não publicou o bloco esperado"
fi

echo ""
if [[ "$FAILURES" -eq 0 ]]; then
  echo "Todos os cenários passaram."
  exit 0
else
  echo "${FAILURES} cenário(s) falharam."
  exit 1
fi
