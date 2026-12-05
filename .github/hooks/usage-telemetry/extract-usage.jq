#
# 1Flow Usage Telemetry — extract-usage.jq
#
# Reconstrói de forma INCREMENTAL o estado relevante (tokens, modelo, tempo)
# de um transcript de chat no formato de delta log usado pelo VS Code
# (chatSessions/<sessionId>.jsonl):
#   {"kind":0,"v":{...snapshot completo...}}                — linha inicial
#   {"kind":1,"k":[<path>],"v":<valor>}                      — set (last-write-wins)
#   {"kind":2,"k":[<path>],"v":[...]}                        — append em array
#
# Este arquivo NUNCA lê nem propaga o campo "message" (texto do prompt) nem o
# conteúdo de "response" (texto/markdown da resposta) — apenas contadores e
# metadados estruturais. Isso é deliberado: a distilação abaixo é o próprio
# mecanismo de proteção de privacidade (GR-SEC-03), não apenas uma
# otimização.
#
# Exceção estrutural (schema 5.0): dentro de "response" (array de partes
# streamadas), entradas de invocação de subagente
# (`kind == "toolInvocationSerialized"` com `toolSpecificData.kind ==
# "subagent"`) têm APENAS `toolCallId`/`agentName`/`modelName`/estado
# estrutural projetados — nunca `invocationMessage`, `pastTenseMessage`,
# `resultDetails` ou qualquer outro campo de texto livre da ferramenta. Ver
# extractSubagentCalls abaixo.
#
# Uso:
#   jq -n --slurpfile prevIn "$PREV_STATE_FILE" -f extract-usage.jq -- "$NEW_LINES_FILE"
#
# Onde $PREV_STATE_FILE é um arquivo contendo o estado persistido de uma
# execução anterior (ou "null" na primeira execução) e $NEW_LINES_FILE
# contém apenas as linhas ainda não processadas (uma linha JSON por
# invocação de "inputs"). $prevIn chega via --slurpfile (nunca --argjson)
# porque o estado acumulado cresce com o tamanho da sessão (tokens,
# subagentCalls, promptTokenDetails de cada request) e eventualmente estoura
# o limite de linha de comando do SO — bem menor no Windows (CreateProcess,
# ~32KB) do que em Linux/macOS (ARG_MAX, tipicamente na casa de MB) — ver
# adr/0013-canonicalizacao-branch-marcador-e-estado-via-arquivo.md (emenda
# ADR-0012, que corrigiu o mesmo problema em aggregate.sh/claims.jq).
# --slurpfile sempre embrulha o conteúdo do arquivo em um array de um
# elemento: o estado real é $prevIn[0].
#
# Saída: um único objeto JSON — o novo estado acumulado — em stdout.

def emptyState:
  {
    sessionId: null,
    startedAt: null,
    selectedModel: null,
    modeId: null,
    requestsList: []
  };

# normalizeModelDisplayName($name): converte o nome de EXIBIÇÃO do modelo
# gravado em toolSpecificData.modelName (ex.: "Claude Sonnet 5") para o
# mesmo formato de slug usado em modelId dos turnos (ex.:
# "copilot/claude-sonnet-5") — permite casar subagentCalls[].modelName com
# byModel[].modelId sem introduzir um campo novo no estado interno (RC1,
# ver docs/plans/feature__LBCO-1452_correcao-coleta-subagentes-skills-
# telemetria-plan_v1.md). `null` é preservado como `null`.
def normalizeModelDisplayName($name):
  if $name == null then null
  else
    ($name
      | gsub("[()]"; "")
      | gsub("[ \t]+"; "-")
      | ascii_downcase
    ) as $slug
    | if ($slug | startswith("copilot/")) then $slug else ("copilot/" + $slug) end
  end;

# extractSubagentCalls($value): projeta, de um array de partes de resposta
# (streaming), APENAS as entradas estruturais de invocação de subagente —
# nunca o texto de mensagem/invocationMessage/pastTenseMessage/result. Uma
# entrada é reconhecida por `.kind == "toolInvocationSerialized"` com
# `.toolSpecificData.kind == "subagent"` (ver plano de schema 5.0,
# /memories/session/plan.md). Campos projetados: `toolCallId`, `agentName`,
# `modelName` (ambos vindos de toolSpecificData, nunca de argumentos livres
# da ferramenta) e um booleano estrutural `isComplete`. Cada valor passa por
# um allowlist de charset (mesmo padrão slug-loose usado no marcador
# semântico) — um payload malicioso (texto livre, HTML, tentativa de
# injeção) é descartado por completo aqui, nunca propagado adiante. Se
# `$value` não for um array (ex.: string bruta usada por fixtures de
# marcador), retorna vazio sem erro.
#
# RC1 (ver plano LBCO-1452): `modelName` chega do VS Code como o nome de
# EXIBIÇÃO do modelo (ex.: "Claude Sonnet 5", com espaço/parênteses) — a
# validação antiga exigia o charset de slug (`^[A-Za-z0-9][A-Za-z0-9._:-]
# {0,127}$`), que um espaço sempre reprova, descartando a entrada INTEIRA
# (não só o campo `modelName`) e zerando `subagentCalls` em 100% dos casos
# reais. A validação abaixo usa um charset mais permissivo SOMENTE para
# aceitar o nome de exibição; o valor persistido é sempre o slug
# normalizado por `normalizeModelDisplayName`, nunca o texto de exibição
# cru.
def extractSubagentCalls($value):
  ($value | if type == "array" then . else [] end) as $items
  | [ $items[]
      | select(type == "object")
      | select((.kind // null) == "toolInvocationSerialized")
      | select((.toolSpecificData.kind // null) == "subagent")
      | {
          toolCallId: (.toolCallId // null),
          agentName: (.toolSpecificData.agentName // null),
          modelName: (.toolSpecificData.modelName // null),
          isComplete: (.isComplete // (.resultDetails != null) // false)
        }
      | select((.toolCallId | type) == "string" and (.agentName | type) == "string")
      | select((.modelName == null) or (.modelName | type) == "string")
      | select(.toolCallId | test("^[A-Za-z0-9][A-Za-z0-9._:-]{0,127}$"))
      | select(.agentName | test("^[A-Za-z0-9][A-Za-z0-9._-]{0,79}$"))
      | select((.modelName == null) or (.modelName | test("^[A-Za-z0-9][A-Za-z0-9 ._:()-]{0,127}$")))
      | .modelName |= normalizeModelDisplayName(.)
    ];

# mergeSubagentCalls($existing; $incoming): upsert por `toolCallId` — o
# comportamento de kind:1 (set) é "last write wins" para o próprio item, mas
# um SET no path inteiro de `response` nunca deve apagar chamadas de
# subagente já conhecidas que não fazem parte do novo lote (ver aggregate.jq
# nota "marker não apaga filho"). Itens existentes cujo toolCallId reaparece
# no lote novo são substituídos (last write wins); os demais são preservados.
def mergeSubagentCalls($existing; $incoming):
  ($existing // []) as $ex
  | ($incoming // []) as $inc
  | ($inc | map(.toolCallId)) as $ids
  | ($ex | map(select(.toolCallId as $t | ($ids | index($t)) == null))) + $inc;

# Projeta apenas os campos de um request relevantes para metricas de uso.
# Campos deliberadamente OMITIDOS (nunca lidos): message, response,
# codeCitations, contentReferences, followups, responseMarkdownInfo,
# variableData, outputBuffer, modeInfo.modeInstructions.content/name/
# toolReferences (conteudo do prompt do agente). agent.id/agent.name e
# modeInfo.id tambem sao omitidos aqui: o transcript real do VS Code sempre
# expoe agent.name como o literal generico "agent" (nunca o nome do modo
# customizado fiserv-*) e modeInfo.id e sempre nulo.
#
# modeInfoUriPath/modeInfoUriScheme/modeInfoIsBuiltin/modeInfoTelemetryModeId
# (ver spike de fidelidade, /memories/session/telemetry-spike.md secao B):
# modeInfo.telemetryModeName NAO e usado aqui porque o VS Code o entrega
# HASHEADO/anonimizado para modos custom nao reconhecidos (ex.:
# "-1786908370" em vez de "fiserv-plan") — apenas o CAMINHO do arquivo de
# instrucoes (modeInfo.modeInstructions.uri.{path,scheme}, nunca o .content)
# e confiavel para identificar o agente: para agentes fiserv-* o path e
# "file:///.../.github/agents/<slug>.agent.md"; para modos nativos shipped
# pela propria extensao (Ask/Plan) o path e
# "vscode-userdata:.../globalStorage/github.copilot-chat/<x>-agent/<Nome>.agent.md";
# para o modo "agent" builtin puro nao ha modeInstructions (uri ausente),
# apenas modeInfo.isBuiltin=true e modeInfo.telemetryModeId="agent" (este
# ultimo, ao contrario de telemetryModeName, NAO e hasheado para o modo
# builtin). Resolucao final de agente/modo continua em aggregate.jq.
#
# resultHasErrorDetails: unico dado extraido de `result` alem dos tempos ja
# capturados — apenas um booleano estrutural (result.errorDetails != null),
# nunca o texto do erro em si. Usado em extract-usage.sh para classificar
# turnState (completed/cancelled/error) sem jamais ler mensagem de erro.
def distillRequest:
  {
    requestId: (.requestId // null),
    timestamp: (.timestamp // null),
    responseTimestamp: (.responseTimestamp // null),
    promptTokens: (.promptTokens // 0),
    completionTokens: (.completionTokens // 0),
    copilotCredits: (.copilotCredits // 0),
    elapsedMs: (.elapsedMs // 0),
    modelId: (.modelId // null),
    modelStateValue: (.modelState.value // null),
    modelStateCompletedAt: (.modelState.completedAt // null),
    resultHasErrorDetails: (.result.errorDetails != null),
    timingsFirstProgress: (.result.timings.firstProgress // null),
    timingsTotalElapsed: (.result.timings.totalElapsed // null),
    modeInfoUriPath: (.modeInfo.modeInstructions.uri.path // null),
    modeInfoUriScheme: (.modeInfo.modeInstructions.uri.scheme // null),
    modeInfoIsBuiltin: (.modeInfo.isBuiltin // null),
    modeInfoTelemetryModeId: (.modeInfo.telemetryModeId // null),
    promptTokenDetails: [ (.promptTokenDetails // [])[] | {
      category: (.category // null),
      label: (.label // null),
      percentageOfPrompt: (.percentageOfPrompt // null)
    } ],
    # subagentCalls (schema 5.0): estado estrutural allowlisted de chamadas de
    # subagente observadas em `.response` — nunca o conteúdo de mensagem. Ver
    # extractSubagentCalls definido acima.
    subagentCalls: extractSubagentCalls(.response)
  };

# Projeta apenas os campos de identificação/limite de modelo — nunca conteúdo.
# inputCost/outputCost/cacheCost/contextSize foram removidos: nenhum
# consumidor os lia (dead code) — a metrica de custo do framework usa
# totals.copilotCredits/byModel[].copilotCredits, direto do transcript.
def distillModel:
  {
    identifier: (.identifier // null),
    id: (.metadata.id // null),
    family: (.metadata.family // null),
    maxInputTokens: (.metadata.maxInputTokens // null),
    maxOutputTokens: (.metadata.maxOutputTokens // null),
    reasoningEffort: (.modelConfiguration.reasoningEffort // null)
  };

# Aplica uma única linha do delta log ao estado acumulado.
def applyLine(state; $line):
  ($line.k // []) as $k
  | if $line.kind == 0 then
      state
      | .sessionId = ($line.v.sessionId // .sessionId)
      | .startedAt = ($line.v.creationDate // .startedAt)
      | .selectedModel = (if $line.v.inputState.selectedModel then ($line.v.inputState.selectedModel | distillModel) else .selectedModel end)
      | .modeId = ($line.v.inputState.mode.id // .modeId)
      | .requestsList = [ ($line.v.requests // [])[] | distillRequest ]

    elif $line.kind == 1 and ($k | length) >= 3 and $k[0] == "requests" and ($k[1] | type) == "number" then
      ($k[1]) as $idx
      | ($k[2]) as $field
      | state
      | if $field == "promptTokens" then .requestsList[$idx].promptTokens = $line.v
        elif $field == "completionTokens" then .requestsList[$idx].completionTokens = $line.v
        elif $field == "copilotCredits" then .requestsList[$idx].copilotCredits = $line.v
        elif $field == "elapsedMs" then .requestsList[$idx].elapsedMs = $line.v
        elif $field == "modelId" then .requestsList[$idx].modelId = $line.v
        elif $field == "requestId" then .requestsList[$idx].requestId = $line.v
        elif $field == "timestamp" then .requestsList[$idx].timestamp = $line.v
        elif $field == "responseTimestamp" then .requestsList[$idx].responseTimestamp = $line.v
        elif $field == "modelState" then
          (.requestsList[$idx].modelStateValue = ($line.v.value // null))
          | (.requestsList[$idx].modelStateCompletedAt = ($line.v.completedAt // null))
        elif $field == "result" then
          (.requestsList[$idx].resultHasErrorDetails = ($line.v.errorDetails != null))
          | (.requestsList[$idx].timingsFirstProgress = ($line.v.timings.firstProgress // null))
          | (.requestsList[$idx].timingsTotalElapsed = ($line.v.timings.totalElapsed // null))
        elif $field == "modeInfo" then
          (.requestsList[$idx].modeInfoUriPath = ($line.v.modeInstructions.uri.path // null))
          | (.requestsList[$idx].modeInfoUriScheme = ($line.v.modeInstructions.uri.scheme // null))
          | (.requestsList[$idx].modeInfoIsBuiltin = ($line.v.isBuiltin // null))
          | (.requestsList[$idx].modeInfoTelemetryModeId = ($line.v.telemetryModeId // null))
        elif $field == "promptTokenDetails" then
          .requestsList[$idx].promptTokenDetails = [ ($line.v // [])[] | {
            category: (.category // null),
            label: (.label // null),
            percentageOfPrompt: (.percentageOfPrompt // null)
          } ]
        elif $field == "response" then
          # kind:1 no path inteiro de response ("set"): so informa
          # subagentCalls quando o novo valor e um array (snapshot
          # estrutural de partes de resposta) — um SET com string bruta
          # (ex.: marcador de texto sendo re-serializado a cada streaming,
          # ver append_marker_line em test-aggregate.sh) nunca apaga
          # subagentCalls ja conhecidos (merge, nunca overwrite vazio).
          if ($line.v | type) == "array" then
            .requestsList[$idx].subagentCalls = mergeSubagentCalls(.requestsList[$idx].subagentCalls; extractSubagentCalls($line.v))
          else . end
        else . end

    elif $line.kind == 1 and ($k | length) >= 2 and $k[0] == "inputState" and $k[1] == "selectedModel" then
      state | .selectedModel = ($line.v | distillModel)

    elif $line.kind == 1 and ($k | length) >= 2 and $k[0] == "inputState" and $k[1] == "mode" then
      state | .modeId = ($line.v.id // .modeId)

    elif $line.kind == 2 and ($k | length) == 1 and $k[0] == "requests" then
      state | .requestsList = (.requestsList + [ ($line.v // [])[] | distillRequest ])

    elif $line.kind == 2 and ($k | length) == 3 and $k[0] == "requests" and ($k[1] | type) == "number" and $k[2] == "response" then
      # kind:2 no path de response ("append"): lote de novas partes de
      # resposta streamadas — extrai subagentCalls apenas do lote novo e
      # faz upsert sobre o que ja existia (nunca reprocessa partes ja
      # vistas, mesma filosofia incremental do restante deste arquivo).
      ($k[1]) as $idx
      | state
      | .requestsList[$idx].subagentCalls = mergeSubagentCalls(.requestsList[$idx].subagentCalls; extractSubagentCalls($line.v))

    else
      # Ignora deliberadamente: inputText, selections, attachments,
      # hasPendingEdits e qualquer path não reconhecido — nunca contêm
      # métricas relevantes e podem conter conteúdo de conversa. "response"
      # só é tratado nos dois ramos acima (kind:1 set / kind:2 append no
      # path exato requests[idx].response), e mesmo ali apenas o allowlist
      # estrutural de extractSubagentCalls é extraído.
      state
    end;

($prevIn[0] // null) as $prev
| reduce inputs as $line
  ($prev // emptyState;
   applyLine(.; $line))
