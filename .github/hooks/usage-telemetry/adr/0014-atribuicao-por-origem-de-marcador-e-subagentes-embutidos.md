# ADR-0014: Atribuição por Origem de Marcador e Reconciliação de Subagentes Embutidos

## Status
Aceita — emenda [ADR-0006](0006-correlacao-marcador-turno-por-requestid.md) (correlação
marcador↔turno por `requestId`), [ADR-0007](0007-metricas-granulares-por-commit.md) (varredura
request a request e atribuição por span) e [ADR-0013](0013-canonicalizacao-branch-marcador-e-estado-via-arquivo.md)
(estado do extrator via arquivo). Não altera `schemaVersion` (permanece `"1.0"`,
[ADR-0011](0011-consolidacao-schema-1-0.md)).

## Contexto

Um usuário reportou que, ao rodar `fiserv-plan` → `fiserv-implementation` → `fiserv-dod` (que por
sua vez invoca `fiserv-tester`, `fiserv-security`, `fiserv-reviewer` e `fiserv-techdocs` como
subagentes), o relatório `.1flow/metrics/<branch>.json` não mostrava as skills nem a identidade
desses subagentes em `executions[]`/`executionSummary` do bloco correspondente — apenas os 3
agentes invocados diretamente pelo usuário apareciam.

Investigação em um transcript real (`chatSessions/<sessionId>.jsonl`) do VS Code revelou seis
causas-raiz independentes, todas no coletor (`extract-usage.jq`, `lib/common.sh`, `claims.jq`,
`aggregate.jq`), nunca no formato do artefato final:

### RC1 — `modelName` de exibição rejeitado por regex de slug

`extractSubagentCalls` (`extract-usage.jq`) validava `toolSpecificData.modelName` com o mesmo
regex de slug usado para `toolCallId`/`agentName` (`^[A-Za-z0-9][A-Za-z0-9._:-]{0,127}$`). O VS
Code grava ali o nome de **exibição** do modelo (ex.: `"Claude Sonnet 5"`, com espaço) — nunca um
slug — e qualquer espaço reprovava o `select`, descartando a entrada **inteira** (não só o campo
`modelName`). Resultado: `turn.subagentCalls` ficava `[]` em 100% dos casos reais, e todo
subagente só aparecia via o caminho estrutural separado (`extract-subagents.jq`), sem nenhum
`skills`/`instructions` (hardcoded `[]` nesse caminho, por desenho — nunca há marcador
correlacionado a um evento puramente estrutural).

### RC2 — `kind:2` (append) de `response` não reconhecido pelo extrator de marcadores

`tel_extract_markers_all` (`lib/common.sh`) tratava `kind:1` (SET) em `k=["requests", idx,
"response"]` genericamente, mas **não** tinha nenhum ramo para `kind:2` (APPEND) no mesmo path —
o streaming incremental normal do VS Code. Marcadores de subagente emitidos durante esse streaming
caíam no fallback de "formato não reconhecido" (linha inteira, sem `requestId` resolvido),
produzindo atribuição `partial` e aumentando `quality.branchMarkerMismatches` por não poderem ser
checados por turno.

### RC3 — "maior `ordinal` vence" escolhia um subagente, não o agente pai

A regra de atribuição por span (ADR-0007) resolve, para cada turno, o marcador de **maior
`ordinal`** dentre os correlacionados ao mesmo `requestId` — presumindo que o agente pai sempre
emite o próprio marcador **por último** ("ao final da resposta"). Na reconstrução final de um
turno (`metadata.result`), porém, `metadata.toolCallRounds[].response` (que inclui o marcador do
pai) é serializado **antes** de `metadata.toolCallResults.<toolCallId>__*` (os marcadores dos
subagentes) — ordem de serialização, não ordem cronológica de emissão. Resultado observado: o
turno do `fiserv-dod` foi atribuído a `fiserv-techdocs` (o último subagente nessa lista), e o
`fiserv-dod` sumiu de `executions[]`.

### RC4 — `metadata.renderedUserMessage` (conteúdo do PROMPT) varrido em busca de marcador

A varredura de fallback ("cobertura total") incluía qualquer conteúdo do request, inclusive
`renderedUserMessage` — a reconstrução do **prompt do usuário**, que pode citar/colar um exemplo
de marcador (inclusive com `branch=` divergente, como o próprio texto desta instrução faz). Um
marcador ali nunca foi emitido por um agente; tratá-lo como real arrisca um veto de branch/repo
por engano (ADR-0009) e, em princípio, uma forma leve de injeção de marcador via prompt.

### RC5 — deduplicação só de duplicatas **consecutivas**

O mesmo marcador de subagente é gravado em pontos **não consecutivos** do transcript (no append de
streaming — RC2 — e de novo na reconstrução final via `toolCallRounds`/`toolCallResults`). A
deduplicação existente só colapsava repetições **consecutivas** idênticas, então `byAgent[].
outcomes` ficava inflado (ex.: `fiserv-tester` com `outcomes.approved: 4` para uma única
invocação real).

### RC6 — nó estrutural duplicando o filho reconciliado

Com RC1 corrigido, o mesmo subagente passa a ser reconciliado via `turn.subagentCalls` (nó filho
"rico", com skills) **e** continua aparecendo no transcript estrutural separado
(`extract-subagents.jq`) com o mesmo `toolCallId` — sem filtro, o mesmo subagente seria contado
duas vezes em `executionSummary.subagentCount`.

## Decisão

Introduzir um campo **interno** `origin` (`"parent" | "subagent" | "unknown"`) em cada marcador
extraído por `tel_extract_markers_all`, preenchido pela própria estrutura de onde o marcador foi
lido (nunca por heurística de conteúdo):

- `"parent"`: marcador encontrado em qualquer parte de resposta que **não** seja uma chamada de
  subagente (`toolSpecificData.kind != "subagent"`), ou em `metadata.toolCallRounds[].response`
  nessa mesma condição.
- `"subagent"`: marcador encontrado dentro de `toolSpecificData.result` de uma parte
  `toolInvocationSerialized` com `toolSpecificData.kind == "subagent"`, ou dentro de
  `metadata.toolCallResults.<toolCallId>__*`. Em ambos os casos, o próprio `toolCallId` de origem
  acompanha o marcador.
- `"unknown"`: formato não reconhecido (fallback de cobertura total) — comportamento idêntico ao
  anterior a esta correção.

`metadata.renderedUserMessage` nunca é varrido (RC4) — é removido da varredura, não apenas
reclassificado.

A regra de atribuição por span (`resolveAgentsForSession` em `aggregate.jq`, e o veto de
branch/repo equivalente em `claims.jq`) passa a **excluir marcadores `origin="subagent"`** da
disputa por "maior `ordinal`" sempre que houver pelo menos um marcador não-subagente disponível
naquele turno — função `ownerMarker(group)`, duplicada em `claims.jq` e `aggregate.jq` (mesmo
padrão já usado para `branchMatches`, por não haver resolução de módulo `jq -L` confiável no Git
Bash/Windows). Um subagente nunca mais decide, sozinho, a identidade do turno do pai.

O nó filho de cada subagente (`buildExecutionsForSession` em `aggregate.jq`) passa a casar com o
próprio marcador pelo `toolCallId` (`markerForChild`), não mais só pelo nome do agente
(`markerForNode`) — resolve corretamente o caso de dois subagentes do mesmo agente no mesmo turno.
O nó raiz usa `markerForRoot`, que prefere marcadores não-subagente pelo mesmo motivo de RC3.

A deduplicação de marcadores (RC5) passa a comparar o payload **completo** (incluindo `origin`/
`toolCallId`) contra o conjunto de tudo já visto nesta varredura, não apenas contra o item
imediatamente anterior.

Nós estruturais (`extract-subagents.jq`) cujo `toolCallId` já foi reconciliado via
`turn.subagentCalls` são excluídos de `$structuralExecutions` (RC6) — nunca duplicados.

`origin`/`toolCallId` do marcador são campos **internos**, usados apenas pelo pipeline
`claims.jq`/`aggregate.jq` — nunca projetados para `.1flow/metrics/*.json` (verificado por teste
de contrato: o conjunto de *paths* de chave do artefato não ganha nenhuma chave nova).

## Compatibilidade e migração

- Marcadores já persistidos no ledger local (`~/.1flow/telemetry/claims.json`) antes desta versão
  não têm `origin` — `ownerMarker`/`markerForRoot`/`markerForChild` tratam a ausência do campo
  como "não é subagent" (fail-open), reproduzindo exatamente o comportamento anterior sem
  nenhuma migração de dado.
- Blocos já commitados (`blocks[]` do artefato) são **imutáveis** (ADR-0010) — esta correção não
  reprocessa retroativamente nenhum bloco já gravado; apenas o topo cumulativo do arquivo e os
  próximos blocos novos refletem a atribuição correta.
- `copilotCredits` do nó filho permanece `null` (decisão deliberada, risco de dupla contagem no
  consumidor somar créditos do pai + do filho) — esta correção não altera essa semântica.
- `VERSION` → `usage-telemetry@v14` (invalida o cache de varredura por sessão, forçando
  reprocessamento com a nova lógica na primeira execução após o upgrade).

## Consequências

- `fiserv-dod` (e qualquer agente que invoque subagentes) passa a aparecer corretamente como raiz
  de `executions[]`, com os subagentes como filhos (`role: "subagent"`, `skills`/`instructions`
  do próprio marcador do subagente, `copilotCredits: null`).
- `executionSummary.skills`/`.instructions` por bloco passam a refletir as skills de **todos** os
  agentes envolvidos naquele turno, não só do agente invocado diretamente pelo usuário.
- Nenhuma mudança de formato no artefato versionado — apenas os valores (atribuição correta).
- Superfície de leitura de conteúdo **diminui** (deixa de varrer `renderedUserMessage`).

## Referências
- `.github/hooks/usage-telemetry/lib/common.sh` (`tel_extract_markers_all`)
- `.github/hooks/usage-telemetry/extract-usage.jq` (`extractSubagentCalls`,
  `normalizeModelDisplayName`)
- `.github/hooks/usage-telemetry/claims.jq`/`aggregate.jq` (`ownerMarker`, `markerForRoot`,
  `markerForChild`, `resolveAgentsForSession`)
- `.github/hooks/usage-telemetry/test-aggregate.sh` (Cenários 11c, 11d)
- `docs/plans/feature__LBCO-1452_correcao-coleta-subagentes-skills-telemetria-plan_v1.md`
