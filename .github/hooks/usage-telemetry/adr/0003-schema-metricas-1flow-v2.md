# ADR-0003: Schema de Métricas 1Flow v2 — Créditos por Agente e Limpeza de Campos Mortos

> ⚠️ **A seção "Correlação turno↔marcador por posição (heurística best-effort)" abaixo foi
> SUPERSEDED por [ADR-0006](0006-correlacao-marcador-turno-por-requestid.md)**: a correlação
> puramente posicional (contagem exata de turnos vs. marcadores) produzia falsos negativos
> sistemáticos em continuações de resposta (N turnos, 1 marcador) — o caso mais comum na
> prática, não o de subagentes. A ADR-0006 substitui essa heurística por um join exato via
> `requestId`, mantendo-a apenas como fallback quando o `requestId` não está disponível.

## Status
Aceita

## Contexto

O framework 1Flow materializa `.1flow/metrics/<branch-slug>.json` a cada commit (ver [ADR-0001](0001-1flow-ai-usage-telemetry.md), [ADR-0002](0002-telemetria-sem-agent-hooks.md)). Uma revisão solicitada pelo usuário — "adicionar quanto de AI Credits está sendo usado por tarefa" e "revisar o JSON e o template para validar que não há nenhum valor legado que não será utilizado" — levantou dois problemas distintos no schema `1.1`:

### 1. `byAgent[]` nunca somava `copilotCredits`

`totals.copilotCredits` e `byModel[].copilotCredits` já existiam e são confiáveis (o campo `copilotCredits` do transcript do VS Code é populado com valores reais, confirmado por inspeção direta de `chatSessions/*.jsonl`). Mas `byAgent[]` — a quebra por etapa do fluxo SDLC (`fiserv-plan`, `fiserv-dod`, etc.) — nunca agregava custo, apenas tokens/duração.

### 2. `agent.name` do transcript é sempre genérico — o nome real só existe no marcador

Ao tentar simplesmente somar `copilotCredits` no bloco de turnos (agrupado por `agentName`), uma inspeção mais profunda do transcript real revelou que **o campo bruto `.agent.name` de cada turno é sempre o literal `"agent"`** (o agente embutido genérico do Copilot Chat, `agent.id` sempre `"github.copilot.editsAgent"`) — nunca o nome do modo customizado (`fiserv-plan`, `fiserv-implementation`, ...). O campo que teoricamente identificaria o modo (`modeInfo.telemetryModeId`/`telemetryModeName`) é deliberadamente ofuscado pelo próprio VS Code para modos customizados (retorna `"custom"` + um hash numérico, não o nome legível).

O único lugar onde o nome real do agente 1Flow aparece é o **marcador semântico de texto** (`[1flow-usage] agent=... outcome=...`) emitido pelo próprio agente ao final da resposta — já extraído por `tel_extract_markers_all`, mas até então usado apenas para outcomes/skills/gate blocks, nunca correlacionado a tokens/créditos por turno.

Isso significava que, antes desta mudança, `byAgent[]` já continha uma divisão inútil: um item com `agentName: "agent"` carregando todos os tokens/duração reais, e itens separados por agente real (`fiserv-plan`, `fiserv-dod`, ...) vindos apenas dos marcadores, sempre com tokens/duração zerados. Simplesmente adicionar `copilotCredits` a essa estrutura teria produzido um novo campo tecnicamente presente, mas semanticamente inútil — todo o crédito cairia no bucket genérico `"agent"`.

### 3. Campos declarados no schema `1.1` nunca preenchidos pelo gerador

Levantamento adicional (parte da mesma revisão) encontrou:
- `byTool[]`, `sdlc.hookEvents.*`, `totals.toolCalls`/`compactions`/`subagentRuns`, `byAgent[].asSubagent`/`toolCalls` — sempre zerados/vazios, dependiam de agent hooks indisponíveis (ADR-0002); mantidos no schema apenas como "zerados documentados"
- Campos de turno declarados no schema mas nunca emitidos pelo gerador: `isSubagent`, `parentAgentId`, `toolCalls[]`, `compaction`, `outcome`, `userPromptChars`, `responseChars`
- `identity.clientVersions` — sempre `{}`, sem fonte de dado identificada
- `scope.taskContextPath`: nunca implementado; persistir um caminho de arquivo violaria a política declarada no próprio README ("nunca coleta caminhos de arquivo específicos", ver `../README.md`)
- `resolve-model-limits.sh`/`extract-usage.jq` coletavam `pricing`/`tokenizer`/`inputCost`/`outputCost`/`cacheCost`/`contextSize` de `models.json` — nenhum consumidor lia esses campos
- `scope.featureKey` era hardcoded `null`; `window.activeDays` nunca calculado; `sessions[].endedAt` sempre `null` apesar de `completedAt` existir por turno

## Decisão

### Correlação turno↔marcador por posição (heurística best-effort) — *superseded pela ADR-0006*

Para cada sessão, comparar o número de turnos com o número de marcadores (ambos ordenados cronologicamente — turnos por `startedAt`, marcadores por `ordinal`):
- Se as contagens forem **exatamente iguais** e `> 0`: o turno *i* é atribuído ao agente do marcador *i*.
- Caso contrário (contagens divergem — o caso mais comum é uma sessão com subagentes, onde 1 turno visível gera 2+ marcadores): **nenhum** turno da sessão é atribuído. Os créditos somam em um item `agentName: "unknown"`.

Esta é deliberadamente uma heurística conservadora: nunca adivinha uma atribuição parcial ou ambígua. `sessions[].turns[].agentName` no artefato final passa a carregar esse valor resolvido (nunca mais o campo bruto e constante do transcript). `totals.copilotCredits` permanece sempre correto e completo, independente do resultado da correlação — apenas a quebra *por agente* fica sujeita à heurística.

### Remoção dos campos estruturalmente impossíveis (schema 2.0)

Em vez de manter campos permanentemente zerados/vazios documentados como "limitação conhecida", o schema `2.0` **remove** `byTool[]`, `sdlc.hookEvents.*`, `totals.toolCalls`/`compactions`/`subagentRuns`, `byAgent[].asSubagent`/`toolCalls`, e os campos de turno nunca emitidos. Também removidos: `identity.clientVersions`, `scope.taskContextPath`, e a coleta de `pricing`/`tokenizer`/custo de modelo em `resolve-model-limits.sh`/`extract-usage.jq`.

Artefatos `1.1` já commitados migram automaticamente: como a montagem final de `aggregate.jq` reatribui cada campo de nível superior (`totals`, `byModel`, `byAgent`, `sdlc`, `sessions`, `quality`) como um **objeto literal completo** (nunca um merge parcial sobre o valor anterior), campos removidos do schema simplesmente deixam de existir na próxima execução — sem necessidade de um passo de migração explícito, exceto para `byTool` (que precisa de `del()` explícito, já que não há mais nenhuma linha que o reatribua) e para os campos de turno legados carregados de `$prev.sessions` (removidos defensivamente via `del()` no momento da resolução de agente, mesmo que o gerador atual nunca os tenha escrito).

### Campos viáveis implementados

- `scope.featureKey`: resolvido por um novo helper `tel_task_feature_key()` em `lib/common.sh`, que localiza `docs/contexts/task/<FEATURE-KEY>/<TASK-KEY>-task.context.md` cuja linha `- **Branch:**` corresponde à branch atual (mesmo algoritmo de `task-context.instructions.md`, simplificado — sem desempate por recência). Fail-open: `null` sem contexto de task. Retorna apenas a **chave**, nunca o caminho do arquivo.
- `window.activeDays`: dias UTC distintos entre os turnos já filtrados pelo ledger, recomputado do zero a cada execução (nunca incrementado — idempotente por natureza, já que os turnos são idempotentes por `requestId`).
- `sessions[].endedAt`: maior `completedAt` entre os turnos da sessão, normalizado para ISO 8601 (turnos reais trazem `completedAt` como epoch-ms numérico, não string — um `def turnTimeToIso` converte ambos os formatos).

## Alternativas consideradas

1. **Manter `byAgent[]` como estava, apenas somar créditos no bucket bruto `"agent"`** — Rejeitada: entregaria um campo novo tecnicamente presente mas sem valor prático (não seria possível responder "quanto custou o `fiserv-dod` nesta task").
2. **Inferir o agente customizado a partir de outro campo do transcript** (`modeInfo.telemetryModeId`, `modeConfiguration`, etc.) — Investigada e descartada: o VS Code ofusca deliberadamente o nome de modos customizados nesses campos por telemetria própria (`"custom"` + hash), não há como reverter para o nome legível.
3. **Correlação turno↔marcador com divisão proporcional quando as contagens não batem** (ex.: dividir créditos entre múltiplos marcadores de um mesmo turno) — Rejeitada: introduziria uma segunda camada de heurística especulativa sobre uma heurística já best-effort, sem forma de validar a correção. Preferível falhar de forma honesta (`unknown`) a estimar um número plausível mas potencialmente errado.
4. **Manter os campos estruturalmente impossíveis no schema, apenas documentados como zerados** (abordagem da v1.1) — Rejeitada nesta revisão: o próprio objetivo era eliminar "valor legado que não será utilizado"; manter chaves permanentemente zeradas por tempo indefinido não serve a nenhum consumidor e aumenta a superfície de manutenção do schema.

## Consequências

- (+) `byAgent[].copilotCredits` permite responder "quanto custou cada etapa do SDLC" para sessões onde a correlação é exata (o caso comum: um agente por turno, sem subagentes)
- (+) Schema mais enxuto e honesto — todo campo presente é preenchido com um valor real ou `null` explícito; nenhum campo permanentemente zerado por impossibilidade estrutural
- (+) `scope.featureKey`/`window.activeDays`/`sessions[].endedAt` agregam contexto útil sem novo risco de privacidade (nenhum caminho de arquivo, nenhum conteúdo)
- (-) Sessões com subagentes (padrão comum no 1Flow — `fiserv-plan` invocando `fiserv-architect` via subagente, por exemplo) caem em `agentName: "unknown"` para fins de custo por agente — a quebra por agente é *parcial* nesses casos, ainda que o total permaneça correto
- (-) Breaking change de schema (`1.1` → `2.0`) — mitigado por migração automática na próxima agregação (sem passo manual) e por testes de regressão dedicados (`test-aggregate.sh`, cenários 13–15)
- (-) `agentSource` (`byAgent[].agentSource`) permanece sempre `null` — dependia do mesmo campo `modeInfo.id` que nunca foi populado; não removido do schema nesta revisão (fica como trabalho futuro, já que é nullable e não induz a erro como o antigo bucket `"agent"` induzia)

## Escopo desta revisão

Aplicada apenas ao repositório `ai-sdlc-workflow-ui`. O repositório `ai-sdlc-workflow-backend` permanece no schema `1.1` — e, adicionalmente, sua telemetria está atualmente **inoperante** (`.github/hooks/usage-telemetry/` no backend contém apenas `tests/fixtures/`, os scripts reais estão em uma pasta `usage-telemetry copy/`). Espelhamento para o backend, incluindo a correção dessa pasta, fica para uma fase seguinte — decisão consciente do usuário, para permitir refinar a telemetria em um repositório antes de propagar.

## Conformidade

- **GR-SEC-01**: nenhum secret é lido, logado ou persistido pelos novos componentes
- **GR-SEC-03**: `scope.featureKey` carrega apenas a chave de feature (ex.: `LBCO-79060`), nunca um caminho de arquivo — `scope.taskContextPath` foi deliberadamente descartado por essa razão. A correlação turno↔marcador não introduz nenhuma nova leitura de conteúdo de prompt/resposta (usa apenas os mesmos campos `agent`/`outcome` já extraídos pela allowlist do marcador)
- **GR-OPS-07**: eventos internos do coletor continuam em `collector.log` no padrão `event.category`/`event.action`
