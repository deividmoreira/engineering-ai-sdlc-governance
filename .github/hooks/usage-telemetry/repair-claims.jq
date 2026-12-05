#
# 1Flow Usage Telemetry — repair-claims.jq
#
# Repara (via TOMBSTONE, nunca remoção) entradas do ledger de posse
# (~/.1flow/telemetry/claims.json) reivindicadas por um repo+branch ANTES da
# ADR-0009 (janela merge-base sem teto, sem veto por branch/repo do
# marcador). Nunca toca em entradas de OUTRO repo/branch. Uma entrada
# tombstoned vira `{tombstone:true, branch:null, repo:null, remoteHash:null,
# reason, tombstonedAt}` — o predicado de elegibilidade de claims.jq só
# reivindica um requestId/marker se a entrada correspondente for `null`; uma
# entrada tombstoned NUNCA é null, logo permanece rejeitada para sempre
# (nenhuma branch, nem a original nem outra, pode reivindicá-la de novo).
#
# Critérios de reparo (ver ADR-0009), aplicados apenas a entradas já
# possuídas por --repo/--branch:
#   1. Turno cujo completedAt (recuperado de turnsSessions, fonte:
#      ~/.1flow/telemetry/turns/*.json) é ANTERIOR ao $newBranchStartMs
#      recalculado pela cascata de tel_branch_start_ms.
#   2. Turno cujo marcador correlacionado (por requestId, entre os
#      re-extraídos AGORA dos transcripts locais ainda existentes) declara
#      branchSlug/repoName diferente do informado — mesmo critério de veto
#      de claims.jq, aplicado retroativamente.
#   3. Marcador cujo requestId corresponde a um turno tombstoned no mesmo
#      critério 1 ou 2 (nunca deixa um marcador "órfão" apontando para um
#      turno sem dono).
#
# Turnos cujo transcript/turns-file não existe mais nesta máquina não podem
# ser avaliados pelos critérios acima — permanecem intocados (fail-open,
# documentado no README/ADR-0009 como limitação conhecida do reparo).
#
# Uso:
#   jq -n \
#     --slurpfile prevLedger "$LEDGER_FILE" \
#     --slurpfile turnsSessions "$ALL_TURNS_SESSIONS_FILE" \
#     --slurpfile markerLines "$NEW_MARKERS_NDJSON" \
#     --arg repo "$REPO_NAME" \
#     --arg remoteHash "$REMOTE_HASH" \
#     --arg branch "$BRANCH" \
#     --arg branchSlug "$BRANCH_SLUG" \
#     --arg jiraKey "$JIRA_KEY" \
#     --arg now "$NOW_ISO" \
#     --argjson newBranchStartMs "$NEW_BRANCH_START_MS_OR_NULL" \
#     -f repair-claims.jq
#
# $prevLedger chega via --slurpfile (nunca --argjson) pelo mesmo motivo de
# claims.jq: nao depender do limite de tamanho de linha de comando do SO,
# que e sensivelmente menor no Windows (CreateProcess) do que em
# Linux/macOS — ver claims.jq e ADR-0012.

def toEpochMs:
  if . == null then null
  elif type == "number" then .
  elif type == "string" then (try (fromdateiso8601 * 1000) catch null)
  else null
  end;

def claimedByUs($entry):
  ($entry != null)
  and ($entry.tombstone // false | not)
  and ($entry.branch == $branch)
  and (
    (($entry.remoteHash // "") != "" and $entry.remoteHash == $remoteHash)
    or (($entry.remoteHash // "") == "" and ($entry.repo // "") == $repo)
  );

# branchMatches($declared; $currentBranchSlug; $jiraKey): copia IDENTICA da
# definicao em claims.jq/aggregate.jq (ver claims.jq para a motivacao e o
# teste de paridade) — comparacao TOLERANTE usada no reparo retroativo.
def branchMatches($declared; $currentBranchSlug; $jiraKey):
  ($declared // "" | ascii_downcase | gsub("__"; "-")) as $d
  | ($currentBranchSlug // "" | ascii_downcase | gsub("__"; "-")) as $b
  | ($jiraKey // "") as $jk
  | ($d == $b) or ($jk != "" and $d == ($jk | ascii_downcase));

($prevLedger[0] // { watermark: null, turns: {}, markers: {} }) as $base
| ($turnsSessions[0] // []) as $sessions
| ($markerLines // []) as $freshMarkers
| ($newBranchStartMs // null) as $newBranchStartMs

# completedAt (ms) de cada requestId conhecido localmente.
| ( [ $sessions[].turns[]? | select(.requestId != null) | { key: .requestId, value: (.completedAt | toEpochMs) } ]
    | from_entries
  ) as $completedAtByRequestId

# branchSlug/repoName declarados por marcador re-extraído AGORA, indexado
# por requestId resolvido (mesma forma de $vetoedRequestIds em claims.jq).
# Fase 2 (adr/0013): quando varios marcadores do MESMO requestId existem
# (agente pai + subagentes embutidos), so o de MAIOR `ordinal` participa
# — mesma regra de claims.jq/aggregate.jq.
| ( $freshMarkers
    | map(select((.requestId // null) != null))
    | group_by(.requestId)
    | map(max_by(.ordinal))
    | map({ key: .requestId, value: { branchSlug: (.branchSlug // null), repoName: (.repoName // null) } })
    | from_entries
  ) as $markerDeclByRequestId

# --- Turnos possuídos por repo+branch, elegíveis a reparo ------------------
| ( $base.turns
    | to_entries
    | map(select(claimedByUs(.value)))
    | map(.key)
  ) as $ownedRequestIds

| ( $ownedRequestIds
    | map(
        . as $rid
        | ($completedAtByRequestId[$rid] // null) as $completedAtMs
        | ($markerDeclByRequestId[$rid] // null) as $decl
        | {
            requestId: $rid,
            reasonTime: (
              if ($newBranchStartMs != null) and ($completedAtMs != null) and ($completedAtMs < $newBranchStartMs)
              then "completedAt anterior ao nascimento recalculado da branch (ADR-0009)"
              else null
              end
            ),
            reasonMarker: (
              if ($decl != null) and (
                (($decl.branchSlug // null) != null and (branchMatches($decl.branchSlug; $branchSlug; $jiraKey) | not))
                or (($decl.repoName // null) != null and $decl.repoName != $repo)
              )
              then "marcador correlacionado declara branch/repo diferente (veto retroativo, ADR-0009)"
              else null
              end
            )
          }
      )
    | map(select(.reasonTime != null or .reasonMarker != null))
  ) as $turnsToTombstone

| ( $turnsToTombstone | map({ (.requestId): true }) | add // {} ) as $tombstonedRequestIdSet

# --- Marcadores possuídos por repo+branch cujo requestId foi tombstoned ---
| ( $base.markers
    | to_entries
    | map(select(claimedByUs(.value)))
    | map(select(($tombstonedRequestIdSet[(.value.requestId // "")] // false)))
    | map(.key)
  ) as $markersToTombstoneByTurn

# Marcadores possuídos por repo+branch cujo PRÓPRIO branch/repo declarado
# (via re-extração agora) diverge, mesmo que seu requestId não tenha sido
# tombstoned por outro motivo (cobre o residual descrito no ADR-0009 para
# marcadores cujo turno não pôde ser reavaliado, mas cuja própria linha de
# marcador ainda é legível).
| ( $freshMarkers
    | map(select(
        ((.branchSlug // null) != null and (branchMatches(.branchSlug; $branchSlug; $jiraKey) | not))
        or ((.repoName // null) != null and .repoName != $repo)
      ))
    | map((.sessionId // "") + "#" + ((.ordinal // 0) | tostring))
  ) as $markersToTombstoneByOwnDeclaration

| ( ($markersToTombstoneByTurn + $markersToTombstoneByOwnDeclaration) | unique ) as $allMarkerKeysToTombstone
| ( $base.markers
    | to_entries
    | map(select(claimedByUs(.value)))
    | map(.key)
    | map(select(. as $k | $allMarkerKeysToTombstone | index($k) != null))
  ) as $markersToTombstone

# --- Aplica os tombstones (aditivo — nunca remove chave, apenas substitui
# o VALOR de entradas ja possuidas por repo+branch) -----------------------
| ( $base.turns
    + ( $turnsToTombstone
        | map({
            (.requestId): {
              tombstone: true, branch: null, repo: null, remoteHash: null,
              reason: ([.reasonTime, .reasonMarker] | map(select(. != null)) | join(" ; ")),
              tombstonedAt: $now
            }
          })
        | add // {}
      )
  ) as $updatedTurns
| ( $base.markers
    + ( $markersToTombstone
        | map({
            (.): {
              tombstone: true, branch: null, repo: null, remoteHash: null,
              reason: "turno correlacionado tombstoned ou branch/repo proprio divergente (ADR-0009)",
              tombstonedAt: $now
            }
          })
        | add // {}
      )
  ) as $updatedMarkers

| $base
| .turns = $updatedTurns
| .markers = $updatedMarkers
| ._repairMeta = {
    tombstonedTurnCount: ($turnsToTombstone | length),
    tombstonedMarkerCount: ($markersToTombstone | length),
    tombstonedTurnRequestIds: ($turnsToTombstone | map(.requestId)),
    tombstonedMarkerKeys: $markersToTombstone
  }
