# ADR-0002: Telemetria de Uso de IA sem Agent Hooks (arquitetura pull)

## Status
Aceita

## Contexto

A [ADR-0001](0001-1flow-ai-usage-telemetry.md) desenhou a telemetria de uso de IA do 1Flow Framework em torno de **agent hooks** do VS Code (`SessionStart`, `UserPromptSubmit`, `PreToolUse`, `PostToolUse`, `PreCompact`, `SubagentStart`, `SubagentStop`, `Stop`), registrados via `.github/hooks/usage-telemetry/*.json` e implementados em `.github/hooks/usage-telemetry/*.sh`.

Uma investigação de campo (branch `feature/LBCO-984-test`, 2026-08-20/21) identificou que, em ambientes corporativos Fiserv, **nenhum desses hooks dispara**:

- Instrumentação direta (trace incondicional na primeira linha executável de cada script) nunca gravou uma única linha, mesmo com dezenas de invocações de ferramenta na sessão.
- Os logs de debug da extensão (`GitHub Copilot Chat.log`) não mostram nenhuma entrada `Load Hooks` nem o canal de saída "GitHub Copilot Chat Hooks".
- Investigação do `chat.useHooks` no VS Code Settings mostrou o aviso **"managed by your organization"**.
- Extração do bundle da extensão (`workbench.desktop.main.js`, VS Code 1.128.0) confirmou a causa raiz:

  ```js
  [chat.useHooks]: {
    type: "boolean", default: true,
    restricted: true, disallowConfigurationDefault: true,
    policy: {
      name: "ChatHooks", category: "InteractiveSession", minimumVersion: "1.109",
      value: a => a.chat_preview_features_enabled === false ? false : undefined
    }
  }
  ```

  Ou seja: existe uma policy corporativa (`ChatHooks`) que força `chat.useHooks=false` sempre que a organização do Copilot tiver `chat_preview_features_enabled=false` — e `disallowConfigurationDefault: true` impede qualquer contorno via `configurationDefaults` local. Não há workaround de workspace/usuário.

Os dois artefatos de dado que pareciam confirmar hooks funcionando eram, na verdade: (a) uma sessão de teste manual com `session_id` sintético (`teste-<epoch>`), e (b) uma sessão real cujo `turns/<id>.json` já existia de uma execução manual anterior dos scripts — nenhum hook de fato disparou em nenhum momento nesta investigação.

Esse achado invalida a premissa central da ADR-0001 (coleta "quente" via hooks) para qualquer máquina sujeita à mesma policy — presumivelmente todo o tenant Fiserv do GitHub Copilot.

## Decisão

Substituir o modelo de coleta **push via agent hooks** por um modelo **pull, executado inteiramente no pre-commit** (que já é um hook de **git** nativo, não um "agent hook" do VS Code — continua funcionando, comprovado pelo `collector.log` registrando toda execução de `aggregate.sh`):

1. **Resolução de workspaceStorage → repositório** (`tel_workspace_storage_dirs` em `lib/common.sh`): como o VS Code guarda o histórico de chat (`chatSessions/<sessionId>.jsonl`) por `workspaceStorage/<hash>`, não por repositório, e este workspace é multi-root, a resolução lê `workspace.json` de cada hash (`.folder` para pasta única, `.workspace` para `.code-workspace`, com parser tolerante a JSONC — vírgula sobrando é uma sintaxe válida em `.code-workspace`) e compara com a raiz do repositório atual via caminho canônico.
2. **Extração incremental por sessão** (`extract-usage.sh`, já existente, reaproveitado): para cada transcript encontrado nos hashes resolvidos (tetado aos N mais recentes por rodada, `USAGE_TELEMETRY_MAX_SESSIONS`, default 50), aplica cursor incremental e distila tokens/modelo/tempo — sem carimbar branch por turno (não há mais hook no instante do turno).
3. **Marcadores semânticos direto do transcript** (`tel_extract_markers_all`): varre todas as ocorrências do marcador `<!-- 1flow:telemetry {...} -->` no transcript (não apenas a última). Descoberta relevante: dentro de `chatSessions/*.jsonl`, o texto da resposta é serializado como valor de uma string JSON, então o marcador aparece com um nível adicional de escaping (`\"` em vez de `"`) — a extração decodifica esse nível antes de interpretar o JSON, com fallback para o formato sem escaping. Ocorrências duplicadas (o VS Code grava o mesmo snapshot final mais de uma vez durante o streaming) são colapsadas por igualdade de conteúdo consecutiva.
4. **Ledger de posse** (`claims.jq`, novo — `~/.1flow/telemetry/claims.json`): como não há mais hook no instante de cada turno para carimbar a branch com segurança, a atribuição passa a ser feita no único momento em que sabemos com certeza a branch vigente — o `git commit` atual. Cada turno/marcador novo (`requestId` / `sessionId#ordinal` ainda não presentes no ledger) é reivindicado para o repositório+branch da rodada atual. Regras centrais:
   - **Anti-retroativo**: na primeira execução (`watermark == null`), o watermark é fixado em "agora" e **nada é reivindicado** — evita atribuir de uma vez todo o histórico local (potencialmente meses de sessões) à branch em que o desenvolvedor primeiro commitar após adotar esta versão.
   - **Idempotente por chave**: um turno/marcador já reivindicado nunca é reatribuído — isso é o que garante isolamento entre branches (troca de branch no meio de uma sessão) e entre repositórios (workspace multi-root: quem commitar primeiro reivindica).
   - **Anti-lag**: o watermark avança apenas até o `completedAt` mais recente **efetivamente reivindicado** nesta rodada (nunca para o relógio de parede), evitando perder turnos que completem "no passado" por atraso de flush/extração do transcript.
5. **Agregação filtrada pelo ledger** (`aggregate.jq`, reescrito): em vez de filtrar turnos por um campo `branch` carimbado no evento, filtra consultando `ledger.turns[requestId]`/`ledger.markers[sessionId#ordinal]` para o repo+branch atuais. Turnos já commitados (`$prev.sessions`) não são refiltrados — já foram aceitos como pertencentes a esta branch em execução anterior.
6. **Guarda anti-vazio/anti-regressão** (mantida da correção anterior de bug de branch): nunca cria nem sobrescreve o arquivo de métricas com uma agregação integralmente vazia, e nunca regride um arquivo já commitado com dados para um estado zerado.
7. **Remoção do código de hooks**: `session-start.sh`, `record-event.sh`, `turn-stop.sh`, `subagent-start.sh`, `subagent-stop.sh`, os arquivos de registro `usage-telemetry.json`/`usage-telemetry/hooks.json` (este último, aliás, **nunca era lido** pelo VS Code — que só carrega `.json` diretamente em `.github/hooks/`, não recursivamente em subpastas) e o script de migração de um coletor legado já concluído. Código morto sob a policy atual; se a Fiserv habilitar `chat.useHooks` no futuro, hooks podem voltar como **enriquecimento opcional** (ex.: contadores de ferramenta em tempo real), nunca como dependência.

## Alternativas consideradas

1. **Solicitar exceção de policy para habilitar `chat.useHooks`** — Prós: recupera 100% do escopo original (incluindo `byTool`, `hookEvents`, duração de subagente). Contras: `chat_preview_features_enabled` é um flag de **tenant inteiro** (não por hook), habilitando toda superfície de preview features do Copilot Chat para todos os usuários da conta compartilhada; hooks executam shell arbitrário automaticamente a partir de qualquer `.github/hooks/*.json` clonado — risco elevado em ambiente PCI/financeiro. Mantida como via paralela de longo prazo, não bloqueante.
2. **Copilot CLI** (`~/.copilot/hooks`) — Prós: processo separado, pode não estar sujeito à mesma policy do VS Code. Contras: cobre apenas quem usa o CLI, não o fluxo no editor (a maioria dos desenvolvedores); não testado nesta iteração.
3. **GitHub Copilot Metrics API** (nível organização) — Prós: sem dependência de configuração local. Contras: granularidade de organização/time, não por branch/agente/etapa SDLC — não substitui o 1Flow, poderia complementá-lo.
4. **Manter hooks como única fonte e aceitar coleta zero em ambientes com a policy ativa** — Rejeitada: inviabilizaria o 1Flow para todo o tenant Fiserv, o público-alvo original.

## Consequências

- (+) Telemetria volta a funcionar sem depender de nenhuma mudança de policy ou aprovação administrativa
- (+) Reaproveita ~80% do código já validado (`extract-usage.sh/.jq`, `resolve-model-limits.sh`, guarda anti-vazio, escrita atômica, marcador semântico e sua allowlist)
- (+) Ledger de posse é uma peça nova, pequena e testada isoladamente (8 cenários automatizados: bootstrap, coleta, troca de branch, multi-root, guarda anti-vazio, idempotência, resolução de workspace, privacidade)
- (-) `byTool`, `sdlc.hookEvents.*`, `totals.toolCalls`, `totals.compactions`, `totals.subagentRuns` e `byAgent[].asSubagent` tornam-se estruturalmente zerados (dependiam de `PreToolUse`/`PostToolUse`/`SubagentStart`/`SubagentStop`) — documentado explicitamente em `quality.knownLimitations`, nunca omitido silenciosamente
- (-) Turnos/marcadores anteriores ao primeiro commit após a adoção desta versão não são atribuídos retroativamente a nenhuma branch (proteção anti-retroativo do ledger) — perda aceita, documentada
- (-) Em workspace multi-root, uma sessão que toca dois repositórios é atribuída ao repositório cujo commit reivindicar primeiro — os turnos dessa sessão não aparecem no outro repositório
- (-) Nova dependência leve de `python3` para resolução de `workspaceStorage` e extração de marcadores (mesma dependência soft já usada por `tel_json_escape`) — degrada graciosamente (loga e segue) se ausente

## Conformidade

- **GR-SEC-01**: nenhum secret é lido, logado ou persistido pelos novos componentes
- **GR-SEC-03**: `extract-usage.jq` continua nunca lendo `message`/`response`; `tel_extract_markers_all` é a única rotina que toca texto de resposta, e apenas para localizar o marcador — o mesmo escopo já assumido pela ADR-0001, agora explicitado. Teste automatizado (cenário 8 de `test-aggregate.sh`) garante que conteúdo fora da allowlist do marcador nunca aparece no arquivo de métricas versionado
- **GR-OPS-07**: eventos internos do coletor continuam em `collector.log` no padrão `event.category`/`event.action`

## Referência

- Task: correção do bug de atribuição de branch (`feature/LBCO-984-test`) que motivou a investigação e descoberta da policy `ChatHooks`
- [ADR-0001](0001-1flow-ai-usage-telemetry.md) — decisão original, mecanismo de coleta agora superseded por esta ADR
- `../README.md` — documentação de uso atualizada
- `.github/hooks/usage-telemetry/claims.jq` — implementação do ledger de posse
- `.github/hooks/usage-telemetry/test-aggregate.sh` — suíte de regressão (8 cenários)
