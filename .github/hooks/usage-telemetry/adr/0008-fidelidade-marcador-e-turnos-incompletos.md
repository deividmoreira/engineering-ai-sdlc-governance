# ADR-0008: Fidelidade do Marcador Semântico e Captura de Turnos Incompletos

## Status
Aceita — estende [ADR-0002](0002-telemetria-sem-agent-hooks.md) (arquitetura pull), [ADR-0003](0003-schema-metricas-1flow-v2.md)/[ADR-0007](0007-metricas-granulares-por-commit.md) (schema, agora 3.1) e o protocolo do marcador em `.github/instructions/ai-usage-telemetry.instructions.md`.

## Contexto

Um levantamento do usuário identificou quatro lacunas de fidelidade na telemetria:

1. **Sessões de chat não eram rastreáveis por branch**: o marcador semântico (`[1flow-usage] agent=... outcome=...`) não carregava nenhuma referência à branch/repositório vigentes — toda a atribuição dependia exclusivamente do ledger de posse (`claims.jq`), sem nenhum sinal cruzado para auditar ou desempatar casos ambíguos.
2. **Turnos cancelados/interrompidos eram descartados silenciosamente**: `extract-usage.sh` filtrava por `modelStateValue == 1` — qualquer outro estado (cancelamento, erro) nunca chegava a `turns/<sessionId>.json`, e portanto nunca era reivindicado pelo ledger nem contabilizado em `totals`.
3. **Nenhuma visibilidade de uso não-`fiserv-*`**: sessões usando os modos nativos do VS Code (Agent/Ask/Plan built-in) ou "modo Auto" (seleção automática de modelo) não emitem o marcador semântico (que é uma convenção exclusiva dos agentes 1Flow) — essas sessões caíam inteiramente em `agentName: "unknown"`.
4. **`scope.featureKey` chegava `null` sem explicação**: o fail-open de `tel_task_feature_key()` está correto, mas o motivo da ausência (branch sem chave Jira, repositório sem `docs/contexts/task/`, ou task renomeada) não era exposto em lugar nenhum do artefato.

### Spike de evidência (pré-requisito, ver `/memories/session/telemetry-spike.md`)

Antes de desenhar qualquer mudança de código, foram inspecionados transcritos reais (`chatSessions/*.jsonl`) deste workspace, lendo **apenas campos estruturais** (nunca `message`/`response`), para confirmar hipóteses:

- **`modelState.value`**: `0`=pending, `1`=completed (já tratado), `2`=cancelled (tipicamente sem tokens/créditos — cancelado antes do streaming), `3`=error (**com** `result.errorDetails` e tokens/créditos **reais e não-triviais** — um caso real observado acumulou 33.953 completion tokens e 225,68 créditos Copilot antes de falhar, hoje 100% descartado), `4`=streaming em andamento (transitório, nunca deve virar estado persistido).
- **Identidade de modo/agente**: `modeInfo.telemetryModeName` é **HASHEADO/anonimizado** pelo VS Code para modos custom "não reconhecidos" (ex.: `"-1786908370"` em vez de `"fiserv-plan"`) — não pode ser usado para identificar agentes custom. Em vez disso, `modeInfo.modeInstructions.uri.{path,scheme}` (por request, nunca o `.content`) é 100% determinístico: agentes `fiserv-*` aparecem como `file:///.../.github/agents/<slug>.agent.md` (basename = slug idêntico ao `agent=` do marcador); modos nativos shipped pela própria extensão (Ask/Plan) aparecem como `vscode-userdata:.../globalStorage/github.copilot-chat/<x>-agent/<Nome>.agent.md`; o modo "Agent" builtin puro não tem `modeInstructions` (apenas `isBuiltin=true` + `telemetryModeId="agent"`, este não-hasheado).
- **"Modo Auto"**: não corresponde a um `modeInfo`/`inputState.mode.id` distinto nos transcritos locais — é a seleção automática de **modelo** (já capturada por `byModel[]`/`selectedModel`), não um modo de chat separado. Nenhuma ação adicional necessária.

## Decisão

### 1. Marcador semântico ganha `branch`/`repo` (auto-declarados, nunca fonte de posse)

Dois novos rótulos opcionais na allowlist (`lib/common.sh`): `branch` → `branchSlug` e `repo` → `repoName`, validados por um regex "loose" (`^[A-Za-z0-9][A-Za-z0-9._-]{0,79}$`, mesma forma de `tel_branch_slug()`/`tel_repo_name()` — mais permissivo que o `SLUG_RE` usado por `agent`/`skills`/`handoff`, que exige minúscula inicial). `agent`/`outcome` continuam os únicos campos obrigatórios.

Esses campos são **auto-declarados pelo próprio agente** a partir do contexto que ele já enxerga — e por isso **nunca** substituem o ledger de posse (`claims.jq`) como fonte de atribuição: um marcador é texto emitido pelo modelo e pode, no limite, estar desatualizado ou incorreto. Servem apenas para:

- **Cross-check de qualidade**: `quality.branchMarkerMismatches` conta quantos marcadores reivindicados declaram uma branch/repo diferente da agregação atual — nunca corrige o dado, apenas o expõe.
- **Desempate multi-root por turno**: em `claims.jq`, quando o **mesmo `requestId`** aparece em workspaceStorage de mais de um repositório (sessão que atravessa dois repos de um workspace multi-root), o `repo=` declarado no marcador — se resolvido para aquele `requestId` específico — impede que o repositório cujo nome **não bate** com o declarado reivindique aquele turno nesta rodada. Escopo estritamente por `requestId` (nunca por sessão inteira), para não ampliar o raio de impacto de um único marcador; ausência de `repo=` no marcador mantém o comportamento anterior ("quem commitar primeiro reivindica").

### 2. Turnos cancelados/com erro passam a compor `totals` (com discriminador)

`extract-usage.sh` troca o filtro de `modelStateValue == 1` para aceitar também `2` (cancelled) e `3` (error) — mapeados para o novo campo `turnState`. Estados não-terminais (`0`/`4`) **nunca** são persistidos (evita congelar um turno em andamento com tokens parciais dentro de `commits[]`, que é *frozen* por design). O timestamp de reivindicação (`completedAt`) ganha um fallback defensivo (`modelStateCompletedAt // responseTimestamp // timestamp`) para o caso — não observado nos dados reais, mas não descartável — de um turno terminal chegar sem `completedAt` preenchido.

`totals.*` no topo do arquivo passa a refletir o **custo real** da branch, incluindo turnos que falharam após consumir tokens — decisão explícita do usuário, mesmo sabendo que isso quebra a comparabilidade numérica com artefatos já commitados antes desta versão. `totals.byTurnState[]` discrimina turnos/tokens/créditos por estado (`completed`/`cancelled`/`error`/`unknown` — este último cobre turnos persistidos por coletores anteriores a esta versão, que não gravavam `turnState`).

A proteção anti-retroativo do ledger (janela merge-base, ADR-0007) cobre automaticamente estes turnos "recém-visíveis": como a elegibilidade em `claims.jq` depende apenas de `completedAt`/`branchStartMs` (nunca de `modelStateValue`), um turno cancelado/com erro anterior ao nascimento da branch atual permanece órfão exatamente como um turno completo já se comportava — validado em cenário de regressão dedicado.

### 3. Resolução de agente/modo por `modeInfo` quando não há marcador (fallback, nunca sobreposição)

`resolveNativeMode()` (novo, em `aggregate.jq`) é consultado **somente** quando a resolução por marcador (span por `requestId`, ADR-0006/0007) resultou em `null` para aquele turno:

- Sem `modeInstructions.uri` e `isBuiltin=true` → `vscode:<telemetryModeId>` (ex.: `vscode:agent`), `agentKind: "vscode-native"`.
- `uri` em `vscode-userdata:.../globalStorage/github.copilot-chat/...` → `vscode:<nome em minúsculas>` (ex.: `vscode:ask`, `vscode:plan`), `agentKind: "vscode-native"`.
- `uri` em `file://.../<slug>.agent.md` (fora de `globalStorage`) → `<slug>` (idêntico ao que o próprio agente emitiria em `agent=`), `agentKind: "fiserv"`.
- Nenhum dos casos → `null` (nunca adivinha).

`byAgent[].agentKind` (`fiserv`/`vscode-native`/`unknown`) e `attributionSource` ganham o valor `"mode"` (turnos reais, porém **nenhum** correlacionado por marcador — distinto de `"turns"`, que exige pelo menos uma correlação exata por `requestId`). `byAgent[].agentSource`, que antes ficava sempre `null` (lia um campo que nunca era propagado), passa a carregar o caminho/identificador do modo quando resolvido por este fallback.

### 4. `scope.featureKeySource` torna o `null` auditável

Nova função `tel_task_feature_key_reason()` (mesmo algoritmo de busca de `tel_task_feature_key()`, sem alterar o contrato de retorno daquela) classifica a ausência: `resolved`, `no-branch`, `no-jira-key`, `no-repo-root`, `no-contexts-dir`, `no-candidate-matched`. Quando `featureKey` é `null`, o motivo também aparece em `quality.degradedReasons`. **Nunca deriva ou inventa** o valor a partir de outra fonte — decisão explícita do usuário.

### 5. Schema 3.1 (aditivo, não-breaking)

Todos os campos acima são aditivos — nenhum campo existente muda de significado ou é removido. `schemaVersion` avança de `"3.0"` para `"3.1"`; `collectorVersion` de `usage-telemetry@v4` para `usage-telemetry@v5`. Consumidores (`GitLabController` no backend, tipos TypeScript e `CodingTelemetryPanel` no frontend) continuam funcionando sem alteração obrigatória — o schema mantém `additionalProperties: true`.

Correção colateral: `window.firstEventAt` passa a ser normalizado via `turnTimeToIso` também no caminho de herança de `$base` (artefatos antigos que carregavam epoch ms cru nesse campo se autocorrigem na próxima execução).

## Alternativas consideradas

1. **Usar `modeInfo.telemetryModeName` para identificar agentes custom** — Rejeitada: o spike confirmou que este campo vem hasheado/anonimizado pelo VS Code para modos não reconhecidos, tornando-o inutilizável para correlação determinística.
2. **Tratar todo turno cancelado/com erro como custo zero** — Rejeitada: dados reais mostraram que turnos com erro frequentemente carregam custo real e não-trivial; zerar esconderia exatamente o problema que o usuário queria resolver.
3. **Usar `branch`/`repo` do marcador como fonte de posse (substituindo o ledger)** — Rejeitada: um marcador é texto emitido pelo modelo, sujeito a alucinação; o ledger, ancorado no momento do `git commit`, é a única fonte com garantia estrutural de correção.
4. **Derivar `featureKey` a partir de outra heurística quando o contexto de task não existe** — Rejeitada por decisão explícita do usuário: preferível expor a ausência de forma auditável a inventar um valor.

## Consequências

### Positive
- Custo real de turnos cancelados/com erro deixa de ser invisível — a motivação original do usuário ("não perder as métricas se eu cancelar antes de concluir").
- Visibilidade de uso de modos nativos do VS Code (Agent/Ask/Plan) sem exigir que o usuário esteja rodando um agente `fiserv-*`.
- Cross-check/desempate de branch/repo no marcador reduz a superfície de atribuição incorreta em cenários multi-root, sem enfraquecer a garantia estrutural do ledger.
- `scope.featureKeySource` elimina uma classe inteira de "por que este campo está vazio?" nas análises de uso.

### Negative
- `totals.*` deixa de ser diretamente comparável, numericamente, com artefatos commitados antes desta versão (agora inclui custo de turnos cancelados/com erro) — mitigado por `totals.byTurnState` e por nota em `quality.knownLimitations`.
- Turnos persistidos por coletores anteriores a esta versão não têm `turnState`/`modeInfo` gravados e caem em `"unknown"` — não há correção retroativa possível (o dado de origem já não existe no transcript local rotacionado, ou nunca foi capturado).
- O desempate multi-root depende do agente emitir `repo=` corretamente no marcador; sem esse campo, o comportamento anterior ("quem commitar primeiro reivindica") permanece.

## Conformidade

- **GR-SEC-03**: `tel_extract_markers_all` continua sendo a única rotina que lê texto de resposta; os dois novos rótulos (`branch`/`repo`) passam pela mesma allowlist rígida e regex fixo — nunca texto livre, nunca caminho de arquivo de negócio. `resolveNativeMode()` lê apenas `modeInfo.modeInstructions.uri.{path,scheme}`/`isBuiltin`/`telemetryModeId` (metadados estruturais), nunca `.content`/`.name` (conteúdo de instrução do agente).
- **GR-SEC-01**: nenhum secret é lido, logado ou persistido pelos novos componentes.
- **GR-OPS-07**: eventos internos do coletor continuam em `collector.log` no padrão `event.category`/`event.action`.
- Fail-open preservado em toda a cadeia: ausência de `modeInfo`, de contexto de task, ou de `branch=`/`repo=` no marcador nunca bloqueia a agregação nem inventa dado.

## Referências

- `/memories/session/telemetry-spike.md` — evidência bruta do spike (Fase 0)
- [ADR-0002](0002-telemetria-sem-agent-hooks.md) — arquitetura pull sem agent hooks
- [ADR-0006](0006-correlacao-marcador-turno-por-requestid.md) / [ADR-0007](0007-metricas-granulares-por-commit.md) — join exato marcador↔turno por `requestId`, schema 3.0
- `.github/instructions/ai-usage-telemetry.instructions.md` — contrato atualizado do marcador (rótulos `branch`/`repo`)
- `.github/hooks/usage-telemetry/test-aggregate.sh` — cenários 31–38 (turnState, resolução por `modeInfo`, cross-check/desempate de branch/repo, `featureKeySource`)
