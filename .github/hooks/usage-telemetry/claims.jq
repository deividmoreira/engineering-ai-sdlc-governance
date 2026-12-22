#
# 1Flow Usage Telemetry — claims.jq
#
# Ledger de posse: atribui cada turno/marcador novo (ainda nao reivindicado)
# ao repositorio+branch vigentes no momento do commit atual. E a unica fonte
# de atribuicao de branch nesta arquitetura sem agent hooks (nao ha hook no
# instante de cada turno para carimbar a branch com seguranca — ver
# adr/0002-telemetria-sem-agent-hooks.md).
#
# Idempotencia / anti-retroativo:
#   - Na primeira execucao ($prevLedger == null), o watermark e definido como
#     "agora" e NADA e reivindicado nesta rodada (todo turno/marcador ja
#     existente tem completedAt <= agora, logo falha o filtro
#     "completedAt > watermark") — evita que o deploy desta correcao
#     atribua de uma vez todo o historico local a uma unica branch.
#   - Turno/marcador ja presente no ledger NUNCA e reatribuido (chave
#     unica: requestId para turnos, "<sessionId>#<ordinal>" para marcadores)
#     — garante isolamento entre branches e entre repositorios de um
#     workspace multi-root (quem commitar primeiro reivindica).
#   - watermark avanca para o maior completedAt efetivamente reivindicado
#     nesta rodada (nunca para o relogio de parede) — evita perder turnos
#     que completem "no passado" por atraso de extracao/flush do transcript.
#   - completedAt (turnos) e watermark sao normalizados para epoch
#     milliseconds antes de qualquer comparacao (toEpochMs). Nos transcripts
#     reais do VS Code, modelState.completedAt chega como NUMERO (epoch ms);
#     comparar um numero com o watermark em formato string ISO 8601 sempre
#     avalia para falso em jq (numeros ordenam antes de strings), travando o
#     ledger permanentemente em {} sem nenhum erro visivel. toEpochMs aceita
#     tanto epoch ms (numero) quanto ISO 8601 (string) e normaliza os dois
#     para o mesmo tipo. Conversao invalida vira null e o item e descartado
#     (nunca reivindicado por engano).
#
# Uso:
#   jq -n \
#     --slurpfile prevLedger "$PREV_LEDGER_FILE" \
#     --slurpfile turnsSessions "$CANDIDATE_TURNS_NDJSON" \
#     --slurpfile markerLines "$CANDIDATE_MARKERS_NDJSON_FILE" \
#     --arg repo "$REPO_NAME" \
#     --arg remoteHash "$REMOTE_HASH" \
#     --arg branch "$BRANCH" \
#     --arg branchSlug "$SLUG" \
#     --arg jiraKey "$JIRA_KEY" \
#     --arg now "$NOW_ISO" \
#     --argjson branchStartMs "$BRANCH_START_MS_OR_NULL" \
#     -f claims.jq
#
# $prevLedger chega via --slurpfile (nunca --argjson) para nao depender do
# limite de tamanho de linha de comando do SO (ARG_MAX no Linux/macOS, bem
# menor no Windows/CreateProcess) — o ledger cresce sem teto e eventualmente
# estouraria esse limite se fosse passado como argumento literal. slurpfile
# le o conteudo via arquivo, nao via argv, entao o tamanho do ledger deixa
# de ser um vetor de falha aqui (mesmo raciocinio de ADR-0012).
# $branchStartMs (ver ADR-0007, emenda a esta ADR-0002, por sua vez emendada
# pela ADR-0009): epoch ms do "nascimento" da branch atual nesta maquina —
# ver tel_branch_start_ms() em lib/common.sh para a cascata completa
# (reflog -> primeiro commit exclusivo -> merge-base -> teto de lookback).
# Turnos com completedAt anterior ao watermark MAS posterior ao nascimento da
# branch tambem passam a ser elegiveis — fecha o vetor de perda do bootstrap
# (abaixo) sem afrouxar o anti-retroativo: o ledger continua aditivo e nunca
# reatribui um requestId ja possuido por outra branch, entao a janela mais
# larga nunca "rouba" turno de quem ja tem dono. Ausente/null -> mantem
# apenas o predicado do watermark (fail-open, identico ao comportamento
# anterior a esta emenda).
#
# $branchSlug (ver ADR-0009): forma "sluggificada" da branch atual (mesma de
# tel_branch_slug(), sem barras) — usada para comparar com o campo opcional
# `branchSlug` auto-declarado pelo marcador semantico (ver
# ai-usage-telemetry.instructions.md). Regra de VETO (nunca de concessao):
# um marcador cujo `branchSlug`/`repoName` declarado DIVERGE do slug/repo
# atuais IMPEDE que o proprio turno correlacionado (por requestId) seja
# reivindicado por esta branch/repo nesta rodada — mas a AUSENCIA do campo,
# ou a coincidencia dele, nunca concede posse por si so (a unica fonte de
# concessao continua sendo a janela temporal + "ainda nao possuido por
# ninguem"). Esta e uma assimetria deliberada: um marcador alucinado ou
# desatualizado so consegue abrir mao de um turno, jamais capturar um turno
# de outra branch/repo.

# branchMatches($declared; $currentBranchSlug; $jiraKey): comparacao
# TOLERANTE entre o `branchSlug` auto-declarado por um marcador e o slug da
# branch atual — usada SOMENTE para decidir veto/cross-check, nunca para
# conceder posse (ver adr/0013-canonicalizacao-branch-marcador-e-estado-via-
# arquivo.md, que emenda a ADR-0009 acima). Motivo: agentes diferentes ja
# emitiram formatos distintos da MESMA branch (`feature/LBCO-9001`,
# `feature__LBCO-9001` — slug de nome de arquivo do fiserv-plan/fiserv-dod,
# `FEATURE-lbco-9001`), o que antes desta correcao vetava o turno por um
# falso positivo de divergencia. Considerado equivalente (case-insensitive):
#   (a) o declarado e o slug atual sao iguais apos tratar "__" como "-"; ou
#   (b) o declarado e exatamente a chave Jira da branch atual ($jiraKey).
# Branch REALMENTE diferente (inclusive a branch base, main/develop/master)
# continua divergindo e, portanto, vetando — esta funcao so amplia a
# igualdade para formas equivalentes da MESMA branch, nunca afrouxa o veto
# entre branches distintas. Copia identica (ver teste de paridade) em
# aggregate.jq e repair-claims.jq — nao unificado via `jq -L` por risco de
# resolucao de caminho de modulo no Git Bash/MSYS (Windows).
def branchMatches($declared; $currentBranchSlug; $jiraKey):
  ($declared // "" | ascii_downcase | gsub("__"; "-")) as $d
  | ($currentBranchSlug // "" | ascii_downcase | gsub("__"; "-")) as $b
  | ($jiraKey // "") as $jk
  | ($d == $b) or ($jk != "" and $d == ($jk | ascii_downcase));

# ownerMarker($group): entre os marcadores de UM MESMO requestId, o marcador
# que de fato representa o AGENTE PAI deste turno — usado para decidir o
# veto de branch/repo (secao 2b) sem deixar um subagente embutido (ex.:
# Explore, ou qualquer fiserv-* chamado via runSubagent) vetar o turno
# inteiro do pai so porque o proprio marcador do subagente nao segue o
# protocolo de branch=/repo= (ver adr/0014-atribuicao-por-origem-de-
# marcador-e-subagentes-embutidos.md, que generaliza a regra anterior
# "maior ordinal vence" — antes desta correcao, um marcador de subagente
# emitido POR ULTIMO no transcript podia vencer por ordinal mesmo sendo
# origin="subagent"). Preferencia: maior `ordinal` entre os marcadores com
# origin != "subagent"; se nenhum marcador do grupo tiver essa marcacao
# (ledger/transcript anterior a esta correcao, sem o campo `origin`), cai
# no comportamento anterior (maior ordinal do grupo inteiro) — compatibil-
# idade retroativa, nunca quebra ledgers existentes.
def ownerMarker($group):
  ( [ $group[] | select((.origin // null) != "subagent") ] ) as $nonSubagent
  | if ($nonSubagent | length) > 0 then ($nonSubagent | max_by(.ordinal))
    else ($group | max_by(.ordinal))
    end;

def conflictsWithScope:
  ((.repoName // null) != null and .repoName != $repo)
  or ((.branchSlug // null) != null and (branchMatches(.branchSlug; $branchSlug; $jiraKey) | not));

# Verdadeiro se a entrada do ledger (turno) pertence ao repo+branch atuais —
# mesma logica de claimedByUs em aggregate.jq, duplicada aqui pois claims.jq
# roda antes e independentemente daquele arquivo.
def claimedByUs($entry):
  ($entry != null)
  and ($entry.branch == $branch)
  and (
    (($entry.remoteHash // "") != "" and $entry.remoteHash == $remoteHash)
    or (($entry.remoteHash // "") == "" and ($entry.repo // "") == $repo)
  );

# Normaliza epoch ms (numero) ou ISO 8601 UTC (string) para epoch ms (numero).
# Qualquer formato nao reconhecido ou invalido vira null (nunca "menor que
# tudo" por acidente de tipo — quem chama trata null como "sem timestamp").
def toEpochMs:
  if . == null then null
  elif type == "number" then .
  elif type == "string" then (try (fromdateiso8601 * 1000) catch null)
  else null
  end;

(if ($prevLedger | length) != 1 then error("ledger vazio ou com vários documentos")
 elif ($prevLedger[0].turns | type) != "object" or ($prevLedger[0].markers | type) != "object"
 then error("ledger inválido")
 else $prevLedger[0] end) as $base
| $turnsSessions as $sessions
| ($markerLines // []) as $markers

# --- 1. Watermark efetivo desta rodada (bootstrap = agora, sem reivindicar) --
# Fallback para $nowMs se o watermark persistido nao puder ser normalizado —
# nunca tratamos ausencia/erro de conversao como "reivindicar tudo".
| ($now | toEpochMs) as $nowMs
| (if ($base.watermark // null) == null then $nowMs else (($base.watermark | toEpochMs) // $nowMs) end) as $watermarkMs

# --- 2. Turnos candidatos a reivindicacao ------------------------------------
# Elegivel se completedAt > watermark (regra original) OU se estiver dentro
# da janela de nascimento da branch (completedAt >= branchStartMs) — cobre o
# turno orfao do bootstrap sem reivindicar nada anterior ao merge-base.
| ($branchStartMs // null) as $branchStartMs
| ([ $sessions[] as $session | $session.turns[]? | select(.requestId != null and .completedAt != null)
     | . + {sessionId: $session.sessionId} ]
    | map(. + { completedAtMs: (.completedAt | toEpochMs) })
    | map(select(.completedAtMs != null))
  ) as $allTurns

# --- 2b. Veto por branch/repo auto-declarados no marcador (ADR-0009) e
#         desempate multi-root (Fase 1 do plano de fidelidade/rastreabilidade)
#         — generalizado para cobrir tanto `repo=` quanto `branch=`:
#
#         Quando o marcador correlacionado (por `requestId`) a um turno
#         declara um `repoName`/`branchSlug` que DIVERGE do repo/branch
#         atuais, este requestId especifico e VETADO nesta rodada — nunca
#         reivindicado por nos. Isto cobre dois cenarios distintos com a
#         MESMA regra:
#           (a) multi-root: o mesmo requestId aparece em workspaceStorage de
#               mais de um repositorio (sessao que atravessa dois repos de
#               um workspace multi-root) — o repo cujo nome NAO bate com o
#               declarado abre mao da reivindicacao deste turno especifico;
#           (b) branch superatribuida: um turno pertence de fato a outra
#               branch (trabalho anterior, ou outra branch aberta na mesma
#               sessao de chat) e o marcador o denuncia via `branch=`.
#
#         Escopo estritamente por requestId (nunca por sessao inteira), para
#         nao ampliar o raio de impacto de um unico marcador. So marcadores
#         com requestId resolvido E (repoName OU branchSlug) preenchidos
#         participam — fail-open (ausencia de ambos os campos opcionais nao
#         veta nada, mantendo o comportamento anterior de "quem commitar
#         primeiro reivindica" para o caso multi-root sem marcador).
#
#         Fase 2 (adr/0013): quando varios marcadores de UM MESMO requestId
#         chegam (agente pai + subagentes embutidos no mesmo turno), apenas
#         o de MAIOR `ordinal` (o ultimo emitido — por contrato, o do agente
#         pai, que emite o proprio marcador por ultimo) decide o veto. Um
#         subagente como o Explore, que nao segue o protocolo de branch=,
#         nao pode mais vetar o turno inteiro do agente pai. A comparacao de
#         branch usa branchMatches (tolerante a formato), a de repo
#         permanece exata.
| ( $markers
    | map(select((.requestId // null) != null))
    | group_by(.requestId)
    | map(ownerMarker(.))
    | map(select(conflictsWithScope))
    | map({ (.requestId): true })
    | add // {}
  ) as $vetoedRequestIds
| ($allTurns
    | map(select(
        (.completedAtMs > $watermarkMs or ($branchStartMs != null and .completedAtMs >= $branchStartMs))
        and ($base.turns[.requestId] // null) == null
      ))
  ) as $eligibleThisRound
| ( $eligibleThisRound
    | map(select(($vetoedRequestIds[.requestId] // null) == null))
  ) as $newTurnClaims
# Vetados apenas para fins de observabilidade (quality.vetoedTurns/
# vetoedMarkers) — nunca influenciam o que e reivindicado acima.
| ( $eligibleThisRound
    | map(select(($vetoedRequestIds[.requestId] // null) != null))
    | map(.requestId)
  ) as $vetoedTurnRequestIdsThisRound

# --- 3. Marcadores candidatos — POSSE POR REQUESTID (ADR-0009), nao mais
# por sessao inteira. A regra anterior ("elegivel se a sessao teve QUALQUER
# turno reivindicado por nos") arrastava marcadores de outros turnos da
# MESMA sessao mesmo quando aquele marcador especifico correlacionava um
# turno de outra branch/repo (ou nenhum turno nosso) — sintoma observado em
# producao: `sdlc.dodRuns` muito maior que `byAgent[].invocations` do agente
# correspondente, porque uma sessao com 1 turno nosso arrastava todos os N
# marcadores emitidos naquela sessao.
#
# Nova regra: um marcador com `requestId` resolvido e elegivel SE E SOMENTE
# SE aquele requestId especifico pertence a nos (nesta rodada ou em rodada
# anterior) — nunca mais "algum turno da sessao". Isso tambem fecha o veto
# da secao 2b por construcao: um turno vetado nunca aparece em
# $turnsAfterThisRound com nosso branch/repo, logo claimedByUs(...) e falso
# e o marcador correlacionado a ele nunca e reivindicado.
#
# Sem requestId, a posse por sessão só vale se o próprio marcador não
# declarar outra branch ou repositório. O veto não se estende à sessão.
| ( $base.turns
    + ( $newTurnClaims
        | map({ (.requestId): { repo: $repo, remoteHash: $remoteHash, branch: $branch, claimedAt: $now, sessionId: .sessionId } })
        | add // {}
      )
  ) as $turnsAfterThisRound
| ( $sessions
    | map({ (.sessionId): ([ .turns[]?.requestId ] | map(select(. != null)) | any(claimedByUs($turnsAfterThisRound[.]))) })
    | add // {}
  ) as $sessionOwnedByUs
| ($markers
    | map(select(
        (
          if (.requestId // null) != null
          then claimedByUs($turnsAfterThisRound[.requestId])
          else ($sessionOwnedByUs[.sessionId] // false) and (conflictsWithScope | not)
          end
        )
        and (($base.markers[(.sessionId + "#" + (.ordinal|tostring))] // null) == null)
      ))
  ) as $newMarkerClaims
# Inclui marcadores conflitantes sem requestId em sessões elegíveis.
| ( $markers
    | map(select(if .requestId == null then ($sessionOwnedByUs[.sessionId] // false) and conflictsWithScope
                 else ($vetoedRequestIds[.requestId] // null) != null end))
    | map((.sessionId) + "#" + ((.ordinal) | tostring))
  ) as $vetoedMarkerKeysThisRound

# --- 4. Atualiza mapas do ledger (aditivo — nunca remove entradas antigas) --
# $turnsAfterThisRound ja e o resultado final de turns (calculado na secao 3
# para decidir a posse de marcadores) — reaproveitado aqui como fonte unica,
# nunca recomputado em paralelo.
| $turnsAfterThisRound as $updatedTurns
| ( $base.markers
    + ( $newMarkerClaims
        | map({ ((.sessionId) + "#" + (.ordinal|tostring)): (. + { repo: $repo, remoteHash: $remoteHash, branch: $branch, claimedAt: $now }) })
        | add // {}
      )
  ) as $updatedMarkers

# --- 5. Avanca o watermark (epoch ms) apenas ate o mais recente EFETIVAMENTE
# reivindicado nesta rodada. Passa a persistir sempre como numero — mesmo um
# ledger legado com watermark em string ISO 8601 e migrado automaticamente na
# proxima rodada, pois toEpochMs no passo 1 ja normaliza a leitura.
| ( ([$watermarkMs] + ($newTurnClaims | map(.completedAtMs))) | max ) as $newWatermarkMs

| $base
| .watermark = $newWatermarkMs
| .turns = $updatedTurns
| .markers = $updatedMarkers
# --- 6. Meta de observabilidade DESTA RODADA (ADR-0009) — nunca acumulativa
# e nunca usada para decidir posse; serve apenas para aggregate.sh reportar
# quality.vetoedTurns/vetoedMarkers no artefato da branch que executou esta
# rodada. Como o ledger e global por maquina, este bloco reflete sempre a
# ULTIMA execucao (de qualquer repo/branch) — aggregate.sh le imediatamente
# apos esta mesma invocacao, entao o valor lido e sempre o desta rodada.
| ._meta = {
    vetoedTurnRequestIds: $vetoedTurnRequestIdsThisRound,
    vetoedMarkerKeys: $vetoedMarkerKeysThisRound
  }
