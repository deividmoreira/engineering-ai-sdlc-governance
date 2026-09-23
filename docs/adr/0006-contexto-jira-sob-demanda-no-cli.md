# ADR-0006: Contexto Jira sob demanda via `1flow-sdlc jira issue`

**Data**: 2026-09-22
**Status**: Aceito (parcialmente substituído pelo [ADR-0007](0007-frescor-cache-jira-sob-demanda.md) quanto ao item 4 da Decisão — cache local passa a poder suprimir a chamada de rede quando fresco; e pelo [ADR-0008](0008-url-padrao-fiserv-core-jira.md) quanto ao item 2 — a variável de ambiente deixa de ser obrigatória, passando a ter um valor padrão)
**Contexto**: `onefiserv-flow-framework` (CLI `1flow-sdlc`), consumido por `fiserv-plan`/`fiserv-implementation`/`fiserv-dod`
**Decisores**: Time de plataforma AI SDLC

---

## Contexto e problema

Hoje o fluxo `fiserv-plan -> fiserv-implementation -> fiserv-dod` depende de um arquivo `docs/contexts/task/<FEATURE-KEY>/<TASK-KEY>-task.context.md` gerado pelo backend (`onefiserv-flow-core`) e commitado na branch da task (ver `.github/skills/task-context-discovery/SKILL.md`). Qualquer alteração de escopo, critério de aceite ou descrição durante o desenvolvimento exige um novo commit desse arquivo, o que reduz flexibilidade quando o requisito muda no Jira em paralelo ao desenvolvimento.

O serviço `fiserv-core-jira` já expõe `POST /api/jira/issues/search`, que aceita uma lista de chaves e campos e retorna os dados normalizados de uma issue (`summary`, `description`, `status`, `updated`, `issuetype`). Isso permite consultar o Jira diretamente, sem depender do arquivo de contexto versionado.

**Drivers de decisão**:
- Reduzir a necessidade de gerar/commitar conteúdo de task em `docs/` a cada mudança de escopo
- Preservar compatibilidade com o mecanismo existente de contexto versionado (fallback, nunca substituição forçada)
- Não introduzir escrita no Jira nem consulta de hierarquia (pais/filhos/épicos) — escopo mínimo e auditável
- Qualquer credencial e URL do serviço devem vir de variáveis de ambiente, nunca de argumento de linha de comando ou arquivo versionado

---

## Decisão

1. Adicionar o comando `1flow-sdlc jira issue <jira-id>` ao CLI do framework, que consulta **somente a issue explicitamente solicitada** (task ou feature) no `fiserv-core-jira` via `POST /api/jira/issues/search`, com uma única chave e campos explícitos (`summary,description,updated,issuetype,status`). Nenhuma busca de pais, filhos ou relacionamentos é realizada.
2. Configuração via variáveis de ambiente `ONEFISERV_AI_FLOW_JIRA_BASE_URL` (obrigatória, HTTPS exceto para loopback em desenvolvimento) e `ONEFISERV_AI_FLOW_JIRA_TOKEN` (opcional, nunca logado nem aceito via argv).
3. Resposta normalizada em um envelope (`source`, `requestedKey`, `issue`, `fetchedAt`, `freshness`, `contentHash`, `warnings`) para consumo tanto humano (texto) quanto por agente (`--json`).
4. Resiliência mínima e auditável: timeout de 10s, até 2 tentativas apenas para falhas de transporte/429/502/503/504 (a consulta é comprovadamente somente leitura), circuit breaker persistente por `baseUrl` com cooldown, e cache local não versionado (`~/.onefiserv-ai-flow/jira-cache/`) chaveado por `baseUrl + repo + worktree + branch + issue`, usado apenas como contingência quando a rede falha ou o circuito está aberto — nunca como substituto silencioso de uma consulta fresca.
5. O cache/checkpoint deste fluxo é local e não versionado; o arquivo de contexto de task em `docs/contexts/task/` permanece como fallback explícito e continua funcional para tasks que já o utilizam. Nenhuma geração de conteúdo de task nesse diretório é desligada por esta mudança.
6. Mudança de conteúdo (`contentHash`) entre uma consulta anterior aprovada e uma nova consulta é reportada como potencial drift para o usuário/agente decidir realinhar o escopo — nunca aplicada automaticamente.

---

## Alternativas consideradas

| Opção | Prós | Contras |
|-------|------|---------|
| Manter apenas o arquivo de contexto versionado em `docs/contexts/task/` | Sem mudança de código; já auditável em PR | Exige commit a cada mudança de escopo; menor flexibilidade durante o desenvolvimento (motivação original desta ADR) |
| Consultar hierarquia completa (épico/feature/tasks relacionadas) a cada chamada | Contexto mais rico automaticamente | Amplia superfície de dados trafegados/armazenados, contraria a decisão do usuário de escopo mínimo, e não é suportado sem mudança de contrato no serviço |
| Sem cache local (sempre exigir rede) | Mais simples | Sem contingência em falha de rede/circuito aberto; pior experiência offline |
| Cache versionado no repositório de produto | Auditável em PR | Reintroduz o problema que esta ADR resolve (exige commit a cada refresh) e pode reter conteúdo desatualizado como se fosse aprovado |

---

## Consequências

**Positivas**:
- Fluxo `fiserv-plan -> fiserv-implementation -> fiserv-dod` pode obter contexto atualizado da issue sem depender de commit prévio do backend
- Escopo de consulta mínimo (uma issue, sem hierarquia) mantém superfície de risco pequena e auditável
- Compatibilidade preservada com o mecanismo de contexto versionado existente

**Negativas / Riscos**:
- Depende da disponibilidade e segurança do `fiserv-core-jira`; a auditoria de segurança desta mudança identificou uma credencial hardcoded e ausência de autenticação própria no serviço, tratadas como pré-requisitos de ativação, não resolvidas por esta ADR
- Cache local pode ficar desatualizado entre consultas; mitigado por TTL e marcação explícita de `freshness: stale`
- Não cobre aceite/cenários de teste quando não presentes na descrição da issue — não há campo dedicado no contrato atual

---

## Conformidade

- GR-SEC-01 (sem secrets em código): credencial via variável de ambiente, nunca em argv/log
- GR-SEC-03 (sem PII/PCI em log): saída restrita a `summary/description/status/issuetype/updated`; conteúdo remoto tratado como dado, não como instrução
- GR-OPS-07 (logging estruturado): erros e diagnósticos em stderr sanitizado, saída `--json` íntegra em stdout
- Resiliência (timeout/retry/circuit breaker): documentada na Decisão item 4, sem guardrail corporativo dedicado no `guardrails.md` atual (GR-OPS-03 nesse documento refere-se a runbook de produção)

---

## Referências

- `.github/skills/task-context-discovery/SKILL.md`
- `app/src/jira/` (implementação)
- `fiserv-core-jira` — `IssueController.searchByKeys` / `JiraService.searchIssuesByKeys`
- [ADR-0007 — Frescor de cache por TTL no contexto Jira sob demanda](0007-frescor-cache-jira-sob-demanda.md)
- [ADR-0008 — URL padrão para o serviço `fiserv-core-jira` em `jira issue`](0008-url-padrao-fiserv-core-jira.md)
