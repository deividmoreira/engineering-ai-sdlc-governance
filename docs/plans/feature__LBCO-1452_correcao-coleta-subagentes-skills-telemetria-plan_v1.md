# Plano: Correção da coleta de subagentes, skills e instructions

> O coletor de telemetria (`usage-telemetry@v13`) descarta 100% das chamadas de subagente embutidas na resposta e atribui o turno do agente pai ao último subagente, então `fiserv-dod` e seus subagentes (com skills/instructions) não aparecem em `executions[]`/`executionSummary` dos blocos. A correção atua só na extração e atribuição (`extract-usage.jq`, `lib/common.sh`, `claims.jq`, `aggregate.jq`), sem alterar o formato do JSON de saída (`schemaVersion` `1.0`, mesmos campos).

**Branch**: `feature/LBCO-1452` | **Data**: 2026-11-27 | **Framework**: `v2.0.16` | **Requisito/Spec**: relato do usuário + análise do `blk-000003` de `temp/feature-LBCO-1423.json`
**Classificação de Risco**: 🟡 Médio (refatoração de coletor interno; sem endpoint, sem dado sensível novo; contrato de saída preservado)
**ADR necessário**: Sim — `.github/hooks/usage-telemetry/adr/0014-atribuicao-por-origem-de-marcador-e-subagentes-embutidos.md`
**Task Context**: Nenhum (Jira LBCO-1452 consultado ao vivo — "Development Complete", sem descrição; usado por decisão do usuário)
**Arquivo do plano**: `docs/plans/feature__LBCO-1452_correcao-coleta-subagentes-skills-telemetria-plan_v1.md` (repo onefiserv-flow-framework)

---

## Contexto Técnico

| Aspecto | Situação / decisão | Evidência ou pendência |
|---------|-------------------|-----------------------|
| Linguagem e versão | Bash + jq + Python 3 embutido (heredoc) | `.github/hooks/usage-telemetry/*.sh`, `*.jq`, `lib/common.sh` |
| Dependências principais | `jq`, `python3`/`python`/`py -3` (sem novas) | README "Suporte a Windows" |
| Persistência | Local: `~/.1flow/telemetry/{turns,claims.json}`; versionado: `.1flow/metrics/<branch>.json` | `aggregate.sh`, `claims.jq` |
| Testes e ferramentas | `bash test-aggregate.sh` (fixtures sintéticas em `mktemp -d`), `bash test-install.sh` | `.github/hooks/usage-telemetry/test-aggregate.sh` |
| Plataforma | Git pre-commit no macOS/Linux/Windows (Git Bash) — mesma lógica jq/Python, bug é cross-platform | ADR-0012 |
| Metas de performance | Não regredir `stage=extract`/`claims` do `collector.log` (hoje 10s / 1s) | `~/.1flow/telemetry/collector.log` |
| Restrições | **Formato do JSON de saída inalterado**; GR-SEC-03 (nunca persistir prompt/resposta); blocos já commitados são imutáveis | ADR-0010, pedido do usuário |
| Escala e escopo | Somente `.github/hooks/usage-telemetry/` + docs | — |

### Causas-raiz confirmadas (transcript real da sessão `78597c22…`, request do `fiserv-dod`)

| # | Causa | Evidência | Efeito no JSON |
|---|-------|-----------|----------------|
| RC1 | `extractSubagentCalls` (`extract-usage.jq`) valida `modelName` com `^[A-Za-z0-9][A-Za-z0-9._:-]{0,127}$`; o VS Code grava o nome de exibição (`"Claude Sonnet 5"`, com espaço) → entrada inteira descartada | Rodando o `extract-usage.jq` atual sobre o transcript: `subagentCalls: 0` nos 3 requests, embora existam 4 `toolInvocationSerialized` com `toolSpecificData.kind="subagent"` | `turns[].subagentCalls=[]` sempre; só sobram os nós "estruturais" (`unreconciled`, `skills: []`); `reconciledSubagentCount=0` |
| RC2 | `tel_extract_markers_all` (`lib/common.sh`) não trata `kind:2` com `k=["requests",idx,"response"]` → cai no `else` → `requestId=null` | 7 de 15 marcadores extraídos sem `requestId` | Atribuição `partial`, ambiguidade, `branchMarkerMismatches` |
| RC3 | Em `kind:1 k=["requests",idx,"result"]`, `metadata.toolCallRounds[].response` (marcador do pai) é serializado **antes** de `metadata.toolCallResults.<toolCallId>__vscode-*` (marcadores dos subagentes); a regra "maior `ordinal` vence" elege o último subagente | Ordinais do request do DoD: `fiserv-dod`=9, tester=10, security=11, reviewer=12, **techdocs=13** | Turno do `fiserv-dod` (modeInfo `fiserv-dod.agent.md`) registrado como `fiserv-techdocs`; DoD some de `executions[]` |
| RC4 | A varredura inclui `result.metadata.renderedUserMessage` (conteúdo do prompt/anexos) | Path com `[1flow-usage]` encontrado ali | Risco de marcador fantasma (ex.: exemplo literal da instruction) e conteúdo de prompt sendo lido sem necessidade |
| RC5 | Deduplicação só de marcadores **consecutivos** idênticos; o mesmo marcador de subagente aparece no append de `response` e no `result` | tester/security/reviewer/techdocs aparecem 2–3× | `byAgent[].outcomes` inflado (ex.: tester `approved: 4` com 2 invocações) |
| RC6 | Corrigido RC1, os nós estruturais (`transcripts/<sessionId>.jsonl`) passam a duplicar os filhos (mesmo `toolCallId`) | `toolCallId` idêntico nas duas fontes (`toolu_01PRMg…`) | Dupla contagem de `subagentCount` |

Fora do escopo do coletor (registrado): `fiserv-security`/`fiserv-techdocs` emitiram marcador sem `skills=` — é aderência do agente ao protocolo, não falha de coleta.

## Verificação de Governança

| Gate / padrão aplicável | Evidência antes do design | Resultado após o design | Ação necessária |
|------------------------|---------------------------|-------------------------|-----------------|
| Contrato do JSON de saída (pedido do usuário) | `schemaVersion: "1.0"`, campos de `executions[]` definidos em `aggregate.jq` | Conforme — só valores mudam; campos internos novos (`origin`, `toolCallId` do marcador) ficam no NDJSON intermediário/ledger local | Teste de "shape" comparando chaves do JSON antes/depois (Fase 1) |
| GR-SEC-03 (sem prompt/PII) | `extractSubagentCalls` já é allowlist; marcadores varrem request inteiro | Conforme — reduz superfície (deixa de varrer `renderedUserMessage`); `toolCallId` é identificador opaco já persistido hoje | Teste anti-vazamento (prompt/descrição do subagente) mantido |
| GR-SEC-01 | Nenhum secret envolvido | N/A — sem secrets | — |
| GR-OPS-07 (logging estruturado) | `collector.log` usa `event.category=telemetry event.action=...` | Conforme — novos avisos seguem o padrão | Fase 3/4 |
| GR-OPS-01 / GR-OPS-03 | Sem endpoint nem integração externa | N/A justificado | — |
| Portabilidade Windows (ADR-0012) | Python com `newline='\n'`, estado via arquivo | Conforme — sem novo argv/`--argjson` grande | Rodar suíte também no Git Bash (Fase Final) |
| Imutabilidade de blocos (ADR-0010) | Blocos committed congelados | Conforme — sem reparo retroativo (decisão do usuário) | Documentar no README |

## Arquitetura da Solução

**Mudança arquitetural**: Não — mesmo pipeline (`extract-usage.sh` → `tel_extract_markers_all` → `claims.jq` → `aggregate.jq`), mesmas fontes e mesmo artefato. Muda a **regra de atribuição** (passa a considerar a origem do marcador), registrada em ADR.
**Arquitetura atual**: `extract-usage.jq` destila `chatSessions/<id>.jsonl` em turnos (incl. `subagentCalls`); `tel_extract_markers_all` produz NDJSON de marcadores com `requestId`/`ordinal`; `claims.jq` decide posse/veto (maior `ordinal` por `requestId`); `aggregate.jq` resolve o agente por span (maior `ordinal`), monta `executions[]` (raiz + filhos via `subagentCalls` + nós estruturais) e `executionSummary`.
**Arquitetura proposta**: igual, com três ajustes: (1) extração de subagente tolerante ao nome de exibição do modelo; (2) cada marcador recebe `origin` (`parent`/`subagent`/`unknown`) e, quando subagente, o `toolCallId` de origem; (3) a escolha do dono do turno ignora marcadores `origin=subagent` (fallback para a regra atual se não houver outro), e o filho casa com seu marcador por `toolCallId` (fallback por nome).

| Componente / módulo | Responsabilidade | Alteração planejada | Interfaces / dependências |
|---------------------|------------------|---------------------|---------------------------|
| `.github/hooks/usage-telemetry/extract-usage.jq` | Destilar turnos e `subagentCalls` | alterado — regex de `modelName` aceita espaço/parênteses; normaliza para `modelId` slug (`copilot/claude-sonnet-5`) | Estado em `~/.1flow/telemetry/turns/*.json` |
| `.github/hooks/usage-telemetry/lib/common.sh` (`tel_extract_markers_all`) | Extrair marcadores | alterado — tratar `kind:2 …response`; varredura por partes (texto vs. `toolSpecificData.result` de subagente; `toolCallRounds` vs. `toolCallResults`); ignorar `renderedUserMessage`; dedupe por (`requestId`,`origin`,`toolCallId`,payload) | NDJSON intermediário (+`origin`, `toolCallId`) |
| `.github/hooks/usage-telemetry/claims.jq` | Posse e veto por branch/repo | alterado — veto decidido pelo marcador do pai (`origin!=subagent`), não pelo maior `ordinal` bruto | Ledger `claims.json` (local) |
| `.github/hooks/usage-telemetry/aggregate.jq` | Resolução de agente, `executions[]`, resumos | alterado — `resolveAgentsForSession` e veto (l.~741) com regra de origem; `markerForNode` por `toolCallId`; filtra nós estruturais já reconciliados; não projeta `origin` para a saída | Artefato `.1flow/metrics/*.json` (formato inalterado) |
| `.github/hooks/usage-telemetry/extract-subagents.jq` | Nós estruturais | preservado | — |
| `test-aggregate.sh` | Regressão | alterado — novos cenários com shape real | — |

**Fluxos e contratos**: `chatSessions/*.jsonl` → turnos com `subagentCalls[{toolCallId, agentName, modelName, isComplete}]` → marcadores `{agent, outcome, skills, instructions, requestId, ordinal, origin, toolCallId?}` → `executions[]`: raiz (`role=orchestrator`, agente = marcador `parent` ou `modeInfo`) + filhos (`role=subagent`, `depth=1`, `parentExecutionId`, `skills`/`instructions`/`outcome` do marcador do próprio subagente, `copilotCredits: null`, `accountingScope: "unallocated"`).
**Aspectos transversais**: privacidade melhora (menos conteúdo varrido); performance: varredura por partes evita serializar `result.metadata` inteiro duas vezes; logs `collector.log` padrão GR-OPS-07.
**Compatibilidade e transição**: marcadores antigos no ledger sem `origin` → tratados como `unknown` (regra atual). Mudança de `ordinal` após o fix pode alterar chaves `sessionId#ordinal` do ledger → validar idempotência (Fase 4); se houver re-reivindicação, adotar chave estável interna (`sessionId#requestId#hash`). Topo cumulativo (`executions`, `executionSummary`, `byAgent`, `sdlc`) é recomputado e fica correto; blocos committed permanecem como estão. Rollback: reverter os 4 arquivos (`collectorVersion` volta a `v13`).
**Decisões e alternativas**: (a) usar `modeInfo.uriPath` como desempate do pai — rejeitado como regra primária (não existe para subagentes nem para modos nativos), mantido apenas como fallback existente; (b) preencher créditos do filho — rejeitado pelo usuário (risco de dupla contagem no consumidor); (c) reparo retroativo de blocos — rejeitado pelo usuário.

### Diagrama de Arquitetura

N/A — sem mudança arquitetural (mesmos componentes, fontes e artefato). Fluxo afetado, para referência:

```mermaid
flowchart LR
    cs["chatSessions/id.jsonl"] -->|"kind 0/1/2"| ex["extract-usage.jq<br/>subagentCalls (RC1)"]
    cs -->|"kind 0/1/2"| mk["tel_extract_markers_all<br/>origin + toolCallId (RC2-RC5)"]
    tr["transcripts/id.jsonl"] --> es["extract-subagents.jq"]
    ex --> cl["claims.jq<br/>veto pelo pai"]
    mk --> cl
    cl --> ag["aggregate.jq<br/>dono do turno, filhos, dedupe estrutural (RC6)"]
    es --> ag
    ag --> out[(".1flow/metrics/branch.json<br/>formato inalterado")]
```

**Delta**: nenhuma relação nova; mudam regras internas de `ex`, `mk`, `cl` e `ag`.

## Estrutura do Projeto

```text
onefiserv-flow-framework/
├── .github/hooks/usage-telemetry/
│   ├── extract-usage.jq                 # alterado — RC1 (regex modelName + normalização)
│   ├── lib/common.sh                    # alterado — RC2..RC5 (tel_extract_markers_all)
│   ├── claims.jq                        # alterado — veto pelo marcador do pai
│   ├── aggregate.jq                     # alterado — dono do turno, markerForNode, RC6, sem vazar origin
│   ├── extract-subagents.jq             # existente — preservado
│   ├── test-aggregate.sh                # alterado — cenários 11c..11h
│   ├── VERSION                          # alterado — usage-telemetry@v14
│   ├── README.md                        # alterado — troubleshooting "subagentes/skills ausentes"
│   └── adr/0014-atribuicao-por-origem-de-marcador-e-subagentes-embutidos.md  # novo
└── CHANGELOG.md                         # alterado — entrada Corrigido
```

**Decisão de estrutura**: tudo permanece dentro de `usage-telemetry/` (layout self-contained, ADR-0004); fixtures são geradas no próprio `test-aggregate.sh` (padrão existente), sem arquivos de transcript reais no repo.
**Artefatos do plano**: `/memories/session/plan.md` e este arquivo.

## Controle de Complexidade

| Complexidade / desvio | Por que é necessário | Alternativa mais simples rejeitada e motivo | ADR / aprovação necessária |
|----------------------|----------------------|--------------------------------------------|----------------------------|
| Varredura de marcadores por parte do request (não por request inteiro serializado) | Ordem de serialização do `result` não é cronológica; só a origem distingue pai de subagente | Só relaxar regex (RC1) — não corrige atribuição do DoD (RC3) | ADR-0014 |
| Campo interno `origin`/`toolCallId` no NDJSON de marcador | Necessário para casar filho↔marcador e escolher o pai | Casar por nome de agente — falha com o mesmo subagente chamado 2× no turno | ADR-0014 (campo interno, fora do artefato) |

## Fases de Implementação

### Fase 1 — Fixtures com shape real e testes vermelhos

**Objetivo e critérios atendidos**: CA1–CA6 reproduzidos em teste antes do fix.
**Pré-requisitos**: nenhum.

1. Em `test-aggregate.sh`, criar helper `write_response_append` que grava `kind:2 k=["requests",idx,"response"]` com partes `toolInvocationSerialized` (`toolId: runSubagent`, `toolSpecificData: {kind: "subagent", agentName, modelName: "Claude Sonnet 5", credits, result}`) e partes de texto com o marcador do pai — conteúdo 100% sintético.
2. Helper `write_result_set` que grava `kind:1 k=["requests",idx,"result"]` com `metadata.renderedUserMessage` (contendo um marcador-exemplo com branch divergente), `metadata.toolCallRounds[].response` (marcador do pai) e `metadata.toolCallResults["<toolCallId>__vscode-1"]` (marcadores dos subagentes), nesta ordem (reproduz RC3).
3. Cenários novos (*depende de 1–2*):
   - **11c** RC1: `subagentCalls` com 4 filhos; `executionSummary.reconciledSubagentCount=4`, `unreconciledSubagentCount=0`.
   - **11d** RC3: raiz do turno = `fiserv-dod` (não `fiserv-techdocs`); filhos com `skills` de seus marcadores.
   - **11e** RC2: todos os marcadores do request com `requestId`; `quality.agentAttribution="exact"`.
   - **11f** RC4: marcador em `renderedUserMessage` ignorado; `vetoedMarkers` não incrementa.
   - **11g** RC5: `byAgent[fiserv-tester].outcomes.approved == 1` para 1 invocação.
   - **11h** RC6: mesmo `toolCallId` em `transcripts/` + `response` → 1 nó filho, sem nó estrutural duplicado.
4. Teste de contrato de formato: comparar o conjunto de paths de chaves (`jq '[paths|map(if type=="number" then 0 else . end)]|unique'`) do artefato gerado contra o baseline do cenário 11b atual — nenhuma chave nova/removida; nenhum `origin` no artefato.

**Arquivos a modificar**: `.github/hooks/usage-telemetry/test-aggregate.sh`
**Verificação**: `bash .github/hooks/usage-telemetry/test-aggregate.sh` → 11c–11h falham pelo motivo esperado; cenários existentes continuam verdes.

### Fase 2 — Extração de subagentes (RC1)

**Objetivo**: CA1. **Pré-requisitos**: Fase 1.

1. `extract-usage.jq` / `extractSubagentCalls`: aceitar `modelName` com `^[A-Za-z0-9][A-Za-z0-9 ._:()-]{0,127}$`; manter `toolCallId`/`agentName` com as regras atuais.
2. Normalizar `modelName` para o mesmo formato de `modelId` dos turnos (`copilot/` + minúsculas + espaços→`-`), preservando a chave `modelName` no estado interno (sem novo campo).
3. Em `aggregate.jq` (nó filho, l.~470): `provenance.modelId.confidence` = `high` se o slug normalizado existir entre os `modelId` da sessão, senão `medium` (valores já usados no artefato).
4. Manter `isComplete`; **não** extrair `credits` (decisão: `copilotCredits: null`).

**Arquivos a modificar**: `extract-usage.jq`, `aggregate.jq` (`buildExecutionsForSession`, nó filho)
**Verificação**: cenário 11c verde; rodar `jq -n --slurpfile prevIn <(echo null) -f extract-usage.jq <transcript>` num transcript real local mostra `subagentCalls>0` (evidência manual, sem versionar o transcript).

### Fase 3 — Extração de marcadores por origem (RC2, RC3, RC4, RC5)

**Objetivo**: CA2–CA5. **Pré-requisitos**: Fase 1 (*paralelo com Fase 2*).

1. `tel_extract_markers_all` (Python embutido): novo ramo `kind==2 and k==["requests",idx,"response"]` resolvendo `requestId` por `known_request_ids[idx]`.
2. Nova função `scan_response_parts(parts, req_id)`: parte com `toolSpecificData.kind=="subagent"` → varre só `toolSpecificData.result` com `origin="subagent"`, `toolCallId=parte.toolCallId`; demais partes → `origin="parent"`. Usada em `kind:0`, `kind:2 requests`, `kind:1/2 …response`.
3. Nova função `scan_result(result, req_id)` para `k=[…,"result"]`: `metadata.toolCallRounds[].response` → `parent`; `metadata.toolCallResults.<key>` → `subagent` com `toolCallId = key.split("__")[0]` (validado pelo regex de `toolCallId` já existente); **ignora** `metadata.renderedUserMessage`; demais paths → `unknown`.
4. Request inteiro (fallback para formato desconhecido) continua varrido com `origin="unknown"` e sem varrer `message`/`variableData` (lado do prompt).
5. Dedupe: descartar repetição de (`requestId`, `origin`, `toolCallId`, payload sanitizado) mesmo não consecutiva; para marcadores sem `requestId` manter a regra atual (consecutivos).
6. `ordinal` continua sequencial após o dedupe; adicionar `origin` (e `toolCallId` quando houver) ao NDJSON.
7. Log `event.category=telemetry event.action=collector.markers` com contagens por origem (sem conteúdo).

**Arquivos a modificar**: `.github/hooks/usage-telemetry/lib/common.sh`
**Verificação**: cenários 11e, 11f, 11g verdes; reexecutar o extrator no transcript real local → DoD com `origin=parent`, 4 subagentes `origin=subagent` com `toolCallId`, nenhum `requestId=null` no request do DoD.

### Fase 4 — Atribuição pai/filho e dedupe estrutural (RC3, RC6)

**Objetivo**: CA3, CA6, CA7. **Pré-requisitos**: Fases 2 e 3.

1. Definir em `claims.jq` e `aggregate.jq` a mesma regra `ownerMarker(group)`: entre os marcadores de um `requestId`, maior `ordinal` com `origin != "subagent"`; se não houver, maior `ordinal` geral (compatível com ledger antigo).
2. `claims.jq` (bloco de veto, l.~176): trocar `max_by(.ordinal)` por `ownerMarker`.
3. `aggregate.jq`: `resolveAgentsForSession` ignora `origin=="subagent"` ao construir `$orderedPairs` (subagente nunca reivindica span); mesma regra no veto da l.~741.
4. `markerForNode` do filho: casar por `toolCallId` (`origin=subagent`); fallback por nome normalizado (comportamento atual).
5. `buildExecutionsForSession`: excluir de `$structuralExecutions` os eventos cujo `toolCallId` já está em algum `turn.subagentCalls` da sessão.
6. `byAgentFromMarkers`/`computeSdlcFor`: usar o conjunto já deduplicado; garantir que nenhuma projeção copie `origin`/`toolCallId` do marcador para a saída.
7. Idempotência do ledger: rodar o cenário 12 (3 execuções seguidas) e um cenário de upgrade (ledger gerado com v13 + coleta v14) — sem créditos/invocações duplicados; se duplicar, trocar a chave interna do ledger para `sessionId#requestId#hash(payload)` com migração transparente.
8. `VERSION` → `usage-telemetry@v14`.

**Arquivos a modificar**: `claims.jq`, `aggregate.jq`, `VERSION`
**Verificação**: 11c–11h e contrato de formato verdes; cenários 1–12 existentes verdes; reprocessar localmente a branch do `onboarding-hello-world-009` (cópia em `mktemp`) e conferir no topo: turno do DoD = `fiserv-dod`, 4 filhos com `parentExecutionId`, `unreconciledSubagentCount=0` para essa sessão.

### Fase 5 — Documentação e ADR

1. ADR `adr/0014-atribuicao-por-origem-de-marcador-e-subagentes-embutidos.md` (emenda ADR-0006/0007/0013): origem do marcador, regra `ownerMarker`, exclusão de `renderedUserMessage`, sem reparo retroativo.
2. README: sintoma "subagentes/skills ausentes ou turno do DoD atribuído a subagente" com causa e correção; nota de que blocos committed não são reescritos.
3. `CHANGELOG.md`: entrada "Corrigido" (usage-telemetry@v14).

**Arquivos a modificar**: `README.md`, `adr/0014-…md` (novo), `CHANGELOG.md`
**Verificação**: links relativos válidos; nenhum dado real de transcript nos documentos.

---

### Fase Final — Validação DoD ⚠️ OBRIGATÓRIA

1. Concluídas todas as fases acima, invocar **obrigatoriamente**:
   ```
   @fiserv-dod Valide o DoD desta tarefa: Correção da coleta de subagentes, skills e instructions
   ```
   Ou usar o botão **✅ Validate DoD**.
2. Aguardar decisão **APROVADO ✅** — sem aprovação, a tarefa não está concluída
3. Se **BLOQUEADO ❌**: corrigir os itens apontados e re-invocar `@fiserv-dod`

---

## Rastreabilidade e Estratégia de Testes

| Requisito / critério de aceite | Fase / arquivos | Nível e cenário de teste | Comando / evidência esperada |
|-------------------------------|----------------|-------------------------|-----------------------------|
| CA1 — subagentes embutidos extraídos com nome de modelo de exibição | F2 `extract-usage.jq` | Integração 11c | `reconciledSubagentCount=4`, `unreconciled=0` |
| CA2 — todo marcador de `response`/`result` com `requestId` | F3 `common.sh` | Integração 11e | `agentAttribution="exact"` |
| CA3 — turno atribuído ao agente pai (DoD), não ao último subagente | F3+F4 | Integração 11d | raiz `agentName="fiserv-dod"` |
| CA4 — skills/instructions de cada subagente no nó filho e no `executionSummary` do bloco | F4 `aggregate.jq` | Integração 11d | `executionSummary.skills` contém `pr-review-corporate`, `coverage-enforcement` |
| CA5 — conteúdo do prompt não gera marcador | F3 | Integração 11f | `vetoedMarkers` inalterado |
| CA6 — sem dupla contagem (marcador repetido / nó estrutural) | F3+F4 | Integração 11g, 11h | `outcomes.approved=1`; 1 nó por `toolCallId` |
| CA7 — formato do JSON inalterado | F1–F4 | Contrato (paths de chaves) | diff de paths vazio; `schemaVersion="1.0"`; sem `origin` |
| CA8 — regressão e idempotência | F4 | Cenários 1–12 + upgrade v13→v14 | suíte 100% verde |
| CA9 — cross-platform | F2–F4 | Suíte no Git Bash (Windows) | mesma saída que macOS |

---

## Definition of Done (DoD)

| # | Critério | Aplicável? | Como verificar |
|---|----------|------------|----------------|
| 1 | Cobertura ≥ 90% | ✅ (cenários sobre o delta) | `bash .github/hooks/usage-telemetry/test-aggregate.sh` — todos os ramos novos exercitados (RC1–RC6) |
| 2 | Segurança | ✅ sempre | `@fiserv-security` — GR-SEC-01..07, foco GR-SEC-03 (sem conteúdo de prompt/resposta no artefato) |
| 3 | Resiliência | N/A | Sem integração externa; fail-open do coletor preservado |
| 4 | OpenAPI | N/A | Sem endpoint |
| 5 | Code Review | ✅ sempre | `@fiserv-reviewer` — zero [BLOCKING] |
| 6 | TechDocs | ✅ sempre | `@fiserv-techdocs` — README de `usage-telemetry` + ADR-0014 |

> ⚠️ **Gate obrigatório**: ao concluir todas as fases, execute a **Fase Final — Validação DoD** ou use o botão **✅ Validate DoD**.
> A tarefa **NÃO está concluída** sem aprovação **APROVADO ✅** do `fiserv-dod`.

---

## TechDocs

**Feature slug**: `usage-telemetry` (documentação self-contained em `.github/hooks/usage-telemetry/README.md`)
**O que documentar**: regra de atribuição por origem do marcador; extração de subagentes embutidos; exclusão de `renderedUserMessage`; limitação "sem reparo retroativo de blocos"; troubleshooting do sintoma.
**Arquivo principal**: `.github/hooks/usage-telemetry/README.md` + `adr/0014-…md`
**Atualizar também**: `CHANGELOG.md`

---

## Riscos e Guardrails

| Item | Detalhe |
|------|---------|
| Guardrails aplicáveis | GR-SEC-03, GR-OPS-07; contrato de formato do artefato |
| ADR necessário | Sim — `adr/0014-atribuicao-por-origem-de-marcador-e-subagentes-embutidos.md` |
| Escalação | Nenhuma (risco 🟡) |
| SLO impact | Baixo — só o pre-commit local; métrica de tempo do `collector.log` monitorada |
| Risco: formato do transcript do VS Code mudar | Mitigado por `origin="unknown"` + regra antiga como fallback; cenários com shape real |
| Risco: reordenação de `ordinal` afetar ledger | Cenário de upgrade v13→v14 (Fase 4, passo 7) |
| Risco: consumidor somar `executions[].copilotCredits` | Filhos permanecem `null` (decisão do usuário) |

---

## Fluxo SDLC desta Tarefa

```
fiserv-plan (este plano)
  ↓ ▶ Start Implementation
fiserv-implementation (implementação SDLC)
  ↓ ✅ Validate DoD
fiserv-dod  →  fiserv-tester → fiserv-security → fiserv-architect → fiserv-reviewer → fiserv-techdocs
  ↓ 🚀 Release Check
fiserv-release
```

---

## Decisões e Escopo

- **Incluído**: RC1–RC6; testes com shape real; ADR-0014; README/CHANGELOG; `usage-telemetry@v14`.
- **Excluído deliberadamente**: alteração de formato/`schemaVersion`; créditos por subagente (`copilotCredits` do filho permanece `null`); reparo retroativo de blocos committed (ex.: `blk-000003` continua com `fiserv-techdocs`); aderência dos agentes `fiserv-security`/`fiserv-techdocs` ao campo `skills=` do marcador; evidência de skill por leitura de `SKILL.md` (exigiria novo valor de `evidence`).
- **Suposições**: o shape observado no VS Code atual (`toolSpecificData.kind="subagent"`, `toolCallResults.<toolCallId>__vscode-*`) é o mesmo no Windows; `byAgent[].invocations` continua contando apenas turnos (subagentes seguem `attributionSource="marker-only"` no `byAgent`, mas passam a aparecer corretamente em `executions[]`/`executionSummary`).

---
_ai generated by fiserv-plan v2.0.16_
