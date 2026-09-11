#
# 1Flow Usage Telemetry — aggregate.jq
#
# Combina o estado anterior já commitado ($prev, ou null na primeira execução)
# com os turnos/marcadores distilados localmente e produz o objeto final para
# .1flow/metrics/<branch-slug>.json.
#
# Arquitetura pull (sem agent hooks — ver adr/0002-telemetria-sem-agent-hooks.md):
# a atribuição de um turno/marcador a uma branch é feita pelo LEDGER DE POSSE
# (claims.jq/$ledger), não mais por um carimbo feito no instante do evento
# (não há hook nesse instante). `turnsSessions` contém TODOS os arquivos
# turns/<sessionId>.json existentes localmente (não apenas os desta branch);
# este arquivo filtra pelo ledger antes de agregar.
#
# Regras de idempotência:
#   - turnos são deduplicados por requestId (união determinística) e mantidos
#     apenas se `$ledger.turns[requestId]` reivindicar a branch/repo atuais
#   - marcadores idem, via `$ledger.markers["<sessionId>#<ordinal>"]`
#   - byModel/byAgent/totals são recomputados a cada execução a partir do
#     conjunto de turnos já filtrado (idempotente por requestId)
#
# Campos que dependiam de agent hooks (PreToolUse/PostToolUse/SubagentStart|
# Stop) NÃO são mais coletáveis nesta arquitetura — permanecem no schema,
# zerados, e documentados em quality.limitationCodes (nunca omitidos
# silenciosamente).
#
# Saída determinística: chaves fixas, arrays ordenados por nome/id.
#
# Uso:
#   jq -n \
#     --argjson prev "$PREV_OR_NULL" \
#     --slurpfile turnsSessions "$ALL_TURNS_SESSIONS_FILE" \
#     --argjson ledger "$LEDGER_JSON" \
#     --slurpfile markerLines "$NEW_MARKERS_NDJSON" \
#     --argjson identity "$IDENTITY_JSON" \
#     --argjson scope "$SCOPE_JSON" \
#     --argjson diffStats "$DIFF_STATS_JSON" \
#     --argjson stagedDiffStats "$STAGED_DIFF_STATS_JSON" \
#     --arg generatedAt "$ISO_TIMESTAMP" \
#     --arg completeness "full|partial|degraded" \
#     --argjson degradedReasons "$DEGRADED_REASONS_JSON_ARRAY" \
#     --arg branch "$BRANCH" \
#     --arg branchSlug "$SLUG" \
#     --arg repo "$REPO_NAME" \
#     --arg remoteHash "$REMOTE_HASH" \
#     --arg collectorVersion "$TEL_COLLECTOR_VERSION" \
#     --arg headCommit "$HEAD_COMMIT_OR_EMPTY" \
#     --argjson vetoedTurns "$VETOED_TURNS_COUNT" \
#     --argjson vetoedMarkers "$VETOED_MARKERS_COUNT" \
#     -f aggregate.jq
#
# $vetoedTurns/$vetoedMarkers (ver ADR-0009): contagem, apenas desta rodada,
# de turnos/marcadores excluidos pelo VETO por branch=/repo= em claims.jq
# (ledger._meta) — puramente informativa (quality.vetoedTurns/vetoedMarkers),
# nunca influencia quais turnos entram em $allTurns.
#
# $markerLines (ver ADR-0006): NDJSON de marcadores RE-EXTRAÍDOS nesta mesma
# rodada (tel_extract_markers_all varre o transcript inteiro a cada execução,
# nunca incrementalmente) — usado apenas para ENRIQUECER com `requestId` os
# marcadores já reivindicados no ledger em rodadas anteriores a esta versão
# (retroatividade). O ledger continua sendo a única fonte de POSSE (quem
# pertence a qual branch); $markerLines nunca reivindica nada por si só.
#
# BLOCOS INCREMENTAIS (ver ADR-0010, schema 4.0). O histórico da branch vive
# em `blocks[]` — uma única lista, sem a chave especial `pending` do schema
# 3.x. Nesta variante, os blocos não carregam metadados de commit e não há
# carimbo em post-commit: cada execução do pre-commit anexa um novo bloco
# somente com os turnos ainda não presentes em blocos anteriores.
#
# $stagedDiffStats: `git diff --cached --shortstat` — o diff que está prestes
# a virar commit, atribuído ao bloco `staged`. $diffStats permanece sendo o
# diff LÍQUIDO da branch (merge-base..HEAD), atribuído a totals do topo; a
# soma dos blocos e o líquido são deliberadamente números diferentes (um
# arquivo alterado em três commits conta uma vez no líquido e três na soma).

def zeroTotals:
  {
    sessions: 0, turns: 0,
    promptTokens: 0, completionTokens: 0, totalTokens: 0,
    copilotCredits: 0, wallClockMs: 0, ttftMsP50: 0, ttftMsP95: 0,
    filesTouched: 0, linesAdded: 0, linesRemoved: 0
  };

def emptyBase:
  {
    schemaVersion: "1.0",
    generator: "1flow-usage-telemetry",
    collectorVersion: $collectorVersion,
    generatedAt: null,
    identity: {},
    scope: {},
    window: { firstEventAt: null, lastEventAt: null, activeDays: 0 },
    totals: zeroTotals,
    byModel: [],
    byAgent: [],
    contextProfile: { avgPromptTokenDetailsPct: { system: 0, toolDefinitions: 0, history: 0, attachments: 0, other: 0 } },
    blocks: [],
    executions: [],
    executionSummary: { rootAgentName: null, executionCount: 0, subagentCount: 0, detectedSubagentCount: 0, reconciledSubagentCount: 0, unreconciledSubagentCount: 0, maxDepth: 0, agentNames: [], modelIds: [], skills: [], instructions: [], attribution: "none" },
    sdlc: { agentsInvoked: [], dodRuns: 0, dodApproved: 0, gateBlocks: [] },
    quality: { completeness: "full", degradedReasons: [], limitationCodes: [] }
  };

def percentile($arr; $p):
  ($arr | map(select(. != null)) | sort) as $s
  | ($s | length) as $n
  | if $n == 0 then 0
    else
      (($p / 100 * ($n - 1)) | floor) as $idx
      | $s[$idx]
    end;

# Normaliza um timestamp de turno (epoch ms numero OU ISO 8601 string) para
# ISO 8601 UTC string. Nos transcripts reais do VS Code, startedAt/completedAt
# de TURNO chegam como epoch ms (numero) — apenas o startedAt de SESSAO
# (creationDate) e sempre string. Conversao invalida vira null (nunca quebra
# a agregacao — mesma filosofia fail-open de toEpochMs em claims.jq).
def turnTimeToIso:
  if . == null then null
  elif type == "number" then (try (. / 1000 | todate) catch null)
  elif type == "string" then .
  else null
  end;

# Mapeia (category,label) de promptTokenDetails para os buckets do contextProfile.
def bucketFor(category; lbl):
  if (lbl // "") == "System Instructions" then "system"
  elif (lbl // "") == "Tool Definitions" then "toolDefinitions"
  elif (lbl // "") == "Messages" then "history"
  elif ((category // "") | test("Attachment"; "i")) or ((lbl // "") | test("Attachment"; "i")) then "attachments"
  else "other"
  end;

# --- Canonicalizacao de identidade de agente (schema 4.0, ver ADR-0010) -----
#
# O mesmo agente chegava ao artefato sob nomes diferentes dependendo de qual
# caminho o resolveu (marcador semantico emitido pelo agente vs. fallback de
# modeInfo): `copilot`/`github-copilot`/`vscode:agent` para o mesmo modo
# nativo, `explore`/`fiserv-explore` para o mesmo subagente. Havia ainda
# `fiserv-test`, que nao corresponde a nenhum agente existente (o correto e
# `fiserv-tester`). Sem unificacao, o mesmo consumo aparece dividido em
# varias linhas de byAgent[] e viraria varias linhas de tabela no banco.
#
# Aplicado APENAS ao rotulo. Nunca altera turno, credito ou token.
def normalizeAgentName:
  if . == null then null
  else
    (. | ascii_downcase) as $n
    | if $n == "fiserv-test" then "fiserv-tester"
      elif $n == "fiserv-explore" then "explore"
      elif $n == "copilot" or $n == "github-copilot" then "vscode:agent"
      else $n
      end
  end;

# agentKindFor: derivado por ALLOWLIST explicita a partir do nome ja
# canonizado. A derivacao anterior era por exclusao ("nao comeca com
# vscode: => fiserv"), o que classificava copilot/github-copilot/explore
# como agentes corporativos.
def agentKindFor($name):
  if $name == null or $name == "unknown" then "unknown"
  elif ($name | startswith("fiserv-")) then "fiserv"
  elif ($name | startswith("vscode:")) or $name == "explore" then "vscode-native"
  else "unknown"
  end;

# blockIdFor: identificador estavel derivado deterministicamente de sequence.
# Nunca muda depois que o bloco nasce — em particular, NAO muda quando o
# post-commit carimba o bloco de staged para committed.
def blockIdFor($seq):
  "blk-" + (("000000" + ($seq | tostring)) | .[-6:]);

# computeContextProfile/$turns: composicao media do prompt, RENORMALIZADA
# para somar 100. Cada bucket e a media dos percentuais reportados nas
# amostras em que aquele bucket aparece — como as amostras tem tamanhos
# diferentes, a soma bruta das medias nao fecha 100 (observado: 102,46%).
# Escala proporcional preserva a proporcao relativa entre os buckets.
def computeContextProfile($turns):
  ( [ $turns[] | (.promptTokenDetails // [])[] | { bucket: bucketFor(.category; .label), pct: (.percentageOfPrompt // 0) } ] ) as $bucketed
  | (["system","toolDefinitions","history","attachments","other"]
      | map(. as $bk | { ($bk): ( ($bucketed | map(select(.bucket == $bk) | .pct)) as $vals | if ($vals|length) > 0 then ($vals | add / ($vals|length)) else 0 end ) })
      | add
    ) as $raw
  | ($raw | to_entries | map(.value) | add) as $sum
  | { avgPromptTokenDetailsPct: (
        if $sum > 0
        then ($raw | with_entries(.value = (.value * 100 / $sum)))
        else $raw
        end
      ) };

# computeSdlcFor/$markers: quebra de SDLC escopada a um subconjunto de
# marcadores — usada tanto no topo (branch inteira) quanto dentro de cada
# bloco (schema 4.0). Antes existia apenas no topo, o que fazia o painel
# exibir o SDLC da branch inteira mesmo com um commit especifico
# selecionado.
def computeSdlcFor($markers):
  {
    agentsInvoked: ( [ $markers[] | .agent | normalizeAgentName ] | map(select(. != null)) | unique | sort ),
    dodRuns: ( $markers | map(select((.agent | normalizeAgentName) == "fiserv-dod")) | length ),
    dodApproved: ( $markers | map(select((.agent | normalizeAgentName) == "fiserv-dod" and .outcome == "approved")) | length ),
    gateBlocks: ( $markers | map(select(.outcome == "blocked")) | map(.agent | normalizeAgentName) | map(select(. != null)) | unique | sort )
  };

# Verdadeiro se a entrada do ledger (turno ou marcador) pertence ao
# repo+branch atuais. Casamento por remoteHash quando disponível (mais
# confiável entre clones); cai para nome do repo quando não há remote.
def claimedByUs($entry):
  ($entry != null)
  and ($entry.branch == $branch)
  and (
    (($entry.remoteHash // "") != "" and $entry.remoteHash == $remoteHash)
    or (($entry.remoteHash // "") == "" and ($entry.repo // "") == $repo)
  );

# computeByModel/$turns: agrupa turnos ja filtrados por modelId — mesma forma
# usada tanto no bloco cumulativo do topo quanto em cada entrada de
# commits[]/pending (ver ADR-0007). $sessionModels vem de $allSessionsRaw
# (por sessao, nao por commit) — o modelo selecionado numa sessao de chat
# nao depende de qual commit particionou seus turnos.
def computeByModel($turns; $sessionModels):
  $turns
  | group_by(.modelId)
  | map(
      . as $g
      | ($g[0].modelId) as $mid
      | ($sessionModels | map(select(.selectedModel.id == $mid or .selectedModel.identifier == $mid)) | first // null) as $sm
      | {
          modelId: ($mid // "unknown"),
          family: ($sm.selectedModel.family // null),
          turns: ($g | length),
          promptTokens: ($g | map(.tokens.prompt // 0) | add),
          completionTokens: ($g | map(.tokens.completion // 0) | add),
          copilotCredits: ($g | map(.credits // 0) | add),
          contextWindowTokens: ($g | map(.context.windowTokens) | map(select(. != null)) | (first // 0)),
          maxOutputTokens: ($sm.selectedModel.maxOutputTokens // 0),
          peakContextUtilizationPct: ($g | map(.context.utilizationPct) | map(select(. != null)) | (max // 0)),
          avgContextUtilizationPct: (
            ($g | map(.context.utilizationPct) | map(select(. != null))) as $u
            | if ($u | length) > 0 then ($u | add / ($u | length)) else 0 end
          ),
          # contextOverflow (schema 4.0, ver ADR-0010): o transcript do VS
          # Code reporta, na pratica, utilizacao acima de 100% (o prompt
          # acumula ao longo dos loops de ferramenta de um mesmo turno). O
          # valor bruto e PRESERVADO — sinalizamos a incoerencia em vez de
          # mascara-la com um clamp, que esconderia o sintoma.
          contextOverflow: (($g | map(.context.utilizationPct) | map(select(. != null)) | (max // 0)) > 100),
          reasoningEffort: ($sm.selectedModel.reasoningEffort // null)
        }
    )
  | sort_by(.modelId);

# computeByAgentSimple/$turns: quebra por agente ESCOPADA a commits[]/pending
# — apenas os 5 campos numericos derivados de turno (agentName ja deve estar
# resolvido em cada turno). Deliberadamente SEM outcomes/skillsUsed/
# attributionSource (essa quebra mais rica dos marcadores permanece um
# conceito de branch inteira, exposto apenas no byAgent[] do topo).
def computeByAgentSimple($turns):
  $turns
  | group_by(.agentName // "unknown")
  | map({
      agentName: (.[0].agentName // "unknown"),
      invocations: length,
      promptTokens: (map(.tokens.prompt // 0) | add),
      completionTokens: (map(.tokens.completion // 0) | add),
      durationMs: (map(.timing.elapsedMs // 0) | add),
      copilotCredits: (map(.credits // 0) | add)
    })
  | sort_by(.agentName);

def reindexExecutions($execs):
  $execs | to_entries | map(.value + { sequence: .key });

# --- Arvore de execucao (schema 5.0, ver ADR-0011) --------------------------
#
# executionId eh um SLUG DETERMINISTICO (nao um hash criptografico) derivado
# de sessionId+requestId(+toolCallId) — nenhum dos tres eh dado sensivel (ja
# persistidos em outros lugares deste mesmo artefato), entao reusa-los aqui
# nao expande a superficie de exposicao.
def execIdRoot($sessionId; $requestId):
  "exec:" + ($sessionId // "unknown") + ":" + ($requestId // "unknown");

def execIdChild($sessionId; $requestId; $toolCallId):
  "exec:" + ($sessionId // "unknown") + ":" + ($requestId // "unknown") + ":" + ($toolCallId // "unknown");

def execIdStructural($sessionId; $eventId):
  "exec:" + ($sessionId // "unknown") + ":struct:" + ($eventId // "unknown");

# markersAtEachIndex: para cada turno (por indice), a lista de TODOS os
# marcadores desta sessao cujo requestId resolvido bate com o requestId
# daquele turno — diferente de resolveAgentsForSession (que so guarda o
# VENCEDOR do span, o ultimo por ordinal), aqui preservamos TODOS os
# marcadores do mesmo indice, incluindo o do subagente que emitiu antes do
# pai. Isso eh o que permite ao filho manter sua propria identidade/outcome
# mesmo quando o marcador do pai "vence" a atribuicao do turno.
def markersAtEachIndex($turns; $markers):
  ($turns | map(.requestId)) as $turnReqIds
  | [ range(0; ($turns | length)) as $i
      | ($turnReqIds[$i]) as $rid
      | [ $markers[] | select($rid != null and (.requestId // null) == $rid) ]
    ];

# markerForNode: dentre os marcadores do MESMO indice, o ULTIMO (por ordinal,
# ja que $markersAtIdx vem de $markersBySession.markers que e sort_by(.ordinal))
# cujo agente normalizado bate com $agentNameNormalized. Nunca escolhe o
# marcador de outro agente — marcador nunca apaga a identidade de um no que
# nao seja o seu proprio.
def markerForNode($markersAtIdx; $agentNameNormalized):
  if $agentNameNormalized == null then null
  else
    ( [ $markersAtIdx[] | select((.agent | normalizeAgentName) == $agentNameNormalized) ] ) as $matches
    | if ($matches | length) > 0 then $matches[-1] else null end
  end;

# skills/instructions do marcador correlacionado a este no — sempre
# status="declared" (auto-declarado pelo agente): esta fatia nunca cruza com
# leitura observada de arquivo ("observed-read"/"confirmed" ficam para uma
# entrega futura, ver /memories/session/plan.md Fase 3).
def skillsFromMarker($marker):
  if $marker == null then []
  else ( ($marker.skills // []) | map({ name: ., status: "declared", evidence: ["marker"] }) )
  end;

def instructionsFromMarker($marker):
  if $marker == null then []
  else ( ($marker.instructions // []) | map({ name: ., status: "declared", evidence: ["marker"] }) )
  end;

# provenanceForRootAgent: reaproveita agentResolvedVia (ja calculado pela
# resolucao por span/modeInfo existente) para classificar a fonte/confianca
# da identidade do NO RAIZ — nunca promove um valor declarado/inferido a
# "observado" (ver decisao arquitetural do plano de schema 5.0).
def provenanceForRootAgent($resolvedVia):
  if $resolvedVia == "marker" then { source: "transcript-request", confidence: "high" }
  elif $resolvedVia == "mode" then { source: "mode-info", confidence: "medium" }
  else { source: "inferred", confidence: "none" }
  end;

# buildExecutionsForSession: 1 no raiz ("orchestrator") por turno + 1 no
# filho ("subagent") por chamada estrutural de subagente observada em
# turn.subagentCalls (ja saneada por extract-usage.jq). Nunca inventa
# tokens/creditos do filho (accountingScope="unallocated", metricas sempre
# null) — apenas o no raiz carrega as metricas reais do turno
# (accountingScope="turn-inclusive", ja contabilizadas em totals/byAgent
# exatamente como antes desta mudanca).
def buildExecutionsForSession($turns; $markers; $structuralSubagentCalls):
  markersAtEachIndex($turns; $markers) as $markersAtIdx
  | [ range(0; ($turns | length)) as $i
      | ($turns[$i]) as $t
      | ($markersAtIdx[$i]) as $atIdx
      | ($t.agentName // null) as $rootAgent
      | execIdRoot($t.sessionId; $t.requestId) as $rootId
      | (markerForNode($atIdx; $rootAgent)) as $rootMarker
      | (
          {
            executionId: $rootId,
            parentExecutionId: null,
            sessionId: ($t.sessionId // null),
            requestId: $t.requestId,
            toolCallId: null,
            depth: 0,
            role: "orchestrator",
            agentName: $rootAgent,
            agentKind: agentKindFor($rootAgent),
            modelId: ($t.modelId // null),
            modelSource: "transcript-request",
            outcome: ($rootMarker.outcome // null),
            turnState: ($t.turnState // null),
            accountingScope: "turn-inclusive",
            promptTokens: ($t.tokens.prompt // 0),
            completionTokens: ($t.tokens.completion // 0),
            copilotCredits: ($t.credits // 0),
            skills: skillsFromMarker($rootMarker),
            instructions: instructionsFromMarker($rootMarker),
            provenance: {
              agentName: provenanceForRootAgent($t.agentResolvedVia),
              modelId: (if ($t.modelId // null) != null then { source: "transcript-request", confidence: "high" } else { source: "transcript-request", confidence: "none" } end)
            },
            limitations: []
          }
        ) as $rootNode
      | (
          [ ($t.subagentCalls // [])[]
            | . as $sc
            | ($sc.agentName | normalizeAgentName) as $childAgent
            | (markerForNode($atIdx; $childAgent)) as $childMarker
            | {
                executionId: execIdChild($t.sessionId; $t.requestId; $sc.toolCallId),
                parentExecutionId: $rootId,
                sessionId: ($t.sessionId // null),
                requestId: $t.requestId,
                toolCallId: $sc.toolCallId,
                depth: 1,
                role: "subagent",
                agentName: $childAgent,
                agentKind: agentKindFor($childAgent),
                modelId: ($sc.modelName // null),
                modelSource: "transcript-subagent-tool",
                outcome: ($childMarker.outcome // null),
                turnState: null,
                accountingScope: "unallocated",
                promptTokens: null,
                completionTokens: null,
                copilotCredits: null,
                skills: skillsFromMarker($childMarker),
                instructions: instructionsFromMarker($childMarker),
                provenance: {
                  agentName: { source: "transcript-subagent-tool", confidence: "high" },
                  modelId: (if ($sc.modelName // null) != null then { source: "transcript-subagent-tool", confidence: "high" } else { source: "transcript-subagent-tool", confidence: "none" } end)
                },
                limitations: ["subagent-metrics-inclusive"]
              }
          ]
        ) as $childNodes
      | [$rootNode] + $childNodes
    ]
  | flatten as $turnExecutions
  | ( [ ($structuralSubagentCalls // [])[]
        | {
            executionId: execIdStructural($turns[0].sessionId // null; .eventId),
            parentExecutionId: null,
            sessionId: ($turns[0].sessionId // null),
            requestId: null,
            toolCallId: (.toolCallId // null),
            depth: 0,
            role: "subagent",
            agentName: (.agentName | normalizeAgentName),
            agentKind: agentKindFor((.agentName // null) | normalizeAgentName),
            modelId: null,
            modelSource: "copilot-transcript",
            outcome: null,
            turnState: null,
            accountingScope: "unallocated",
            promptTokens: null,
            completionTokens: null,
            copilotCredits: null,
            observedCredits: (.observedCredits // null),
            metricSource: (.metricSource // "copilot-transcript"),
            reconciliationStatus: (.reconciliationStatus // "unreconciled"),
            confidence: (.confidence // "none"),
            skills: [],
            instructions: [],
            provenance: {
              agentName: { source: "copilot-transcript", confidence: "high" },
              modelId: { source: "copilot-transcript", confidence: "none" }
            },
            limitations: ["subagent-parent-unresolved"]
          }
        ] ) as $structuralExecutions
      | $turnExecutions + $structuralExecutions;

# executionSummaryFor: contagens/listas deduplicadas para um escopo
# (bloco ou topo) ja fatiado de $allExecutions. attribution segue a mesma
# logica de tres estados usada em quality.agentAttribution (exact/partial/
# none), aqui aplicada a agentName de CADA no da arvore (raiz + filhos).
def executionSummaryFor($executions):
  ($executions | map(select(.role == "orchestrator"))) as $roots
  | ($executions | map(select(.role == "subagent"))) as $children
  | ($roots | map(.agentName) | map(select(. != null)) | unique) as $rootAgentNames
  | {
      rootAgentName: (
        if ($rootAgentNames | length) == 1 then $rootAgentNames[0]
        elif ($rootAgentNames | length) == 0 then null
        else "mixed" end
      ),
      executionCount: ($executions | length),
      subagentCount: ($children | length),
      detectedSubagentCount: ($children | length),
      reconciledSubagentCount: ($children | map(select(.requestId != null and (.reconciliationStatus // "parent-request") != "unreconciled")) | length),
      unreconciledSubagentCount: ($children | map(select(.requestId == null or (.reconciliationStatus // "parent-request") == "unreconciled")) | length),
      maxDepth: ($executions | map(.depth) | (max // 0)),
      agentNames: ($executions | map(.agentName) | map(select(. != null)) | unique | sort),
      modelIds: ($executions | map(.modelId) | map(select(. != null)) | unique | sort),
      skills: ($executions | map(.skills[]?.name) | unique | sort),
      instructions: ($executions | map(.instructions[]?.name) | unique | sort),
      attribution: (
        if ($executions | length) == 0 then "none"
        elif ($executions | all(.agentName != null)) then "exact"
        elif ($executions | any(.agentName != null)) then "partial"
        else "none" end
      )
    };

($prev // emptyBase) as $base0
| ($turnsSessions[0] // []) as $allSessionsRaw
| ($ledger.turns // {}) as $claimTurns
| ($ledger.markers // {}) as $claimMarkers

# --- 0. Validação de contrato (schema 1.0 apenas) --------------------------
#
# O schema 1.0 é um reinício deliberado do contrato: não há migrador nem
# fallback para qualquer schema anterior (ver /memories/session/plan.md e
# decisions.md). Um artefato já commitado com `schemaVersion` ausente ou
# diferente de "1.0" (inclusive formatos históricos com `sessions[]`/
# `commits[]`/`pending` no topo) é um contrato incompatível — abortamos em
# vez de converter silenciosamente. `error()` propaga para aggregate.sh, que
# já trata qualquer falha de jq como fail-open (loga em collector.log e
# preserva o arquivo existente sem sobrescrevê-lo — nunca bloqueia o commit).
| (
    if $prev != null and (($prev.schemaVersion // null) != "1.0") then
      error(
        "schemaVersion incompatível em .1flow/metrics: \""
        + (($prev.schemaVersion // null) | if . == null then "ausente" else tostring end)
        + "\" — apenas \"1.0\" é aceito. Não há migração automática: apague ou regenere o artefato antes de prosseguir."
      )
    elif $prev != null and (
      ($prev | has("sessions"))
      or ($prev | has("commits"))
      or ($prev | has("pending"))
      or ($prev | has("byTool"))
      or (($prev.quality // {}) | has("knownLimitations"))
      or (($prev.quality // {}) | has("sourceFormatVersion"))
    ) then
      error("artefato incompatível: chaves legadas não são aceitas no contrato 1.0")
    else . end
  )
| ($base0.blocks // []) as $prevBlocksRaw
| ($prevBlocksRaw | sort_by(.sequence // 0)) as $committedBlocks
| ($base0 | del(.sessions, .commits, .pending)) as $base
| ( [ $committedBlocks[].sessions[]?.turns[]?.requestId ] | map(select(. != null)) ) as $committedRequestIds
| ( ($committedBlocks | map(.sequence // 0) | max // 0) + 1 ) as $nextSequence

# --- 2. Sessões históricas (a partir dos blocos já congelados) — union com
#        turnos novos, exatamente como $base.sessions fazia nos schemas
#        anteriores (ver seção 3). Um turno já commitado é FROZEN — não é
#        reescrito em blocks[] mesmo que apareça de novo aqui —, mas ainda
#        entra na resolução de agente (seção 5b) para que o SPAN de um
#        marcador que cruza a fronteira de um bloco continue correto.
| (
  ( [ $committedBlocks[].sessions[]? ] )
    | group_by(.sessionId)
    | map({
        sessionId: .[0].sessionId,
        startedAt: ([.[].startedAt] | map(select(. != null)) | sort | (first // .[0].startedAt)),
        hostType: (.[0].hostType // "vscode"),
        structuralSubagentCalls: ([.[].structuralSubagentCalls[]?] | unique_by(.toolCallId)),
        turns: ([.[].turns[]?] | group_by(.requestId) | map(.[-1]))
      })
  ) as $historicalSessions

# --- 3. Une sessões/turnos (dedupe por requestId), filtrando por posse ------
#
# Diferente da arquitetura anterior (baseada em hooks), NENHUM turno carrega
# sua própria branch — a filtragem é feita consultando o ledger de posse
# (claims.jq), que atribuiu cada requestId a um repo+branch no momento em
# que foi reivindicado (git pre-commit). Sessões sem nenhum turno reivindicado
# para nós são descartadas.
| (
    $allSessionsRaw
    | map(
        . as $s
        | {
            sessionId: $s.sessionId,
            startedAt: $s.startedAt,
            hostType: ($s.hostType // "vscode"),
            structuralSubagentCalls: ($s.structuralSubagentCalls // []),
            turns: ([ $s.turns[]? | select((.requestId // null) != null and claimedByUs($claimTurns[.requestId])) ])
          }
      )
    | map(select((.turns | length) > 0))
  ) as $newTurnSessions
| (
    ($historicalSessions + [
      $newTurnSessions[] | {
        sessionId, startedAt, hostType: (.hostType // "vscode"),
        structuralSubagentCalls: (.structuralSubagentCalls // []),
        turns
      }
    ])
    | group_by(.sessionId)
    | map({
        sessionId: .[0].sessionId,
        startedAt: ([.[].startedAt] | map(select(. != null)) | sort | (first // .[0].startedAt)),
        endedAt: null,
        hostType: (.[0].hostType // "vscode"),
        structuralSubagentCalls: ([.[].structuralSubagentCalls[]?] | unique_by(.toolCallId)),
        turns: (
          [.[].turns[]?]
          | group_by(.requestId)
          | map(.[-1])
          | sort_by(.startedAt // "")
        )
      })
    | sort_by(.sessionId)
  ) as $mergedSessions

# --- 4. Modelo por sessão (para fallback de janela de contexto) --------
| ( [ $allSessionsRaw[] | { sessionId, selectedModel } ] ) as $sessionModels

# --- 5. Todos os turnos achatados (histórico completo: commitados + pendentes,
#        usado para o resumo CUMULATIVO do topo) --------------------------
| ( [ $mergedSessions[].turns[] ] ) as $allTurns

# --- 6. Totais derivados de turnos (recomputados a cada execução, pois
#        turnos são idempotentes por requestId) -------------------------
| ($allTurns | map(.tokens.prompt // 0) | add // 0) as $promptTokens
| ($allTurns | map(.tokens.completion // 0) | add // 0) as $completionTokens
| ($allTurns | map(.credits // 0) | add // 0) as $credits
| ($allTurns | map(.timing.elapsedMs // 0) | add // 0) as $wallClockMs
| ($allTurns | map(.timing.ttftMs)) as $ttfts

# --- 7. Marcadores reivindicados por nós (agente, outcome, skills) --------
#
# Retroatividade (ADR-0006): o ledger é a fonte de POSSE (nunca reivindica de
# novo uma chave já existente), então um marcador reivindicado ANTES desta
# versão jamais ganharia `requestId` só por estar no ledger. Como
# tel_extract_markers_all re-varre o transcript INTEIRO a cada execução, o
# `requestId` volta a ficar disponível a cada rodada para qualquer sessão
# cujo transcript ainda exista localmente — usado aqui apenas para
# ENRIQUECER (nunca para reivindicar) os marcadores já possuídos pelo ledger.
| ($markerLines // []) as $freshMarkerLines
| (
    $freshMarkerLines
    | map({ key: ((.sessionId // "") + "#" + ((.ordinal // 0) | tostring)), value: . })
    | from_entries
  ) as $freshMarkersByKey
| (
    $claimMarkers
    | to_entries
    | map(.value)
    | map(select(claimedByUs(.)))
    | map(
        . as $claimedMarker
        | ($freshMarkersByKey[(($claimedMarker.sessionId // "") + "#" + (($claimedMarker.ordinal // 0) | tostring))].requestId) as $freshRequestId
        | if ($claimedMarker.requestId == null) and ($freshRequestId != null)
          then ($claimedMarker + { requestId: $freshRequestId })
          else $claimedMarker
          end
      )
  ) as $markersIn

# --- 7c. Cross-check branch/repo auto-declarados no marcador (ver
#         instructions .../ai-usage-telemetry.instructions.md, campos
#         opcionais `branch`/`repo`). NUNCA usado como fonte de posse — o
#         ledger de posse (claims.jq) permanece a UNICA autoridade de
#         atribuicao, pois o marcador e auto-declarado pelo proprio agente
#         (podendo estar desatualizado ou, no limite, alucinado). Serve
#         apenas para (a) contabilizar divergencia como sinal de qualidade
#         e (b) desempatar posse multi-root (secao 7d). Um marcador sem os
#         campos opcionais nunca conta como divergencia (fail-open).
# IMPORTANTE: o marcador carrega `branchSlug` (mesma forma de
# tel_branch_slug(), sem barras) — a comparacao usa $branchSlug (tambem
# ja "sluggificado" pelo chamador), NUNCA $branch (nome bruto da branch,
# com "/"), que sempre divergiria de qualquer slug por construcao.
| (
    $markersIn
    | map(select(
        ((.branchSlug // null) != null and .branchSlug != $branchSlug)
        or ((.repoName // null) != null and .repoName != $repo)
      ))
    | length
  ) as $branchMarkerMismatches

# --- 7b. Resolução de agente por turno via join exato marcador<->turno por
#         requestId, com atribuição por SPAN CIENTE DE AMBIGUIDADE (ver
#         ADR-0007, que remove o fallback posicional introduzido pela
#         emenda ADR-0006). O transcript do VS Code NUNCA expõe o nome do
#         modo customizado por turno — o campo bruto `.agent.name` é sempre o
#         literal "agent" (agente genérico embutido do VS Code); o único
#         lugar onde o nome real do agente (fiserv-plan, fiserv-dod, ...)
#         aparece é no marcador de texto emitido pelo próprio agente ao
#         final da resposta, e `tel_extract_markers_all` agora varre
#         REQUEST A REQUEST — o `requestId` de origem é resolvível para
#         praticamente todo marcador (ver ADR-0007, Fase 1).
#
#         Por sessão, com turnos ordenados cronologicamente e marcadores
#         ordenados por `ordinal`:
#           1. Cada marcador é resolvido ao ÍNDICE do turno cujo requestId
#              corresponde ao seu próprio requestId (`null` se o marcador
#              não tiver requestId, ou se ele não corresponder a nenhum
#              turno desta sessão).
#           2. Marcador RESOLVIDO reivindica o intervalo
#              (últimoResolvido, idx] — cobre continuação de resposta (N
#              turnos, 1 marcador) e turno após o último marcador permanece
#              `null` (unknown). Múltiplos marcadores no MESMO índice
#              (subagentes): o de maior `ordinal` prevalece — é o agente
#              pai, que emite o próprio marcador por último.
#           3. Marcador IRRESOLÚVEL nunca é ignorado silenciosamente: ele
#              marca uma ambiguidade. O PRÓXIMO marcador resolvido, ao
#              encontrar essa ambiguidade pendente, reivindica APENAS o
#              próprio índice (não o intervalo inteiro) — o trecho ambíguo
#              entre o último resolvido e este novo marcador permanece
#              `null` (unknown). Nunca se adivinha a atribuição.
#         Método por sessão: "exact" (todo marcador resolveu), "partial"
#         (pelo menos um não resolveu, mas houve atribuição), "none" (nenhum
#         turno pôde ser atribuído). Ver quality.agentAttribution (seção 9). -
| def resolveAgentsForSession($turns; $markers):
  ($turns | length) as $n
  | if $n == 0 then { names: [], method: "none" }
    elif ($markers | length) == 0 then { names: [range(0; $n) | null], method: "none" }
    else
      ($turns | map(.requestId)) as $turnReqIds
      | (
          $markers
          | sort_by(.ordinal)
          | map(
              . as $marker
              | ($marker.requestId) as $rid
              | { agent: $marker.agent, idx: (if $rid == null then null else ($turnReqIds | index($rid)) end) }
            )
        ) as $orderedPairs
      | (
          reduce $orderedPairs[] as $pair
            ({ names: [range(0; $n) | null], anyResolved: false, anyUnresolved: false, lastResolvedIdx: -1, pendingAmbiguous: false };
              if $pair.idx == null then
                # Marcador irresolúvel: marca ambiguidade pendente, mas nunca
                # avança lastResolvedIdx — o PRÓXIMO marcador resolvido decide
                # (via pendingAmbiguous) se reivindica só o próprio índice.
                (.anyUnresolved = true) | (.pendingAmbiguous = true)
              else
                (.names) as $prevNames
                | (
                    # Início do intervalo reivindicado por este marcador:
                    # - se há ambiguidade pendente (marcador anterior irresolúvel),
                    #   reivindica SOMENTE o próprio índice — o trecho ambíguo
                    #   entre o último resolvido e este marcador permanece unknown;
                    # - se este índice já foi coberto por um marcador anterior
                    #   (mesmo requestId, ex. subagente + agente pai), reivindica
                    #   SOMENTE o próprio índice — o de maior ordinal (processado
                    #   por último) prevalece, sem re-expandir o intervalo;
                    # - caso contrário, cobre todo o intervalo aberto desde o
                    #   último índice resolvido (continuação de resposta: N
                    #   turnos, 1 marcador no último).
                    if .pendingAmbiguous then $pair.idx
                    elif $pair.idx <= .lastResolvedIdx then $pair.idx
                    else (.lastResolvedIdx + 1)
                    end
                  ) as $rangeStart
                | (
                    [ range(0; $n) | if . >= $rangeStart and . <= $pair.idx then $pair.agent else $prevNames[.] end ]
                  ) as $newNames
                | {
                    names: $newNames,
                    anyResolved: true,
                    anyUnresolved: .anyUnresolved,
                    lastResolvedIdx: ([$pair.idx, .lastResolvedIdx] | max),
                    pendingAmbiguous: false
                  }
              end
            )
        ) as $reduced
      | {
          names: $reduced.names,
          method: (
            if $reduced.anyResolved and $reduced.anyUnresolved then "partial"
            elif $reduced.anyResolved then "exact"
            else "none"
            end
          )
        }
    end;

# resolveNativeMode($turn): fallback de identidade de agente/modo quando
# NENHUM marcador semantico resolveu este turno (ver spike de fidelidade,
# /memories/session/telemetry-spike.md secao B). So e consultado quando a
# resolucao por marcador (span) resultou em null para o turno — nunca
# sobrepoe uma resolucao ja feita por marcador. Baseado exclusivamente em
# modeInfo.{uriPath,uriScheme,isBuiltin,telemetryModeId} (metadados
# estruturais de caminho de arquivo/booleano/enum, nunca
# modeInstructions.content/name nem modeInfo.telemetryModeName — este
# ultimo vem HASHEADO pelo VS Code para agentes custom nao reconhecidos,
# ex. "-1786908370" em vez de "fiserv-plan").
#   - sem uriPath e isBuiltin=true: modo builtin puro (ex. "agent") -> vscode:<telemetryModeId>
#   - uriPath em vscode-userdata:.../globalStorage/github.copilot-chat/<x>-agent/<Nome>.agent.md:
#     modo nativo shipped pela extensao (Ask/Plan) -> vscode:<nome em minusculas>
#   - uriPath em file://.../<slug>.agent.md (fora de globalStorage): agente
#     custom definido no repo (fiserv-* ou outro) -> <slug> (identico ao
#     valor `agent=` que o proprio agente emitiria no marcador)
#   - nenhum dos casos: null (nunca adivinha)
def resolveNativeMode($turn):
  ($turn.modeInfo.uriPath // null) as $uriPath
  | ($turn.modeInfo.uriScheme // null) as $uriScheme
  | ($turn.modeInfo.isBuiltin // null) as $isBuiltin
  | ($turn.modeInfo.telemetryModeId // null) as $telemetryModeId
  | if $uriPath == null then
      if $isBuiltin == true and $telemetryModeId != null then
        { agentName: ("vscode:" + $telemetryModeId) }
      else null
      end
    elif $uriScheme == "vscode-userdata" and ($uriPath | test("globalStorage/github\\.copilot-chat/"; "i")) then
      ($uriPath | split("/") | last | rtrimstr(".agent.md") | ascii_downcase) as $modeName
      | { agentName: ("vscode:" + $modeName) }
    elif $uriScheme == "file" then
      ($uriPath | split("/") | last | rtrimstr(".agent.md")) as $slug
      | { agentName: $slug }
    else null
    end;
(
    $markersIn
    | group_by(.sessionId)
    | map({ sessionId: .[0].sessionId, markers: (sort_by(.ordinal)) })
  ) as $markersBySession
| (
    $mergedSessions
    | map(
        . as $s
        | (($markersBySession | map(select(.sessionId == $s.sessionId)) | first | .markers) // []) as $sessionMarkers
        | resolveAgentsForSession($s.turns; $sessionMarkers)
      )
  ) as $resolvedForSessions
| ( $resolvedForSessions | map(.names) ) as $resolvedAgentNamesBySession
| (
    ($resolvedForSessions | map(.method)) as $methods
    | if ($methods | any(. == "partial")) then "partial"
      elif ($methods | any(. == "exact")) then "exact"
      else "none"
      end
  ) as $agentAttributionMethod
| (
    [ range(0; ($mergedSessions | length))
      | ($mergedSessions[.]) as $s
      | ($resolvedAgentNamesBySession[.]) as $names
      | $s
      | .turns = [
          range(0; ($s.turns | length)) as $i
          | ($s.turns[$i]) as $rawTurn
          | ($names[$i] // null) as $markerAgentName
          | (if $markerAgentName != null then null else resolveNativeMode($rawTurn) end) as $modeResolved
          | (
              $rawTurn + {
                agentName: (($markerAgentName // $modeResolved.agentName // null) | normalizeAgentName),
                agentResolvedVia: (
                  if $markerAgentName != null then "marker"
                  elif $modeResolved != null then "mode"
                  else null end
                )
              }
            )
          # Remove campos de turno declarados no schema 1.1 mas nunca
          # emitidos pelo gerador (dependiam de agent hooks) — defesa
          # adicional contra chaves orfas vindas de um $prev legado, mesmo
          # que o gerador atual nunca os tenha escrito.
          | del(.isSubagent, .parentAgentId, .toolCalls, .compaction, .outcome, .userPromptChars, .responseChars)
        ]
      | .endedAt = ( [ .turns[].completedAt ] | map(select(. != null) | turnTimeToIso) | map(select(. != null)) | sort | (last // null) )
    ]
  ) as $resolvedSessions
| ( [ $resolvedSessions[].turns[] ] ) as $allTurnsResolved

# --- 7c. executions[]/executionSummary CUMULATIVOS (schema 5.0, ver
#         ADR-0011). $allExecutionsUnindexed cobre TODOS os turnos ja
#         resolvidos (commitados + pendentes) — cada bloco/o topo recorta
#         este mesmo array por requestId (reindexExecutions() reatribui
#         `sequence` 0..N-1 dentro do recorte, nunca globalmente). Reusa
#         $markersBySession ja calculado na secao 7b (nao recomputa join de
#         marcador por sessao).
| (
    $resolvedSessions
    | map(
        . as $s
        | (($markersBySession | map(select(.sessionId == $s.sessionId)) | first | .markers) // []) as $sessionMarkersRaw
        | buildExecutionsForSession($s.turns; $sessionMarkersRaw; $s.structuralSubagentCalls)
      )
    | flatten
  ) as $allExecutionsUnindexed
| ( $allExecutionsUnindexed | reindexExecutions(.) ) as $topExecutions
| executionSummaryFor($topExecutions) as $topExecutionSummary
| ($topExecutionSummary.unreconciledSubagentCount // 0) as $topUnreconciledSubagentCount

# --- 8. byModel/byAgent CUMULATIVOS (branch inteira: commitados + pendentes) -
| computeByModel($allTurns; $sessionModels) as $byModel
| (
    $allTurnsResolved
    | group_by(.agentName // "unknown")
    | map({
        agentName: (.[0].agentName // "unknown"),
        resolutionKind: (
          ([.[] | .agentResolvedVia] | unique) as $kinds
          | if ($kinds | length) == 1 then $kinds[0] else "mixed" end
        ),
        invocations: length,
        promptTokens: (map(.tokens.prompt // 0) | add),
        completionTokens: (map(.tokens.completion // 0) | add),
        durationMs: (map(.timing.elapsedMs // 0) | add),
        copilotCredits: (map(.credits // 0) | add),
        outcomes: { approved: 0, blocked: 0, error: 0 },
        skillsUsed: []
      })
  ) as $byAgentFromTurns
| (
    $markersIn
    | map(select((.agent // "") != ""))
    | map(.agent |= normalizeAgentName)
    | group_by(.agent)
    | map({
        agentName: .[0].agent,
        resolutionKind: null,
        invocations: 0, promptTokens: 0, completionTokens: 0, durationMs: 0, copilotCredits: 0,
        outcomes: {
          approved: (map(select(.outcome == "approved")) | length),
          blocked: (map(select(.outcome == "blocked")) | length),
          error: (map(select(.outcome == "error")) | length)
        },
        skillsUsed: ([.[].skills[]?] | unique)
      })
  ) as $byAgentFromMarkers
| (
    ($byAgentFromTurns + $byAgentFromMarkers)
    | group_by(.agentName)
    | map(
        . as $group
        | ($group | map(.invocations) | add) as $totalInvocations
        | {
            agentName: $group[0].agentName,
            invocations: $totalInvocations,
            promptTokens: ($group | map(.promptTokens) | add),
            completionTokens: ($group | map(.completionTokens) | add),
            durationMs: ($group | map(.durationMs) | add),
            copilotCredits: ($group | map(.copilotCredits) | add),
            outcomes: {
              approved: ($group | map(.outcomes.approved) | add),
              blocked: ($group | map(.outcomes.blocked) | add),
              error: ($group | map(.outcomes.error) | add)
            },
            skillsUsed: ($group | map(.skillsUsed[]?) | unique),
            agentKind: agentKindFor($group[0].agentName),
            # "turns": ha pelo menos 1 turno real (tokens/duracao/creditos)
            # atribuido a este agente, com PELO MENOS um deles correlacionado
            # por marcador semantico (join exato por requestId — ver ADR-0007).
            # "mode": ha turnos reais, mas TODOS foram atribuidos apenas pelo
            # fallback de modeInfo (ver resolveNativeMode), sem nenhum
            # marcador correlacionado — cobre native VS Code modes
            # (agent/ask/plan nativos) e agentes fiserv-* cujo marcador nao
            # foi resolvido/emitido nesta sessao. "marker-only": o item
            # existe apenas porque um marcador citou este agente, sem nenhum
            # turno correlacionado — os contadores numericos acima sao 0 e
            # nao representam consumo real (ver schema/README).
            attributionSource: (
              if $totalInvocations == 0 then "marker-only"
              else (
                ($group | map(.resolutionKind) | map(select(. != null))) as $kinds
                | if ($kinds | any(. == "marker" or . == "mixed")) then "turns"
                  elif ($kinds | any(. == "mode")) then "mode"
                  else "turns" end
              )
              end
            )
          }
      )
    | sort_by(.agentName)
  ) as $byAgent

# --- 9. Novo bloco incremental e montagem final de blocks[] ------------------
#
# Particiona os turnos resolvidos entre o que já está congelado em um bloco
# `committed` (descartado aqui, permanece intocado) e o que ainda não foi
# commitado. Este último vira o bloco `staged`, recomputado DO ZERO a cada
# execução (nunca incrementado sobre o bloco staged anterior) — turnos são
# idempotentes por requestId, então reprocessar o conjunto completo não pode
# dobrar contagem.
#
# Sem turnos pendentes, nenhum bloco staged é emitido: o artefato fica só com
# os blocos congelados, em vez de carregar um bloco vazio.
| (
    $resolvedSessions
    | map({
      sessionId, startedAt, endedAt, hostType, structuralSubagentCalls,
        turns: (.turns | map(select((.requestId as $rid | ($committedRequestIds | index($rid))) == null)))
      })
    | map(select((.turns | length) > 0))
  ) as $stagedSessions
| ( [ $stagedSessions[].turns[] ] ) as $stagedTurns
| ( [ $stagedTurns[].requestId ] | map(select(. != null)) ) as $stagedRequestIds
# O requestId precisa ser vinculado ANTES de entrar em index(): dentro do
# argumento, `.` ja e o proprio array de ids, nao o marcador.
| ( $markersIn | map(. as $m | select(($m.requestId // null) != null and ($stagedRequestIds | index($m.requestId)) != null)) ) as $stagedMarkers
| ($stagedTurns | map(.tokens.prompt // 0) | add // 0) as $stagedPromptTokens
| ($stagedTurns | map(.tokens.completion // 0) | add // 0) as $stagedCompletionTokens
| ($stagedTurns | map(.credits // 0) | add // 0) as $stagedCredits
| ($stagedTurns | map(.timing.elapsedMs // 0) | add // 0) as $stagedWallClockMs
| ($stagedTurns | map(.timing.ttftMs)) as $stagedTtfts
| ( [ $allExecutionsUnindexed[] | . as $execution | select(
      (($stagedRequestIds | index($execution.requestId // null)) != null)
      or (($execution.requestId == null) and (($stagedSessions | map(.sessionId) | index($execution.sessionId)) != null))
    ) ] | reindexExecutions(.) ) as $stagedExecutions
| (
    if ($stagedTurns | length) == 0 then null
    else
      {
        blockId: blockIdFor($nextSequence),
        sequence: $nextSequence,
        blockOrigin: "collector",
        totals: {
          sessions: ($stagedSessions | length),
          turns: ($stagedTurns | length),
          promptTokens: $stagedPromptTokens,
          completionTokens: $stagedCompletionTokens,
          totalTokens: ($stagedPromptTokens + $stagedCompletionTokens),
          copilotCredits: $stagedCredits,
          wallClockMs: $stagedWallClockMs,
          ttftMsP50: percentile($stagedTtfts; 50),
          ttftMsP95: percentile($stagedTtfts; 95),
          # Diff que está prestes a virar commit (git diff --cached).
          filesTouched: ($stagedDiffStats.filesTouched // 0),
          linesAdded: ($stagedDiffStats.linesAdded // 0),
          linesRemoved: ($stagedDiffStats.linesRemoved // 0)
        },
        byModel: computeByModel($stagedTurns; $sessionModels),
        byAgent: computeByAgentSimple($stagedTurns),
        sessions: $stagedSessions,
        contextProfile: computeContextProfile($stagedTurns),
        sdlc: computeSdlcFor($stagedMarkers),
        executions: $stagedExecutions,
        executionSummary: executionSummaryFor($stagedExecutions)
      }
    end
  ) as $nextBlock
# Blocos congelados vindos de artefatos 3.x não têm contextProfile/sdlc/
# executions próprios (esses campos só existiam no topo, ou não existiam
# antes do schema 5.0). Preenchemos uma única vez, a partir dos turnos que
# o próprio bloco já carrega — enriquecimento, nunca recomputação:
# totals/byModel/byAgent de um bloco committed permanecem exatamente como
# foram congelados.
| (
    (
      $committedBlocks
      | map(
          . as $b
          | ( [ $b.sessions[]?.turns[]? ] ) as $bTurns
          | ( [ $bTurns[].requestId ] | map(select(. != null)) ) as $bReqIds
          | $b
            + { contextProfile: ($b.contextProfile // computeContextProfile($bTurns)) }
            + { sdlc: ($b.sdlc // computeSdlcFor([ $markersIn[] | . as $m | select(($m.requestId // null) != null and ($bReqIds | index($m.requestId)) != null) ])) }
            + (
                if ($b.executions // null) != null then {}
                else
                  ( [ $allExecutionsUnindexed[] | . as $execution | select(
                        (($bReqIds | index($execution.requestId // null)) != null)
                        or (($execution.requestId == null) and (($b.sessions // []) | map(.sessionId) | index($execution.sessionId)) != null)
                      ) ] | reindexExecutions(.) ) as $bExecutions
                  | { executions: $bExecutions, executionSummary: executionSummaryFor($bExecutions) }
                end
              )
        )
    )
    + (if $nextBlock == null then [] else [ $nextBlock ] end)
  ) as $blocks

# --- 10. contextProfile CUMULATIVO — composição média do prompt na branch
#         inteira, renormalizada para somar 100 (ver computeContextProfile) -
| computeContextProfile($allTurns) as $topContextProfile

# --- 11. sdlc CUMULATIVO — DoD, gate blocks e agentes invocados na branch
#         inteira. `agentsInvoked` vem de $byAgent (e não só dos marcadores)
#         para incluir também agentes resolvidos apenas por turno/modo. -----
| ( computeSdlcFor($markersIn) + { agentsInvoked: (($byAgent | map(.agentName)) | unique | sort) } ) as $topSdlc

# --- 12. window ------------------------------------------------------------
# firstEventAt normalizado para ISO 8601 via turnTimeToIso (auto-cura):
# artefatos gravados por versoes antigas do coletor podiam persistir este
# campo como epoch ms cru (numero) quando $starts estava vazio nesta rodada
# e o valor era apenas herdado de $base.window.firstEventAt sem conversao —
# turnTimeToIso aceita numero OU string e sempre normaliza para ISO 8601.
| ( [ $mergedSessions[].startedAt ] | map(select(. != null)) ) as $starts
| (
    if ($starts | length) > 0 then ($starts | sort | first) else ($base.window.firstEventAt | turnTimeToIso) end
  ) as $firstEventAt
# activeDays: dias UTC distintos entre os turnos ja filtrados pelo ledger,
# SEMPRE recomputado a partir do zero (nunca incrementado sobre o valor
# anterior) -- turnos sao idempotentes por requestId, entao reprocessar o
# conjunto completo a cada execucao nao pode dobrar a contagem.
| ( [ $allTurns[].startedAt ] | map(select(. != null) | turnTimeToIso | select(. != null) | .[0:10]) | unique | length ) as $activeDays

# --- 12b. degradedReasons enriquecido (ADR-0009) — $degradedReasons chega
# como argumento (aggregate.sh ja inclui o motivo de featureKey vazio); aqui
# acrescentamos sinais que so sao conhecidos DENTRO deste jq (mismatches de
# branch/repo no marcador e vetos aplicados pelo ledger nesta rodada).
# Nunca reescreve o array recebido, apenas concatena.
| ( $degradedReasons
    + (if $branchMarkerMismatches > 0 then ["quality.branchMarkerMismatches=" + ($branchMarkerMismatches | tostring) + " — marcador(es) sem requestId resolvido declararam branch/repo diferente do atual (fallback por sessao, nao vetavel por requestId — ver ADR-0009)"] else [] end)
    + (if (($vetoedTurns // 0) > 0) or (($vetoedMarkers // 0) > 0) then ["quality.vetoedTurns=" + (($vetoedTurns // 0) | tostring) + " quality.vetoedMarkers=" + (($vetoedMarkers // 0) | tostring) + " — turno(s)/marcador(es) excluidos nesta rodada por declararem branch/repo diferente do atual (ver ADR-0009)"] else [] end)
  ) as $finalDegradedReasons

# --- 12c. limitationCodes (schema 4.0, ver ADR-0010) -----------------------
#
# Substitui quality.knownLimitations, que carregava a prosa completa de cada
# limitação — idêntica em todo artefato de todo repositório, ~8 KB por
# arquivo — dentro do dado versionado. O texto de cada código vive no
# README.md deste diretório e no mapa de rótulos do frontend; aqui vai só o
# identificador. Os dois últimos códigos são CONDICIONAIS: só aparecem quando
# efetivamente aplicáveis a este artefato, em vez de afirmar uma limitação
# que não ocorreu.
| (
    [
      "no-agent-hooks",
      "transcript-unstable",
      "marker-span-attribution",
      "ledger-branch-ownership",
      "multiroot-first-claim",
      "max-sessions-cap",
      "marker-veto-only",
      "turn-state-includes-failed"
    ]
    + (if $topUnreconciledSubagentCount > 0 then ["subagent-unreconciled"] else [] end)
    + (if ($byModel | any(.contextOverflow == true)) then ["context-utilization-overflow"] else [] end)
  ) as $limitationCodes

# --- 13. Monta o documento final -------------------------------------------
| $base
| .schemaVersion = "1.0"
| .generator = "1flow-usage-telemetry"
| .collectorVersion = $collectorVersion
| .generatedAt = $generatedAt
| .identity = $identity
| .scope = $scope
| .window = {
    firstEventAt: $firstEventAt,
    lastEventAt: $generatedAt,
    activeDays: $activeDays
  }
| .totals = {
    sessions: ($mergedSessions | length),
    turns: ($allTurns | length),
    promptTokens: $promptTokens,
    completionTokens: $completionTokens,
    totalTokens: ($promptTokens + $completionTokens),
    copilotCredits: $credits,
    wallClockMs: $wallClockMs,
    ttftMsP50: percentile($ttfts; 50),
    ttftMsP95: percentile($ttfts; 95),
    filesTouched: ($diffStats.filesTouched // .totals.filesTouched // 0),
    linesAdded: ($diffStats.linesAdded // .totals.linesAdded // 0),
    linesRemoved: ($diffStats.linesRemoved // .totals.linesRemoved // 0),
    byTurnState: (
      $allTurns
      | group_by(.turnState // "unknown")
      | map({
          turnState: (.[0].turnState // "unknown"),
          turns: length,
          promptTokens: (map(.tokens.prompt // 0) | add),
          completionTokens: (map(.tokens.completion // 0) | add),
          copilotCredits: (map(.credits // 0) | add)
        })
      | sort_by(.turnState)
    )
  }
| .byModel = $byModel
| .byAgent = $byAgent
| del(.byTool)
| .contextProfile = $topContextProfile
| .blocks = $blocks
| .executions = $topExecutions
| .executionSummary = $topExecutionSummary
| .sdlc = $topSdlc
| .quality = {
  completeness: (if $topUnreconciledSubagentCount > 0 then "partial" else $completeness end),
    degradedReasons: $finalDegradedReasons,
    limitationCodes: $limitationCodes,
    agentAttribution: $agentAttributionMethod,
    branchMarkerMismatches: $branchMarkerMismatches,
    vetoedTurns: ($vetoedTurns // 0),
    vetoedMarkers: ($vetoedMarkers // 0)
  }

