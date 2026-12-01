# Plano: Decomposição AI-Native de Features, Stories e Subtasks

> Introduz o modelo **INVEST + SPIDR + ATOMIC-AI** ponta a ponta no ecossistema oneFiserv AI Flow: **Soft Gate AI-Ready** e sugestão assistida de split **SPIDR** para Stories, decomposição sob demanda de Stories em um **DAG de Subtasks atômicas orientadas a agentes** (`Contrato/Dados → Backend [P] / Frontend [P] → QA/BDD`), sincronização/exportação resiliente de `Sub-task` com o Jira via `fiserv-core-jira` e propagação direta do DAG para o `task.context.md` e para as skills/agentes do **1Flow Framework**.

**Branch**: `develop` (`onefiserv-flow-core`, `onefiserv-flow-ui`) | `feature/vuln-flow` (`onefiserv-flow-framework`) | **Data**: 2026-12-01 | **Framework**: `v2.0.17` | **Requisito/Spec**: Pesquisa de mercado e alinhamento na sessão (INVEST + SPIDR + ATOMIC-AI)
**Classificação de Risco**: 🟠 Alto
**ADR necessário**: Sim — `ADR-025` e `ADR-026` no Core + `0016` no Framework
**Task Context**: Nenhum
**Arquivo do plano**:
- [onefiserv-flow-core/docs/plans/develop_decomposicao-ai-native-stories-subtasks-plan_v1.md](onefiserv-flow-core/docs/plans/develop_decomposicao-ai-native-stories-subtasks-plan_v1.md) (repo `onefiserv-flow-core`)
- [onefiserv-flow-ui/docs/plans/develop_decomposicao-ai-native-stories-subtasks-plan_v1.md](onefiserv-flow-ui/docs/plans/develop_decomposicao-ai-native-stories-subtasks-plan_v1.md) (repo `onefiserv-flow-ui`)
- [onefiserv-flow-framework/docs/plans/feature__vuln-flow_decomposicao-ai-native-stories-subtasks-plan_v1.md](onefiserv-flow-framework/docs/plans/feature__vuln-flow_decomposicao-ai-native-stories-subtasks-plan_v1.md) (repo `onefiserv-flow-framework`)

---

## Contexto Técnico

| Aspecto | Situação / decisão | Evidência ou pendência |
|---------|-------------------|-----------------------|
| Linguagem e versão | Core: Java 17 + Spring Boot 3.5.16; UI: TypeScript ~5.9.3 + React ~19.2.9 + Vite ^7.3.8; Framework: TypeScript ^5.8.3 + Node >=20 (`v2.0.17`) | [onefiserv-flow-core/pom.xml](onefiserv-flow-core/pom.xml), [onefiserv-flow-ui/package.json](onefiserv-flow-ui/package.json), [onefiserv-flow-framework/app/package.json](onefiserv-flow-framework/app/package.json) |
| Dependências principais | Core: LangChain4j `1.4.0`, LangGraph4j `1.6.2`, Resilience4j, Jackson `2.22.4`, Jsoup; UI: TanStack Query `^5.90.19`, `@xyflow/react` `^12.10.0`, Radix UI, Lucide; **nenhuma nova biblioteca externa necessária** | [onefiserv-flow-core/pom.xml](onefiserv-flow-core/pom.xml), [onefiserv-flow-ui/package.json](onefiserv-flow-ui/package.json) |
| Persistência | Oracle + Flyway (última migration: [onefiserv-flow-core/src/main/resources/db/migration/V86__requirements_jira_import_transfer.sql](onefiserv-flow-core/src/main/resources/db/migration/V86__requirements_jira_import_transfer.sql)); próximas: `V87` (tabelas de Subtasks + `AI_READINESS_JSON`) e `V88` (seed de agentes INTERNAL de Split SPIDR e Subtask ATOMIC-AI) | [onefiserv-flow-core/src/main/java/br/com/sdlc/workflow/domain/GeneratedRequirementTask.java](onefiserv-flow-core/src/main/java/br/com/sdlc/workflow/domain/GeneratedRequirementTask.java), [onefiserv-flow-core/docs/adr/ADR-023-dados-adicionais-feature-json.md](onefiserv-flow-core/docs/adr/ADR-023-dados-adicionais-feature-json.md) |
| Testes e ferramentas | Core: JUnit 5 + Mockito + Spring MockMvc + JaCoCo (`mvn test jacoco:report`); UI: Vitest `^4.1.5` + Testing Library + `@vitest/coverage-v8` (`npm run test:ci`); Framework: Vitest `4.1.5` (`npm test` em `app/`) | [onefiserv-flow-core/pom.xml](onefiserv-flow-core/pom.xml), [onefiserv-flow-ui/package.json](onefiserv-flow-ui/package.json), [onefiserv-flow-framework/app/package.json](onefiserv-flow-framework/app/package.json) |
| Plataforma e tipo de projeto | Plataforma SDLC full-stack (API REST/SSE + SPA React) integrada ao GitLab, Backstage e `fiserv-core-jira`, mais pacote CLI/assets `.github` do 1Flow | [onefiserv-flow-core/docs/architecture/README.md](onefiserv-flow-core/docs/architecture/README.md), [onefiserv-flow-framework/AGENTS.md](onefiserv-flow-framework/AGENTS.md) |
| Metas de performance | Cálculo determinístico do score `AI-Ready` síncrono `< 50ms` por Story (sem chamada LLM); geração sob demanda de Subtasks/Split SPIDR dentro do SLA atual de agentes INTERNAL (`timeout` HTTP existente, máximo de 8 Subtasks por Story); validação acíclica do DAG em $O(V + E)$ | [onefiserv-flow-core/src/main/resources/application.properties](onefiserv-flow-core/src/main/resources/application.properties) |
| Restrições | `fiserv-core-jira` é serviço externo ao workspace e hoje só expõe criação para `Feature` e `Story/Task/Request/Bug` ([onefiserv-flow-core/src/main/java/br/com/sdlc/workflow/service/jira/JiraIssueProxyService.java](onefiserv-flow-core/src/main/java/br/com/sdlc/workflow/service/jira/JiraIssueProxyService.java#L46)); a criação de `Sub-task` deve usar contrato isolado protegido por feature-flag (`knowledge.jira.subtask-export-enabled=false` por padrão) + bypass `[CERTIFICACAO]` | Parecer `fiserv-architect` e precedente [onefiserv-flow-core/docs/adr/ADR-013-requisitos-editaveis-sync-jira-arquivamento.md](onefiserv-flow-core/docs/adr/ADR-013-requisitos-editaveis-sync-jira-arquivamento.md) |
| Escala e escopo | 3 repositórios (`onefiserv-flow-core`, `onefiserv-flow-ui`, `onefiserv-flow-framework`) + especificação de contrato externo para `fiserv-core-jira`; escopo estimado de 1 a 8 Subtasks por Story | Alinhamento Fase 2 + parecer `fiserv-architect` |

## Verificação de Governança

| Gate / padrão aplicável | Evidência antes do design | Resultado após o design | Ação necessária |
|------------------------|---------------------------|-------------------------|-----------------|
| `GR-SEC-01` (sem secrets no código) | Seletores de agentes e flags Jira usam placeholders `${ENV:default}` em [onefiserv-flow-core/src/main/resources/application.properties](onefiserv-flow-core/src/main/resources/application.properties) | Conforme | Manter UUIDs públicos de seed e flags booleanas sem credenciais |
| `GR-SEC-03` (sem PII/PCI em logs) | Serviços atuais logavam apenas `executorId`, `featureId`, `taskId`, `jiraKey` e contagens | Conforme | Proibir log de descrições, critérios, prompts ou saída bruta da IA nas novas classes |
| `GR-OPS-07` (logging estruturado) | Padrão `event.category=application event.action=...` já adotado nos serviços Jira/Requirements | Conforme | Emitir eventos estruturados para avaliação `AI-Ready`, split `SPIDR`, geração `ATOMIC-AI` e sync/export de `Sub-task` |
| `GR-OPS-01` (OpenAPI 3.0+) | Endpoints em [onefiserv-flow-core/src/main/java/br/com/sdlc/workflow/controller/RequirementController.java](onefiserv-flow-core/src/main/java/br/com/sdlc/workflow/controller/RequirementController.java) usam `@Operation`/`@ApiResponse`/`@Schema` | Conforme | Documentar todos os novos endpoints REST de Subtasks, AI-Readiness e Split SPIDR com exemplos e códigos `400/404/409/422/503` |
| `GR-OPS-03` (Resiliência em integrações externas) | `jira-requirements-push` e `jira-requirements-sync` usam Retry + CircuitBreaker; `jira` usa CircuitBreaker + timeout | Conforme | **Nunca** aplicar `@Retry` em `POST /api/jira/subtasks` (não-idempotente); usar `@CircuitBreaker(name = "jira-subtask-export")` + timeout + reconciliação prévia via `POST /api/jira/issues/search` |
| `GR-JIRA-SYNC` (ADR-013 / ADR-014) | Entidades [onefiserv-flow-core/src/main/java/br/com/sdlc/workflow/domain/GeneratedRequirementTask.java](onefiserv-flow-core/src/main/java/br/com/sdlc/workflow/domain/GeneratedRequirementTask.java#L138-L146) não usam `@PreUpdate` para preservar farol de push | Conforme | Replicar regra estrita sem `@PreUpdate` e guarda de divergência `JiraSyncRequiredException` em `GeneratedRequirementSubtask` |
| Soft Gate `AI-Ready` | Aprovação e mutação de tasks passam por `RequirementApprovalService` e `RequirementMutationGuard` | Conforme | `AI-Ready` é estritamente consultivo (nunca bloqueia `RequirementApprovalService` nem criação de branch no `GitLabController`) |
| Segurança HTML / Anti-Prompt-Injection | Formatters Jira escapam HTML e modais de IA sanitizam instruções ([onefiserv-flow-ui/src/components/requirements/RefineTaskModal.tsx](onefiserv-flow-ui/src/components/requirements/RefineTaskModal.tsx)) | Conforme | Escapar todo HTML no formatter de `Sub-task` para o Jira e sanitizar entradas do usuário nos endpoints de Split/Subtasks |

## Arquitetura da Solução

**Mudança arquitetural**: Sim — estende o domínio de Requisitos de 2 níveis (`Feature → Story/Task`) para **3 níveis (`Feature → Story/Task → Subtask ATOMIC-AI`)** com persistência relacional e histórico próprios, adiciona motor de prontidão **AI-Ready (Soft Gate)** + ação de fatiamento **SPIDR**, define novo contrato de integração externa para exportação/sincronização de `Sub-task` no `fiserv-core-jira` e passa a propagar o DAG técnico para o contexto GitLab consumido pelos agentes do `onefiserv-flow-framework`.

**Arquitetura atual**:
- Em `onefiserv-flow-core`, [onefiserv-flow-core/src/main/resources/db/migration/V81__seed_feature_and_story_v3_agents.sql](onefiserv-flow-core/src/main/resources/db/migration/V81__seed_feature_and_story_v3_agents.sql) e [onefiserv-flow-core/src/main/resources/db/migration/V85__refine_story_v3_error_api_fields_guidance.sql](onefiserv-flow-core/src/main/resources/db/migration/V85__refine_story_v3_error_api_fields_guidance.sql) decompõem `GeneratedFeature` em Stories funcionais (`GeneratedRequirementTask` com `TASK_PAYLOAD_JSON` de 11 campos). Não existe avaliação de prontidão para IA, nem sugestão estruturada de quebra de Story grande, nem entidade local de `Sub-task`.
- Na integração Jira ([onefiserv-flow-core/src/main/java/br/com/sdlc/workflow/service/jira/JiraExportService.java](onefiserv-flow-core/src/main/java/br/com/sdlc/workflow/service/jira/JiraExportService.java) e [onefiserv-flow-core/src/main/java/br/com/sdlc/workflow/service/jira/JiraIssueProxyService.java](onefiserv-flow-core/src/main/java/br/com/sdlc/workflow/service/jira/JiraIssueProxyService.java)), a plataforma cria `Feature` (`/api/jira/features`) e `Story/Task/Request/Bug` (`/api/jira/issues`). `Sub-task` só é lida na busca de hierarquia para cancelamento/reabertura recursivos ([onefiserv-flow-core/src/main/java/br/com/sdlc/workflow/service/requirements/JiraIssueCascadeResolver.java](onefiserv-flow-core/src/main/java/br/com/sdlc/workflow/service/requirements/JiraIssueCascadeResolver.java), ADR-019).
- Ao criar branch de Coding, [onefiserv-flow-core/src/main/java/br/com/sdlc/workflow/service/TaskContextCommitService.java](onefiserv-flow-core/src/main/java/br/com/sdlc/workflow/service/TaskContextCommitService.java) gera `docs/contexts/task/<FEAT>/<TASK>-task.context.md` apenas com dados funcionais da Story.
- Em `onefiserv-flow-framework`, [onefiserv-flow-framework/.github/skills/story-splitting/SKILL.md](onefiserv-flow-framework/.github/skills/story-splitting/SKILL.md) aplica apenas INVEST clássico (sprint de 3–5 dias), sem SPIDR nem critérios de janela de contexto/DAG para agentes.

**Arquitetura proposta** (validada com `fiserv-architect`):
1. **Nível 2 — Story com Soft Gate `AI-Ready` + Split Assistido `SPIDR`**:
   - Coluna `AI_READINESS_JSON` (`CLOB CHECK IS JSON`, nullable) em `AI_WORKFLOW_REQUIREMENTS_TASKS` (e `_HIST`).
   - `AiReadinessEvaluatorService` calcula deterministicamente (sem custo de tokens) o score `0..100`, selo (`READY`, `NEEDS_REFINEMENT`, `SPLIT_RECOMMENDED`), dimensões verificáveis (clareza de critérios sem termos vagos, cenários de erro/tratativas, contratos/APIs identificados quando há integração, delimitação de escopo, presença de cenários BDD, tamanho/regras) e o **Tier de Delegabilidade IA** (`AI_AUTONOMOUS`, `AI_PAIR`, `HUMAN_LED`), sugerindo qual eixo **SPIDR** (`SPIKE`, `PATHS`, `INTERFACES`, `DATA`, `RULES`) aplicar quando a Story exceder ~5 regras/escopos ou misturar múltiplas jornadas.
   - Novo fluxo sob demanda **Split Assistido SPIDR** (`StorySpidrSplitService` + agente INTERNAL cadastrado em `V88`): recebe uma Story grande, propõe 2 a 4 Stories verticais filhas da mesma Feature com prévia no frontend; se aprovado pelo usuário, cria as novas Stories e arquiva ou atualiza a Story original de forma rastreável.
2. **Nível 3 — Subtasks Técnicas em DAG (`ATOMIC-AI`) com Tabela Própria**:
   - Tabela dedicada `AI_WORKFLOW_REQUIREMENTS_SUBTASKS` (+ `AI_WORKFLOW_REQUIREMENTS_SUBTASKS_HIST`) vinculada à Story (`TASK_ROW_ID` FK para `AI_WORKFLOW_REQUIREMENTS_TASKS.ID` + `EXECUTOR_ID`, `FEATURE_ID`, `TASK_ID`, `SUBTASK_ID` no formato `SUB-001`).
   - Cada Subtask modela uma unidade atômica para execução por agente: `CATEGORY` (`CONTRACT_DATA`, `BACKEND`, `FRONTEND`, `INTEGRATION_QA`, `DOCS_OPS`), `DEPENDS_ON_JSON` (lista de `SUBTASK_ID`s validada contra ciclos por ordenação topológica de Kahn), `PARALLELIZABLE` (`Y/N`), `TARGET_REPO` (cruzado com catálogo Backstage/TechDocs da iniciativa quando disponível), `ESTIMATED_FILES` (meta recomendada: 3–8 arquivos), `VERIFICATION_ORACLE` (comando/teste objetivo que comprova conclusão), `NON_GOALS` (restrições negativas explícitas) e `AI_DELEGABILITY_TIER`.
   - Geração **sob demanda por botão explícito na Story** (`RequirementSubtaskGenerationService` + agente INTERNAL em `V88`), evitando consumo de LLM em Stories em rascunho.
3. **Exportação e Sincronização de `Sub-task` com o Jira (`fiserv-core-jira`)**:
   - Novo cliente `JiraSubtaskProxyService` apontando para contrato isolado `POST /api/jira/subtasks` (criação vinculada a `parentKey = story.jiraKey` + label determinístico de correlação `1flow-subtask:<subtaskUuidCurto>`) e reaproveitando `PUT /api/jira/issues/{jiraKey}` (atualização de conteúdo) e `PATCH /api/jira/features/{issueKey}/status` (status), protegido pela flag `knowledge.jira.subtask-export-enabled=${JIRA_SUBTASK_EXPORT_ENABLED:false}` e integrado ao bypass `[CERTIFICACAO]` (`jira.bypass.synthetic.subtask.*`).
   - Máquina de estados anti-duplicação (`EXPORT_STATUS`: `LOCAL_ONLY → PENDING_EXPORT → EXPORTED | EXPORT_UNCERTAIN`): grava `PENDING_EXPORT` em transação curta antes do POST, executa POST **sem `@Retry`** sob `@CircuitBreaker(name = "jira-subtask-export")`, e em caso de timeout/falha de rede marca `EXPORT_UNCERTAIN`; próxima tentativa reconcilia primeiro via `POST /api/jira/issues/search` nos `children` da Story-pai (pelo label de correlação ou título normalizado) antes de decidir entre vincular a chave já criada ou executar novo POST.
   - Extensão de `RequirementJiraSyncPlanService`, `RequirementJiraPushService`, `JiraRequirementSyncService`, `RequirementArchiveService` (ADR-019, com `ARCHIVE_ORIGIN IN ('DIRECT','TASK','FEATURE','TRANSFER')`) e transferência entre iniciativas (ADR-024) para operar em 3 níveis (`FEATURE → TASK → SUBTASK` na criação/reabertura; `SUBTASK → TASK → FEATURE` no cancelamento).
4. **Ponte Web → GitLab → IDE (`TaskContextCommitService` + `onefiserv-flow-framework`)**:
   - [onefiserv-flow-core/src/main/java/br/com/sdlc/workflow/service/TaskContextCommitService.java](onefiserv-flow-core/src/main/java/br/com/sdlc/workflow/service/TaskContextCommitService.java) mantém um **único arquivo por Story/branch** (`docs/contexts/task/<FEAT>/<TASK>-task.context.md`) e acrescenta as seções `## Prontidão IA (AI-Ready)` e `## Subtasks de Execução (ATOMIC-AI — DAG)` ordenadas topologicamente com flags `[P]`, repositório-alvo, oráculo de verificação, *non-goals* e chave Jira da Subtask (quando existente).
   - Em `onefiserv-flow-framework`, [onefiserv-flow-framework/.github/skills/story-splitting/SKILL.md](onefiserv-flow-framework/.github/skills/story-splitting/SKILL.md), [onefiserv-flow-framework/.github/skills/task-context-discovery/SKILL.md](onefiserv-flow-framework/.github/skills/task-context-discovery/SKILL.md) e [onefiserv-flow-framework/.github/agents/fiserv-plan.agent.md](onefiserv-flow-framework/.github/agents/fiserv-plan.agent.md) passam a incorporar **SPIDR + ATOMIC-AI** e a mapear automaticamente a seção `## Subtasks de Execução (ATOMIC-AI — DAG)` para as Fases de Implementação do plano na IDE.

| Componente / módulo | Responsabilidade | Alteração planejada | Interfaces / dependências |
|---------------------|------------------|---------------------|---------------------------|
| Migrations `V87` e `V88` (`onefiserv-flow-core`) | Criar `AI_WORKFLOW_REQUIREMENTS_SUBTASKS` (+ `_HIST`), adicionar `AI_READINESS_JSON` em `AI_WORKFLOW_REQUIREMENTS_TASKS` (+ `_HIST`) e cadastrar agentes INTERNAL de Split SPIDR e Subtasks ATOMIC-AI | novo | Oracle / Flyway / `AI_WORKFLOW_AGENTS` |
| `GeneratedRequirementSubtask` + `GeneratedRequirementSubtaskHistory` + Repositories | Persistência 3º nível sem `@PreUpdate` (GR-JIRA-SYNC), histórico de baseline e consultas por `executorId`/`taskRowId`/`jiraKey` | novo | `GeneratedRequirementTask` |
| `AiReadinessEvaluatorService` + `StorySpidrSplitService` | Cálculo determinístico do score/dimensões `AI-Ready` (0–100 + tier IA + recomendação SPIDR) e orquestração LLM de fatiamento vertical assistido | novo | `RequirementTaskPersistenceService`, `DynamicAgentService` |
| `RequirementSubtaskGenerationService` + `SubtaskDagValidator` + `RequirementSubtaskPersistenceService` | Geração sob demanda do DAG `ATOMIC-AI`, validação topológica acíclica, CRUD/reordenação local com guarda ADR-014 | novo | `DynamicAgentService`, `RequirementGenerationContextService` (TechDocs/Backstage) |
| `JiraSubtaskProxyService` + `JiraSubtaskJefoldingFormatter` / Parser | Criação `POST /api/jira/subtasks` (atrás de flag + bypass `[CERTIFICACAO]`), reconciliação anti-duplicação via `search`, formatação/parse HTML `jefolding` de Subtask | novo | `fiserv-core-jira`, `JiraIssueSearchService`, `JiraIssueProxyService` |
| Serviços de Sync/Push/Archive/Transfer Jira existentes | Estender plano unificado (`CREATE/PUSH/PULL/CONFLICT`), arquivamento em cascata 3 níveis e transferência ADR-024 para Subtasks | alterado | [onefiserv-flow-core/src/main/java/br/com/sdlc/workflow/service/requirements/RequirementJiraSyncPlanService.java](onefiserv-flow-core/src/main/java/br/com/sdlc/workflow/service/requirements/RequirementJiraSyncPlanService.java), [onefiserv-flow-core/src/main/java/br/com/sdlc/workflow/service/requirements/RequirementJiraPushService.java](onefiserv-flow-core/src/main/java/br/com/sdlc/workflow/service/requirements/RequirementJiraPushService.java) |
| `TaskContextCommitService` | Incluir `## Prontidão IA (AI-Ready)` e `## Subtasks de Execução (ATOMIC-AI — DAG)` no `task.context.md` commitado no GitLab | alterado | [onefiserv-flow-core/src/main/java/br/com/sdlc/workflow/service/TaskContextCommitService.java](onefiserv-flow-core/src/main/java/br/com/sdlc/workflow/service/TaskContextCommitService.java) |
| UI Requisitos & Coding (`onefiserv-flow-ui`) | Badge/painel consultivo `AI-Ready`, modal `SplitStorySpidrModal`, painel/DAG de Subtasks por Story, extensão do `UnifiedJiraSyncModal` para `SUBTASK` e checklist visual no Coding | novo / alterado | [onefiserv-flow-ui/src/pages/Requirements/RequirementsTable.tsx](onefiserv-flow-ui/src/pages/Requirements/RequirementsTable.tsx), [onefiserv-flow-ui/src/pages/Coding.tsx](onefiserv-flow-ui/src/pages/Coding.tsx) |
| Skills e Agentes (`onefiserv-flow-framework`) | Atualizar `story-splitting` (INVEST + SPIDR + ATOMIC-AI), `task-context-discovery` e `fiserv-plan` (consumo do DAG e critérios de raio de contexto / `[P]` / oráculo) + sincronizar cópia em `.github/` | alterado | [onefiserv-flow-framework/.github/skills/story-splitting/SKILL.md](onefiserv-flow-framework/.github/skills/story-splitting/SKILL.md), [onefiserv-flow-framework/.github/agents/fiserv-plan.agent.md](onefiserv-flow-framework/.github/agents/fiserv-plan.agent.md) |

**Fluxos e contratos**:
- **Avaliação `AI-Ready` (síncrona/automática ao salvar ou listar Story)**: `AiReadinessEvaluatorService` inspeciona `GeneratedRequirementTask` + `taskPayloadJson` e retorna/persiste `{ score, status: "READY"|"NEEDS_REFINEMENT"|"SPLIT_RECOMMENDED", aiDelegabilityTier: "AI_AUTONOMOUS"|"AI_PAIR"|"HUMAN_LED", dimensions: [...], recommendedSpidrAxis: [...], warnings: [...] }`.
- **Split Assistido SPIDR (`POST /api/requirements/{executorId}/features/{featureId}/tasks/{taskId}/spidr-split/preview` e `/apply`)**: `/preview` chama o agente INTERNAL `Story SPIDR Split V1` e devolve 2–4 Stories candidatas com `aiReadiness` pré-calculado; `/apply` persiste as Stories aprovadas e arquiva a original (`ARCHIVE_ORIGIN = 'DIRECT'`, com cascata Jira se já vinculada).
- **Decomposição em Subtasks ATOMIC-AI (`POST /api/requirements/{executorId}/features/{featureId}/tasks/{taskId}/subtasks/generate`, `GET/PUT/POST` CRUD e `archive/unarchive`)**: gera de 2 a 8 Subtasks estruturadas em DAG acíclico (`CONTRACT_DATA` → `BACKEND [P]` / `FRONTEND [P]` → `INTEGRATION_QA` / `DOCS_OPS`), validado por `SubtaskDagValidator`.
- **Exportação e Sync de `Sub-task` no Jira**:
  - Contrato downstream especificado para `fiserv-core-jira`: `POST /api/jira/subtasks` com `{ projectKey, parentKey, summary, description, priority, labels }` → `{ key }`.
  - Pré-condição: Story-pai com `jiraKey` preenchido (em lote no Sync Unificado, a Story é criada antes das suas Subtasks; isoladamente sem `jiraKey` na Story, retorna `422 Unprocessable Entity`).
  - Quando `knowledge.jira.subtask-export-enabled=false` (default inicial fora de `[CERTIFICACAO]`), o plano de sync sinaliza `SUBTASK_EXPORT_DISABLED` de forma transparente na UI sem falhar a sincronização de Features e Stories.

**Aspectos transversais**:
- **Auth/Authz**: todos os novos endpoints em `RequirementController` / `RequirementSubtaskController` respeitam `@RequiresPermission` e escopo por `executorId`/RBAC de squad já vigentes.
- **Dados sensíveis e segurança**: sanitização de HTML no formatter `JiraSubtaskJefoldingFormatter`, filtro contra *prompt injection* nas instruções livres do usuário, zero PII/PCI ou payloads brutos em logs (`GR-SEC-03`).
- **Resiliência (`GR-OPS-03`)**: instância `jira-subtask-export` apenas com `@CircuitBreaker` + timeout do `jiraRestTemplate` (sem `@Retry` em POST); leituras/buscas usam `jira-requirements-sync` e atualizações idempotentes (`PUT`/`PATCH`) usam `jira-requirements-push`.

**Compatibilidade e transição**:
- Migrations `V87` e `V88` são 100% aditivas: Stories existentes permanecem válidas com `AI_READINESS_JSON = NULL` (calculado *on-the-fly* na leitura se nulo) e zero Subtasks; nenhuma variável padrão de agente existente é alterada.
- A flag `knowledge.jira.subtask-export-enabled` nasce `false` por padrão até o endpoint `POST /api/jira/subtasks` estar publicado no `fiserv-core-jira` em CAT/Prod; iniciativas `[CERTIFICACAO]` funcionam integralmente desde o primeiro deploy via chaves sintéticas.
- Rollback de aplicação é imediato e sem perda de dados (colunas/tabelas novas são ignoradas pela versão anterior).

**Decisões e alternativas**:
- **Tabela dedicada `AI_WORKFLOW_REQUIREMENTS_SUBTASKS` vs. array em `TASK_PAYLOAD_JSON`**: escolhida tabela dedicada (parecer `fiserv-architect`) para preservar `GR-JIRA-SYNC` por linha (`UPDATED_AT` vs `JIRA_UPDATED`), busca indexada por `JIRA_KEY` e cascata de arquivamento/transferência.
- **Endpoint dedicado `POST /api/jira/subtasks` vs. reutilizar `POST /api/jira/issues`**: escolhido endpoint dedicado para não acoplar `Sub-task` (que exige `parentKey` de Story) à matriz `ALLOWED_ISSUE_TYPES` + `DEMAND_TYPES` de `Story/Task/Request/Bug` (que exige `featureLink`).
- **Único `task.context.md` enriquecido vs. múltiplos arquivos por Subtask**: mantido arquivo único por Story/branch para preservar o protocolo determinístico de [onefiserv-flow-framework/.github/skills/task-context-discovery/SKILL.md](onefiserv-flow-framework/.github/skills/task-context-discovery/SKILL.md).

### Diagrama de Arquitetura

```mermaid
flowchart TB
    subgraph UI["onefiserv-flow-ui (React 19)"]
        REQ_UI["Requirements Page\nBadge AI-Ready + Split SPIDR + DAG Subtasks"]
        SYNC_UI["UnifiedJiraSyncModal\nFEATURE -> TASK -> SUBTASK"]
        COD_UI["Coding Page\nVisão DAG + Progresso Subtasks"]
    end

    subgraph CORE["onefiserv-flow-core (Spring Boot 3.5)"]
        AIR_SVC["AiReadinessEvaluatorService\n(Soft Gate 0-100 + Tier IA)"]
        SPIDR_SVC["StorySpidrSplitService\n(Agente SPIDR V1)"]
        SUB_SVC["RequirementSubtaskGenerationService\n+ SubtaskDagValidator (Kahn)"]
        SYNC_SVC["SyncPlan / Push / ArchiveCascade\n(3 níveis + Anti-duplicação)"]
        JIRA_PROXY["JiraSubtaskProxyService\n(@CircuitBreaker jira-subtask-export)"]
        CTX_SVC["TaskContextCommitService\n(Markdown único + Seção DAG)"]
    end

    subgraph DATA["Persistência & Externos"]
        DB[("Oracle DB\nFEATURES / TASKS (+AI_READINESS_JSON)\n/ SUBTASKS (+_HIST)")]
        JIRA["fiserv-core-jira\nPOST /api/jira/subtasks\nPOST /api/jira/issues/search"]
        GITLAB["GitLab Repo\ndocs/contexts/task/<FEAT>/<TASK>-task.context.md"]
    end

    subgraph IDE["onefiserv-flow-framework (VS Code 1Flow)"]
        SKILL["story-splitting SKILL.md\n(INVEST + SPIDR + ATOMIC-AI)"]
        PLAN_AG["fiserv-plan / fiserv-implementation\nConsome DAG [P] + Oráculos"]
    end

    REQ_UI -->|"REST"| AIR_SVC & SPIDR_SVC & SUB_SVC
    SYNC_UI -->|"REST"| SYNC_SVC
    COD_UI -->|"Cria branch + contexto"| CTX_SVC
    AIR_SVC & SPIDR_SVC & SUB_SVC & SYNC_SVC --> DB
    SYNC_SVC --> JIRA_PROXY
    JIRA_PROXY -->|"POST sem Retry + Reconciliação"| JIRA
    CTX_SVC -->|"Commit contexto enriquecido"| GITLAB
    GITLAB -->|"task-context-discovery"| PLAN_AG
    SKILL --> PLAN_AG
```

**Delta arquitetural**:
- **Adicionados**: `AiReadinessEvaluatorService`, `StorySpidrSplitService`, `RequirementSubtaskGenerationService`, `SubtaskDagValidator`, `RequirementSubtaskPersistenceService`, `JiraSubtaskProxyService`, tabelas `AI_WORKFLOW_REQUIREMENTS_SUBTASKS` / `_HIST` (`V87`), seeds `V88` e modais/componentes de Split SPIDR e DAG de Subtasks na UI.
- **Alterados**: `GeneratedRequirementTask` (+ `aiReadinessJson`), `RequirementJiraSyncPlanService` / `RequirementJiraPushService` / `JiraRequirementSyncService` / `RequirementArchiveService` (3º nível), `TaskContextCommitService` (+ seções AI-Ready e DAG), `UnifiedJiraSyncModal`, `Coding.tsx`, `story-splitting/SKILL.md`, `task-context-discovery/SKILL.md` e `fiserv-plan.agent.md`.
- **Preservados**: contratos atuais de Feature/Story V3 (`V81`–`V86`), `POST /api/jira/issues` para `Story/Task/Request/Bug`, e o comportamento não-bloqueante de `RequirementApprovalService`.

## Estrutura do Projeto

```text
onefiserv-flow-core/
├── src/main/resources/
│   ├── application.properties                                          # alterado — flags subtask-export, bypass subtask, agent IDs e circuitbreaker
│   └── db/migration/
│       ├── V87__create_requirements_subtasks_and_ai_readiness.sql      # novo — tabelas SUBTASKS + _HIST e coluna AI_READINESS_JSON
│       └── V88__seed_spidr_split_and_atomic_subtask_agents.sql         # novo — agentes INTERNAL Story SPIDR Split V1 e Atomic Subtask Generation V1
├── src/main/java/br/com/sdlc/workflow/
│   ├── domain/
│   │   ├── GeneratedRequirementTask.java                               # alterado — campo aiReadinessJson
│   │   ├── GeneratedRequirementTaskHistory.java                        # alterado — snapshot aiReadinessJson
│   │   ├── GeneratedRequirementSubtask.java                            # novo — entidade 3º nível sem @PreUpdate
│   │   └── GeneratedRequirementSubtaskHistory.java                     # novo — histórico baseline Jira/auditoria
│   ├── repository/
│   │   ├── GeneratedRequirementSubtaskRepository.java                  # novo — queries por executor/task/jiraKey/status
│   │   └── GeneratedRequirementSubtaskHistoryRepository.java           # novo — baseline de sync/push
│   ├── controller/
│   │   ├── RequirementController.java                                  # alterado — inclui aiReadiness e subtasks resumidas nos DTOs de Story
│   │   └── RequirementSubtaskController.java                           # novo — endpoints REST de AI-Ready, Split SPIDR e Subtasks/Export
│   └── service/
│       ├── TaskContextCommitService.java                               # alterado — renderiza seções AI-Ready e Subtasks ATOMIC-AI no markdown
│       ├── jira/
│       │   ├── JiraBypassPolicyService.java                            # alterado — chaves sintéticas de subtask para [CERTIFICACAO]
│       │   └── JiraSubtaskProxyService.java                            # novo — POST /api/jira/subtasks + reconciliação anti-duplicação
│       └── requirements/
│           ├── AiReadinessEvaluatorService.java                        # novo — motor determinístico 0-100 + tier IA + recomendação SPIDR
│           ├── StorySpidrSplitService.java                             # novo — preview e apply de fatiamento vertical SPIDR
│           ├── SubtaskDagValidator.java                                # novo — validação topológica Kahn contra ciclos/órfãos
│           ├── RequirementSubtaskGenerationService.java                # novo — geração sob demanda do DAG ATOMIC-AI via LLM + TechDocs
│           ├── RequirementSubtaskPersistenceService.java               # novo — CRUD, reordenação DAG e guarda ADR-014
│           ├── JiraSubtaskJefoldingFormatter.java                      # novo — HTML jefolding escapado para Sub-task no Jira
│           ├── JiraSubtaskJefoldingParser.java                         # novo — parse reverso para sync Jira -> plataforma
│           ├── RequirementJiraSyncPlanService.java                     # alterado — inclui tipo SUBTASK e ordem FEATURE -> TASK -> SUBTASK
│           ├── RequirementJiraPushService.java                         # alterado — push de conteúdo de SUBTASK alterada
│           ├── JiraRequirementSyncService.java                         # alterado — check/apply de diffs em SUBTASK
│           ├── RequirementArchiveService.java                          # alterado — cascata local + Jira 3 níveis e archiveForTransfer
│           └── RequirementHistoryService.java                          # alterado — snapshots de Subtask
├── src/test/java/br/com/sdlc/workflow/...                              # novos/alterados — cobertura >= 90% em todos os serviços/controllers
└── docs/
    ├── adr/
    │   ├── ADR-025-decomposicao-atomic-ai-subtasks-e-ai-readiness.md   # novo — modelo relacional 3º nível, DAG e Soft Gate AI-Ready
    │   └── ADR-026-exportacao-resiliente-subtasks-jira-e-cascata.md    # novo — contrato fiserv-core-jira, anti-duplicação e cascata 3 níveis
    ├── ai-native-work-decomposition/README.md                          # novo — TechDocs completo da feature + contrato fiserv-core-jira
    ├── index.md                                                        # alterado — link para nova documentação e ADRs
    └── mkdocs.yml                                                      # alterado — entrada na navegação

onefiserv-flow-ui/
├── src/
│   ├── types/
│   │   └── requirements.ts                                             # alterado — tipos AiReadinessReport, RequirementSubtask, JiraSyncItem('SUBTASK')
│   ├── hooks/
│   │   └── useRequirements.ts                                          # alterado — carrega aiReadiness e subtasks por Story
│   ├── services/
│   │   └── api.ts                                                      # alterado — cliente para AI-Ready, SPIDR split e Subtasks CRUD/generate
│   ├── components/requirements/
│   │   ├── AiReadinessBadge.tsx                                        # novo — selo consultivo (score, tier IA, popover de diagnósticos)
│   │   ├── SplitStorySpidrModal.tsx                                    # novo — wizard preview/apply de quebra SPIDR em 2-4 Stories
│   │   └── StorySubtasksDagPanel.tsx                                   # novo — visualização/edição do DAG ATOMIC-AI ([P], repo, oráculo)
│   ├── pages/Requirements/
│   │   ├── RequirementsTable.tsx                                       # alterado — exibe AiReadinessBadge, contagem de Subtasks e ações
│   │   ├── UnifiedJiraSyncModal.tsx                                    # alterado — suporta itens SUBTASK e aviso quando flag desabilitada
│   │   └── JiraSyncSelectionModal.tsx                                  # alterado — hierarquia visual Feature -> Story -> Subtask
│   └── pages/
│       └── Coding.tsx                                                  # alterado — exibe DAG de Subtasks da Story selecionada e alerta consultivo AI-Ready
└── docs/
    ├── ai-native-work-decomposition/README.md                          # novo — guia de UX/fluxo na UI
    └── index.md                                                        # alterado — referência na documentação da UI

onefiserv-flow-framework/
├── .github/
│   ├── skills/
│   │   ├── story-splitting/SKILL.md                                    # alterado — adiciona SPIDR + critérios ATOMIC-AI (contexto, contrato, [P], oráculo)
│   │   └── task-context-discovery/SKILL.md                             # alterado — mapeia seções Prontidão IA e Subtasks ATOMIC-AI do task.context.md
│   └── agents/
│       └── fiserv-plan.agent.md                                        # alterado — consome DAG de Subtasks na Fase 0.5 e valida raio de impacto por fase
├── app/
│   └── tests/                                                          # alterado/novo — testes garantindo integridade do manifesto e skills atualizadas
├── docs/
│   ├── adr/0016-decomposicao-spidr-atomic-ai-no-1flow.md               # novo — decisão arquitetural no framework
│   └── agents/README.md                                                # alterado — documenta consumo do DAG ATOMIC-AI pelo fiserv-plan
├── CATALOG.md                                                          # alterado — descrição atualizada de story-splitting
└── CHANGELOG.md                                                        # alterado — registro da evolução
```

**Decisão de estrutura**: respeita estritamente a separação já praticada nos 3 repositórios — controllers e serviços de Requisitos em `br.com.sdlc.workflow.controller` / `service.requirements`, componentes modais reutilizáveis em `src/components/requirements/` na UI, e fonte canônica de skills/agentes em `onefiserv-flow-framework/.github/` (replicada para `.github/` de `onefiserv-flow-core` via CLI/sincronização para manter dogfooding consistente).
**Artefatos do plano**: persistido em `/memories/session/plan.md` e nos 3 arquivos versionados `v1` listados no cabeçalho; ADRs `ADR-025`, `ADR-026` e `0016` criados nas Fases 1 e 6.

## Controle de Complexidade

| Complexidade / desvio | Por que é necessário | Alternativa mais simples rejeitada e motivo | ADR / aprovação necessária |
|----------------------|----------------------|--------------------------------------------|----------------------------|
| Tabela dedicada `AI_WORKFLOW_REQUIREMENTS_SUBTASKS` (+ `_HIST`) | Subtasks exportadas ao Jira precisam de `JIRA_KEY`, `JIRA_UPDATED`, `EXPORT_STATUS` e `ARCHIVE_ORIGIN` independentes por linha sem invalidar o `UPDATED_AT` da Story | Embutir array em `TASK_PAYLOAD_JSON` — violaria `GR-JIRA-SYNC` (editar 1 subtask marcaria toda a Story e irmãs como pendentes) e impediria índice por `JIRA_KEY` | `ADR-025` (ratificação `fiserv-architect` obtida) |
| Máquina de estados `EXPORT_STATUS` (`PENDING_EXPORT` / `EXPORT_UNCERTAIN`) + reconciliação via `search` | `POST /api/jira/subtasks` não é idempotente; retry automático após timeout criaria `Sub-task` duplicada no Jira | `@Retry` direto no POST — risco real de duplicação de issues em produção sob latência alta do Jira Cloud | `ADR-026` + alinhamento com time do `fiserv-core-jira` |
| Escopo em 3 repositórios + contrato externo `fiserv-core-jira` | O valor completo conecta a criação/quebra na Web (`Core` + `UI`), o Jira e o consumo pelo agente na IDE (`Framework`) | Alterar só o prompt de geração de Stories — não criaria Subtasks nem propagaria o DAG para o Copilot | Fases desacopladas por contrato + feature-flag `knowledge.jira.subtask-export-enabled` |

## Fases de Implementação

### Fase 1 — Contratos Arquiteturais (ADRs) e Persistência 3º Nível no Core

**Objetivo e critérios de aceite atendidos**: formalizar as decisões arquiteturais (`ADR-025` e `ADR-026`), criar o modelo relacional de Subtasks (`V87`) e cadastrar os novos agentes INTERNAL (`V88`) mantendo compatibilidade 100% retroativa.
**Pré-requisitos**: nenhum (fase fundacional *Contract-First Seam*).

1. Redigir `docs/adr/ADR-025-decomposicao-atomic-ai-subtasks-e-ai-readiness.md` e `docs/adr/ADR-026-exportacao-resiliente-subtasks-jira-e-cascata.md` em `onefiserv-flow-core`, documentando o schema Oracle, a máquina de estados anti-duplicação e a especificação OpenAPI esperada do endpoint `POST /api/jira/subtasks` no `fiserv-core-jira`.
2. Criar a migration `V87__create_requirements_subtasks_and_ai_readiness.sql` adicionando `AI_READINESS_JSON CLOB CHECK (AI_READINESS_JSON IS JSON)` em `AI_WORKFLOW_REQUIREMENTS_TASKS` e `AI_WORKFLOW_REQUIREMENTS_TASKS_HIST`, e criando `AI_WORKFLOW_REQUIREMENTS_SUBTASKS` + `AI_WORKFLOW_REQUIREMENTS_SUBTASKS_HIST` com constraints para `CATEGORY`, `AI_DELEGABILITY_TIER`, `EXPORT_STATUS`, `ARCHIVE_ORIGIN IN ('DIRECT','TASK','FEATURE','TRANSFER')`, `DEPENDS_ON_JSON IS JSON`, FK para `AI_WORKFLOW_REQUIREMENTS_TASKS(ID)` e índices em `(EXECUTOR_ID, FEATURE_ID, TASK_ID)` e `(JIRA_KEY)`.
3. Criar a migration `V88__seed_spidr_split_and_atomic_subtask_agents.sql` (*paralelo com passo 2*) cadastrando em `AI_WORKFLOW_AGENTS` e `AI_WORKFLOW_AGENT_PROMPTS` os agentes INTERNAL `Story SPIDR Split V1` e `Atomic Subtask Generation V1`, configuráveis em [onefiserv-flow-core/src/main/resources/application.properties](onefiserv-flow-core/src/main/resources/application.properties) via `requirements.story-spidr-split.agent-id` e `requirements.subtask-generation.agent-id`.
4. Implementar `GeneratedRequirementSubtask`, `GeneratedRequirementSubtaskHistory` (ambas **sem `@PreUpdate`**, espelhando [onefiserv-flow-core/src/main/java/br/com/sdlc/workflow/domain/GeneratedRequirementTask.java](onefiserv-flow-core/src/main/java/br/com/sdlc/workflow/domain/GeneratedRequirementTask.java#L138-L146)), `GeneratedRequirementSubtaskRepository`, `GeneratedRequirementSubtaskHistoryRepository` e adicionar `aiReadinessJson` em `GeneratedRequirementTask` / `GeneratedRequirementTaskHistory` (*depende do passo 2*).

**Arquivos a modificar / criar (`onefiserv-flow-core`)**
- [onefiserv-flow-core/src/main/resources/application.properties](onefiserv-flow-core/src/main/resources/application.properties) — propriedades dos novos agentes, flag `knowledge.jira.subtask-export-enabled`, bypass sintético de subtask e instância Resilience4j `jira-subtask-export`
- [onefiserv-flow-core/src/main/java/br/com/sdlc/workflow/domain/GeneratedRequirementTask.java](onefiserv-flow-core/src/main/java/br/com/sdlc/workflow/domain/GeneratedRequirementTask.java) e [onefiserv-flow-core/src/main/java/br/com/sdlc/workflow/domain/GeneratedRequirementTaskHistory.java](onefiserv-flow-core/src/main/java/br/com/sdlc/workflow/domain/GeneratedRequirementTaskHistory.java) — campo `aiReadinessJson`
- Novos em `onefiserv-flow-core`: `V87`, `V88`, `GeneratedRequirementSubtask`, `GeneratedRequirementSubtaskHistory`, respectivos repositories e `ADR-025`/`ADR-026`

**Verificação**
- Executar `mvn test-compile` e testes unitários de domínio (`GeneratedRequirementSubtaskTest`, `GeneratedRequirementTaskTest`) validando defaults `@PrePersist`, ausência de bump indevido em `updatedAt` e mapeamento de histórico.

---

### Fase 2 — Motor `AI-Ready` (Soft Gate) e Split Assistido `SPIDR` no Core

**Objetivo e critérios de aceite atendidos**: avaliar automaticamente a prontidão para IA de cada Story (score `0..100`, diagnóstico acionável, tier de autonomia IA e eixo SPIDR sugerido) sem bloquear aprovação/Coding, e permitir fatiar uma Story grande em 2–4 Stories verticais assistidas por IA.
**Pré-requisitos**: Fase 1 concluída (*paralelo com Fase 3*).

1. Implementar `AiReadinessEvaluatorService` com regras determinísticas auditáveis sobre `GeneratedRequirementTask` + `taskPayloadJson`: (a) presença e testabilidade de `criteriosAceite` (penalizando termos vagos como "validar tela", "seguir padrão", "conforme alinhado"); (b) presença de `cenariosErroTratativas` quando há regra/validação; (c) coerência de `apisEnvolvidas` quando há integração implícita; (d) delimitação de `escopoFuncionalidades` (alerta de split quando `> 6` itens ou múltiplas personas); (e) presença de `cenariosTeste` Gherkin; (f) classificação de `aiDelegabilityTier` (`AI_AUTONOMOUS`, `AI_PAIR`, `HUMAN_LED`) e eixos `recommendedSpidrAxis`.
2. Integrar `AiReadinessEvaluatorService` em [onefiserv-flow-core/src/main/java/br/com/sdlc/workflow/service/requirements/RequirementTaskPersistenceService.java](onefiserv-flow-core/src/main/java/br/com/sdlc/workflow/service/requirements/RequirementTaskPersistenceService.java) (recalcula `aiReadinessJson` ao criar/editar/importar/refinar Story sem alterar `UPDATED_AT` quando apenas reavaliado em leitura) e expor nos DTOs de [onefiserv-flow-core/src/main/java/br/com/sdlc/workflow/controller/RequirementController.java](onefiserv-flow-core/src/main/java/br/com/sdlc/workflow/controller/RequirementController.java) (*depende do passo 1*).
3. Implementar `StorySpidrSplitService` com operações `previewSplit` (executa `Story SPIDR Split V1` com proteção de `RetryTemplate` + `@CircuitBreaker(name = "internal")` e devolve 2–4 Stories verticais com `aiReadiness` calculado) e `applySplit` (cria as novas Stories com sequência `TASK-###`, preserva vínculo com critérios da Feature e arquiva a Story original como `DIRECT`).
4. Expor endpoints OpenAPI documentados em `RequirementSubtaskController`: `POST .../tasks/{taskId}/ai-readiness/recalculate`, `POST .../tasks/{taskId}/spidr-split/preview` e `POST .../tasks/{taskId}/spidr-split/apply` (*depende dos passos 1 e 3*).

**Arquivos a modificar / criar (`onefiserv-flow-core`)**
- [onefiserv-flow-core/src/main/java/br/com/sdlc/workflow/service/requirements/RequirementTaskPersistenceService.java](onefiserv-flow-core/src/main/java/br/com/sdlc/workflow/service/requirements/RequirementTaskPersistenceService.java) — cálculo automático de `aiReadinessJson`
- [onefiserv-flow-core/src/main/java/br/com/sdlc/workflow/controller/RequirementController.java](onefiserv-flow-core/src/main/java/br/com/sdlc/workflow/controller/RequirementController.java) — inclusão de `aiReadiness` nos payloads de listagem/detalhe de Story
- Novos: `AiReadinessEvaluatorService`, `StorySpidrSplitService`, `RequirementSubtaskController` (rotas de AI-Ready e SPIDR)

**Verificação**
- Executar `mvn -Dtest=AiReadinessEvaluatorServiceTest,StorySpidrSplitServiceTest,RequirementTaskPersistenceServiceTest test` cobrindo Stories completas (`READY`), vagas (`NEEDS_REFINEMENT`), inchadas (`SPLIT_RECOMMENDED`), fallback resiliente de LLM, sanitização contra prompt injection e garantia de que `RequirementApprovalService` **não** bloqueia Stories com score baixo (Soft Gate).

---

### Fase 3 — Decomposição Sob Demanda em Subtasks (`ATOMIC-AI` DAG) e `TaskContextCommitService` no Core

**Objetivo e critérios de aceite atendidos**: gerar sob demanda o DAG de Subtasks atômicas por Story, validar ausência de ciclos, permitir edição/reordenação local e publicar o DAG no `task.context.md` do GitLab.
**Pré-requisitos**: Fase 1 concluída (*paralelo com Fase 2*).

1. Implementar `SubtaskDagValidator` usando ordenação topológica de Kahn: valida unicidade de `SUBTASK_ID` (`SUB-001..SUB-999`), existência de todas as referências em `dependsOn`, ausência de auto-dependência e ausência de ciclos ($O(V+E)$), retornando a ordem topológica determinística de execução e camadas paralelizáveis.
2. Implementar `RequirementSubtaskGenerationService`: consome a Story (`GeneratedRequirementTask`), a Feature-mãe e o contexto herdado de Discovery + TechDocs/Backstage (`RequirementGenerationContextService`), invoca o agente INTERNAL `Atomic Subtask Generation V1` e normaliza a saída (2 a 8 Subtasks cobrindo `CONTRACT_DATA` → `BACKEND` `[P]` / `FRONTEND` `[P]` → `INTEGRATION_QA` / `DOCS_OPS`, cada uma com `targetRepo`, `estimatedFiles`, `verificationOracle`, `nonGoals` e `aiDelegabilityTier`).
3. Implementar `RequirementSubtaskPersistenceService` + `RequirementHistoryService` (extensão) para listar, criar, atualizar, substituir lote gerado (preservando Subtasks já exportadas ao Jira salvo arquivamento explícito) e arquivar/desarquivar Subtask individual, aplicando a guarda de divergência Jira (ADR-014) quando `jiraKey` existir (*depende do passo 1*).
4. Evoluir [onefiserv-flow-core/src/main/java/br/com/sdlc/workflow/service/TaskContextCommitService.java](onefiserv-flow-core/src/main/java/br/com/sdlc/workflow/service/TaskContextCommitService.java) para injetar no `docs/contexts/task/<FEAT>/<TASK>-task.context.md` as seções `## Prontidão IA (AI-Ready)` e `## Subtasks de Execução (ATOMIC-AI — DAG)` (ordenadas topologicamente, omitindo Subtasks arquivadas/canceladas, mantendo compatibilidade total quando a Story tiver 0 Subtasks).
5. Expor rotas CRUD e `/subtasks/generate` em `RequirementSubtaskController` com anotações OpenAPI completas (*depende dos passos 2 e 3*).

**Arquivos a modificar / criar (`onefiserv-flow-core`)**
- [onefiserv-flow-core/src/main/java/br/com/sdlc/workflow/service/TaskContextCommitService.java](onefiserv-flow-core/src/main/java/br/com/sdlc/workflow/service/TaskContextCommitService.java) — renderização opcional das seções `AI-Ready` e `Subtasks de Execução (ATOMIC-AI — DAG)`
- [onefiserv-flow-core/src/main/java/br/com/sdlc/workflow/service/requirements/RequirementHistoryService.java](onefiserv-flow-core/src/main/java/br/com/sdlc/workflow/service/requirements/RequirementHistoryService.java) — baseline e snapshots de `GeneratedRequirementSubtaskHistory`
- Novos: `SubtaskDagValidator`, `RequirementSubtaskGenerationService`, `RequirementSubtaskPersistenceService` e rotas CRUD/geração em `RequirementSubtaskController`

**Verificação**
- Executar `mvn -Dtest=SubtaskDagValidatorTest,RequirementSubtaskGenerationServiceTest,RequirementSubtaskPersistenceServiceTest,TaskContextCommitServiceTest test` validando detecção de ciclos (`A -> B -> A`), ordenação topológica, geração com fallback e markdown gerado com e sem Subtasks.

---

### Fase 4 — Exportação, Sincronização e Cascata Jira de `Sub-task` no Core

**Objetivo e critérios de aceite atendidos**: permitir exportar Subtasks como `Sub-task` reais no Jira vinculadas à Story-pai, sincronizar alterações bidirecionais e manter consistência em arquivamento/desarquivamento/transferência.
**Pré-requisitos**: Fase 3 concluída.

1. Implementar `JiraSubtaskJefoldingFormatter` (HTML escapado com blocos `jefolding`: Objetivo Técnico, Categoria/Repositório/Raio de Impacto, Dependências DAG, Oráculo de Verificação e Non-Goals) e `JiraSubtaskJefoldingParser` (caminho reverso Jira → plataforma).
2. Estender [onefiserv-flow-core/src/main/java/br/com/sdlc/workflow/service/jira/JiraBypassPolicyService.java](onefiserv-flow-core/src/main/java/br/com/sdlc/workflow/service/jira/JiraBypassPolicyService.java) com geração de chave sintética para `Sub-task` em iniciativas `[CERTIFICACAO]` e implementar `JiraSubtaskProxyService`:
   - Valida `knowledge.jira.subtask-export-enabled` (retorna `503 SUBTASK_EXPORT_DISABLED` fora de bypass quando `false`) e exige `parentStoryJiraKey` não vazio (`422` se ausente).
   - Antes do POST, consulta `JiraIssueSearchService` na Story-pai para reconciliar filhos `Sub-task` existentes pelo label `1flow-subtask:<id>` (anti-duplicação).
   - Executa `POST /api/jira/subtasks` protegido por `@CircuitBreaker(name = "jira-subtask-export")` **sem `@Retry`**, atualizando `EXPORT_STATUS` (`PENDING_EXPORT → EXPORTED` ou `EXPORT_UNCERTAIN` em falha de transporte/5xx).
3. Estender [onefiserv-flow-core/src/main/java/br/com/sdlc/workflow/service/requirements/RequirementJiraSyncPlanService.java](onefiserv-flow-core/src/main/java/br/com/sdlc/workflow/service/requirements/RequirementJiraSyncPlanService.java), [onefiserv-flow-core/src/main/java/br/com/sdlc/workflow/service/requirements/RequirementJiraPushService.java](onefiserv-flow-core/src/main/java/br/com/sdlc/workflow/service/requirements/RequirementJiraPushService.java) e `JiraRequirementSyncService` para suportar `type = "SUBTASK"` no plano unificado (`CREATE`, `PUSH`, `PULL`, `CONFLICT`, `UP_TO_DATE`), garantindo que na criação em lote a Story-pai seja criada antes das suas Subtasks (*depende dos passos 1 e 2*).
4. Estender `RequirementArchiveService` (ADR-019) e transferência entre iniciativas (ADR-024) para cascatear arquivamento/desarquivamento local nas linhas de `GeneratedRequirementSubtask` respeitando `ARCHIVE_ORIGIN` (`DIRECT`, `TASK`, `FEATURE`, `TRANSFER`) em harmonia com `JiraIssueCascadeResolver`.

**Arquivos a modificar / criar (`onefiserv-flow-core`)**
- [onefiserv-flow-core/src/main/java/br/com/sdlc/workflow/service/jira/JiraBypassPolicyService.java](onefiserv-flow-core/src/main/java/br/com/sdlc/workflow/service/jira/JiraBypassPolicyService.java)
- [onefiserv-flow-core/src/main/java/br/com/sdlc/workflow/service/requirements/RequirementJiraSyncPlanService.java](onefiserv-flow-core/src/main/java/br/com/sdlc/workflow/service/requirements/RequirementJiraSyncPlanService.java)
- [onefiserv-flow-core/src/main/java/br/com/sdlc/workflow/service/requirements/RequirementJiraPushService.java](onefiserv-flow-core/src/main/java/br/com/sdlc/workflow/service/requirements/RequirementJiraPushService.java)
- `JiraRequirementSyncService.java` e `RequirementArchiveService.java`
- Novos: `JiraSubtaskProxyService`, `JiraSubtaskJefoldingFormatter`, `JiraSubtaskJefoldingParser`

**Verificação**
- Executar suíte JUnit/Mockito de integração Jira (`JiraSubtaskProxyServiceTest`, `RequirementJiraSyncPlanServiceTest`, `RequirementJiraPushServiceTest`, `RequirementArchiveServiceTest`) cobrindo: criação normal, bypass `[CERTIFICACAO]`, flag desligada, timeout no POST gerando `EXPORT_UNCERTAIN` e reconciliação sem duplicar no reenvio, XSS escapado no formatter e cascata 3 níveis.

---

### Fase 5 — Experiência Web em Requisitos e Coding (`onefiserv-flow-ui`)

**Objetivo e critérios de aceite atendidos**: expor de forma clara e acessível (WCAG 2.1 AA) o selo consultivo `AI-Ready`, o assistente de Split `SPIDR`, o painel de geração/edição do DAG de Subtasks por Story, a sincronização Jira de Subtasks e a visão de execução no Coding.
**Pré-requisitos**: contratos das Fases 2–4 definidos (*pode ocorrer em paralelo com a Fase 6*).

1. Atualizar contratos TypeScript em [onefiserv-flow-ui/src/types/requirements.ts](onefiserv-flow-ui/src/types/requirements.ts), [onefiserv-flow-ui/src/hooks/useRequirements.ts](onefiserv-flow-ui/src/hooks/useRequirements.ts) e cliente HTTP em [onefiserv-flow-ui/src/services/api.ts](onefiserv-flow-ui/src/services/api.ts) para `AiReadinessReport`, `SpidrSplitPreviewResponse`, `RequirementSubtask` e `type: 'FEATURE' | 'TASK' | 'SUBTASK'` no Sync Jira.
2. Criar `AiReadinessBadge.tsx` (exibe score, cor semântica, tier `Autonomous/Pair/Human-Led` e popover acessível com checklist de lacunas + atalhos para "Refinar Story" ou "Dividir Story (SPIDR)") e `SplitStorySpidrModal.tsx` (fluxo `input/eixo → loading → preview comparativo → aplicar`, reutilizando a sanitização de prompt de [onefiserv-flow-ui/src/components/requirements/RefineTaskModal.tsx](onefiserv-flow-ui/src/components/requirements/RefineTaskModal.tsx)).
3. Criar `StorySubtasksDagPanel.tsx` dentro do detalhe/modal da Story: botão explícito **"Decompor em Subtasks IA"**, visualização ordenada por ondas do DAG (destacando itens paralelizáveis `[P]`, categoria, `targetRepo`, `estimatedFiles`, `verificationOracle`, `nonGoals` e badge Jira da Subtask) e edição/adição/arquivamento individual (*depende do passo 1*).
4. Integrar em [onefiserv-flow-ui/src/pages/Requirements/RequirementsTable.tsx](onefiserv-flow-ui/src/pages/Requirements/RequirementsTable.tsx), `UnifiedJiraSyncModal.tsx` / [onefiserv-flow-ui/src/pages/Requirements/JiraSyncSelectionModal.tsx](onefiserv-flow-ui/src/pages/Requirements/JiraSyncSelectionModal.tsx) (exibindo Subtasks aninhadas sob sua Story e banner informativo caso `SUBTASK_EXPORT_DISABLED`) e em [onefiserv-flow-ui/src/pages/Coding.tsx](onefiserv-flow-ui/src/pages/Coding.tsx) (exibindo o roteiro DAG da Story selecionada e aviso consultivo se `AI-Ready` estiver em `NEEDS_REFINEMENT`/`SPLIT_RECOMMENDED`, sem bloquear criação de branch) (*depende dos passos 2 e 3*).

**Arquivos a modificar / criar (`onefiserv-flow-ui`)**
- [onefiserv-flow-ui/src/types/requirements.ts](onefiserv-flow-ui/src/types/requirements.ts), [onefiserv-flow-ui/src/hooks/useRequirements.ts](onefiserv-flow-ui/src/hooks/useRequirements.ts), [onefiserv-flow-ui/src/services/api.ts](onefiserv-flow-ui/src/services/api.ts)
- [onefiserv-flow-ui/src/pages/Requirements/RequirementsTable.tsx](onefiserv-flow-ui/src/pages/Requirements/RequirementsTable.tsx), [onefiserv-flow-ui/src/pages/Requirements/JiraSyncSelectionModal.tsx](onefiserv-flow-ui/src/pages/Requirements/JiraSyncSelectionModal.tsx), `UnifiedJiraSyncModal.tsx`, [onefiserv-flow-ui/src/pages/Coding.tsx](onefiserv-flow-ui/src/pages/Coding.tsx)
- Novos em `src/components/requirements/`: `AiReadinessBadge.tsx`, `SplitStorySpidrModal.tsx`, `StorySubtasksDagPanel.tsx` (+ respectivos `.test.tsx`)

**Verificação**
- Executar `npm run lint`, `npm run build` e `npx vitest run` (com cobertura `--coverage.reportsDirectory=/tmp/ui-cov --coverage.reporter=text` para não sobrescrever `coverage/` versionado prematuramente) validando fluxos positivos/negativos, acessibilidade por teclado/ARIA e Soft Gate não-bloqueante.

---

### Fase 6 — Evolução do Framework 1Flow (`story-splitting`, `fiserv-plan` e `task-context-discovery`)

**Objetivo e critérios de aceite atendidos**: alinhar as skills e agentes de IDE ao padrão `INVEST + SPIDR + ATOMIC-AI` para que o `fiserv-plan` aproveite nativamente o DAG de Subtasks vindo do `task.context.md` (ou aplique as mesmas regras quando planejar sem arquivo prévio).
**Pré-requisitos**: contrato de markdown da Fase 3 definido (*paralelo com Fase 5*).

1. Criar `docs/adr/0016-decomposicao-spidr-atomic-ai-no-1flow.md` em `onefiserv-flow-framework` registrando a adoção dos critérios `SPIDR` (para Stories) e `ATOMIC-AI` (para Subtasks/Fases de plano).
2. Evoluir [onefiserv-flow-framework/.github/skills/story-splitting/SKILL.md](onefiserv-flow-framework/.github/skills/story-splitting/SKILL.md) (versão `2.0.0`): preservar `INVEST` + regras PL/SQL existentes e adicionar a matriz **SPIDR**, a distinção **Vertical Story × Technical Subtask** e os 6 critérios **ATOMIC-AI** (raio de contexto 3–8 arquivos, *Contract-First Seam*, oráculo de verificação determinístico, *Non-Goals*, DAG com `[P]` e Tier de Autonomia IA).
3. Atualizar [onefiserv-flow-framework/.github/skills/task-context-discovery/SKILL.md](onefiserv-flow-framework/.github/skills/task-context-discovery/SKILL.md) e [onefiserv-flow-framework/.github/agents/fiserv-plan.agent.md](onefiserv-flow-framework/.github/agents/fiserv-plan.agent.md) (Fase 0.5 e Fase 3) para reconhecer `## Prontidão IA (AI-Ready)` e converter `## Subtasks de Execução (ATOMIC-AI — DAG)` diretamente em fases/passos ordenados topologicamente com marcação de paralelismo e oráculos de verificação (*depende do passo 2*).
4. Atualizar [onefiserv-flow-framework/CATALOG.md](onefiserv-flow-framework/CATALOG.md), [onefiserv-flow-framework/docs/agents/README.md](onefiserv-flow-framework/docs/agents/README.md) e [onefiserv-flow-framework/CHANGELOG.md](onefiserv-flow-framework/CHANGELOG.md), validar `app/manifest/assets-manifest.json` e sincronizar os arquivos `.github/` correspondentes em `onefiserv-flow-core`.

**Arquivos a modificar / criar (`onefiserv-flow-framework` + `.github` do Core)**
- [onefiserv-flow-framework/.github/skills/story-splitting/SKILL.md](onefiserv-flow-framework/.github/skills/story-splitting/SKILL.md)
- [onefiserv-flow-framework/.github/skills/task-context-discovery/SKILL.md](onefiserv-flow-framework/.github/skills/task-context-discovery/SKILL.md)
- [onefiserv-flow-framework/.github/agents/fiserv-plan.agent.md](onefiserv-flow-framework/.github/agents/fiserv-plan.agent.md)
- [onefiserv-flow-framework/CATALOG.md](onefiserv-flow-framework/CATALOG.md), [onefiserv-flow-framework/CHANGELOG.md](onefiserv-flow-framework/CHANGELOG.md), [onefiserv-flow-framework/docs/agents/README.md](onefiserv-flow-framework/docs/agents/README.md) e novo `docs/adr/0016-decomposicao-spidr-atomic-ai-no-1flow.md`

**Verificação**
- Executar `npm run build && npm test` em `onefiserv-flow-framework/app` garantindo 100% dos gates de manifesto, presets e referências cruzadas verdes.

---

### Fase Final — Validação DoD ⚠️ OBRIGATÓRIA

1. Atualizar TechDocs (`docs/ai-native-work-decomposition/README.md`, [onefiserv-flow-core/docs/index.md](onefiserv-flow-core/docs/index.md), [onefiserv-flow-core/mkdocs.yml](onefiserv-flow-core/mkdocs.yml) e [onefiserv-flow-ui/docs/index.md](onefiserv-flow-ui/docs/index.md)) e invocar **obrigatoriamente** em cada repositório alterado:
   ```text
   @fiserv-dod Valide o DoD desta tarefa: Decomposição AI-Native de Features, Stories e Subtasks
   ```
   Ou usar o botão **✅ Validate DoD** no agente `fiserv-plan`.
2. Aguardar decisão **APROVADO ✅** — sem aprovação, a tarefa não está concluída.
3. Se **BLOQUEADO ❌**: corrigir os itens apontados e re-invocar `@fiserv-dod`.

---

## Rastreabilidade e Estratégia de Testes

| Requisito / critério de aceite | Fase / arquivos | Nível e cenário de teste | Comando / evidência esperada |
|-------------------------------|----------------|-------------------------|-----------------------------|
| **R1 — Soft Gate `AI-Ready`** (score, diagnósticos, tier IA e recomendação SPIDR sem bloquear aprovação/Coding) | Fases 2 e 5 (`AiReadinessEvaluatorService`, `AiReadinessBadge`, `Coding.tsx`) | Unitário (Java + Vitest): cálculo determinístico, detecção de termos vagos, Story aprovável mesmo com score `< 70` | `mvn -Dtest=AiReadinessEvaluatorServiceTest test` e `npx vitest run AiReadinessBadge` — cobertura ≥ 90% |
| **R2 — Split Assistido `SPIDR`** (dividir Story grande em 2–4 Stories verticais rastreáveis) | Fases 2 e 5 (`StorySpidrSplitService`, `SplitStorySpidrModal`) | Unitário + Controller MockMvc + RTL: preview, apply, deduplicação de `TASK-###`, arquivamento da original, anti-prompt-injection | `mvn -Dtest=StorySpidrSplitServiceTest test` e `npx vitest run SplitStorySpidrModal` — cobertura ≥ 90% |
| **R3 — Decomposição Sob Demanda em Subtasks (`ATOMIC-AI` DAG)** | Fases 1, 3 e 5 (`SubtaskDagValidator`, `RequirementSubtaskGenerationService`, `StorySubtasksDagPanel`) | Unitário: validação Kahn (rejeição `400` em ciclos/referências inválidas), ordenação topológica, CRUD sem `@PreUpdate` | `mvn -Dtest=SubtaskDagValidatorTest,RequirementSubtask*Test test` e `npx vitest run StorySubtasksDagPanel` |
| **R4 — Exportação, Sync e Cascata Jira de `Sub-task` sem duplicação** | Fase 4 e 5 (`JiraSubtaskProxyService`, `RequirementJiraSyncPlanService`, `RequirementArchiveService`, `UnifiedJiraSyncModal`) | Unitário/Integração MockRestServiceServer: POST sem retry, `EXPORT_UNCERTAIN` + reconciliação via `search`, bypass `[CERTIFICACAO]`, flag desligada, cascata 3 níveis e transferência ADR-024 | `mvn -Dtest=JiraSubtaskProxyServiceTest,RequirementJiraSyncPlanServiceTest,RequirementArchiveServiceTest test` |
| **R5 — Propagação `task.context.md` e Consumo pelo Framework 1Flow** | Fases 3 e 6 (`TaskContextCommitService`, `story-splitting`, `fiserv-plan`) | Unitário Java (geração Markdown com/sem DAG) + Vitest CLI/manifesto do Framework | `mvn -Dtest=TaskContextCommitServiceTest test` e `npm test` em `onefiserv-flow-framework/app` |

---

## Definition of Done (DoD)

| # | Critério | Aplicável? | Como verificar |
|---|----------|------------|----------------|
| 1 | Cobertura ≥ 90% | ✅ Sim | Core: `mvn test jacoco:report`; UI: `npm run test:ci`; Framework: `npm test` — cobertura ≥ 90% nos arquivos novos/alterados |
| 2 | Segurança | ✅ sempre | `@fiserv-security` — `GR-SEC-01..07`, escape XSS no formatter HTML Jira, filtro de prompt injection e RBAC por `executorId` |
| 3 | Resiliência | ✅ Sim | `@fiserv-architect` — `@CircuitBreaker` sem `@Retry` em POST não-idempotente, reconciliação pré-criação e fallbacks LLM |
| 4 | OpenAPI | ✅ Sim | `@Operation`/`@ApiResponse`/`@Schema` em `RequirementSubtaskController` e DTOs atualizados em `RequirementController` |
| 5 | Code Review | ✅ sempre | `@fiserv-reviewer` — zero findings `[BLOCKING]` nas 6 dimensões corporativas e acessibilidade WCAG 2.1 AA na UI |
| 6 | TechDocs | ✅ sempre | `@fiserv-techdocs` — `docs/ai-native-work-decomposition/README.md`, ADRs, `docs/index.md` e `mkdocs.yml` atualizados |

> ⚠️ **Gate obrigatório**: ao concluir todas as fases, execute a **Fase Final — Validação DoD** acima ou use o botão **✅ Validate DoD**.
> A tarefa **NÃO está concluída** sem aprovação **APROVADO ✅** do `fiserv-dod`.

---

## TechDocs

**Feature slug**: `ai-native-work-decomposition`
**O que documentar**:
- Modelo de 3 níveis (`Feature → Story INVEST/SPIDR → Subtask ATOMIC-AI`) e critérios de cálculo do score `AI-Ready`
- Novos endpoints REST de `AI-Ready`, Split `SPIDR`, Subtasks e sincronização Jira
- Contrato downstream esperado do `fiserv-core-jira` (`POST /api/jira/subtasks`), variáveis de ambiente (`JIRA_SUBTASK_EXPORT_ENABLED`, UUIDs dos agentes) e máquina de estados `EXPORT_STATUS`
- Formato das novas seções em `docs/contexts/task/<FEAT>/<TASK>-task.context.md` e como o `fiserv-plan` as consome

**Arquivo principal**: `docs/ai-native-work-decomposition/README.md` (em `onefiserv-flow-core` e `onefiserv-flow-ui`)
**Atualizar também**: [onefiserv-flow-core/docs/index.md](onefiserv-flow-core/docs/index.md), [onefiserv-flow-core/mkdocs.yml](onefiserv-flow-core/mkdocs.yml), [onefiserv-flow-ui/docs/index.md](onefiserv-flow-ui/docs/index.md) e [onefiserv-flow-framework/docs/agents/README.md](onefiserv-flow-framework/docs/agents/README.md)

> Após a implementação: **📄 Generate TechDocs** (botão acima)

---

## Riscos e Guardrails

| Item | Detalhe |
|------|---------|
| Guardrails aplicáveis | `GR-SEC-01`, `GR-SEC-03`, `GR-OPS-01`, `GR-OPS-03`, `GR-OPS-07`, `GR-JIRA-SYNC` (ADR-013/014) |
| ADR necessário | Sim — `ADR-025` e `ADR-026` (`onefiserv-flow-core/docs/adr/`) e `0016` (`onefiserv-flow-framework/docs/adr/`) |
| Escalação | `fiserv-architect` (parecer já incorporado neste plano) + alinhamento de contrato com o time mantenedor do `fiserv-core-jira` antes de ligar `JIRA_SUBTASK_EXPORT_ENABLED=true` em produção |
| SLO impact | **Médio** — geração de Subtasks e Split SPIDR são sob demanda (sem impacto no carregamento padrão); cascata síncrona de arquivamento em 3 níveis pode aumentar latência quando uma Feature tiver dezenas de Subtasks no Jira (mitigado por busca em lote em `POST /api/jira/issues/search`) |

---

## Fluxo SDLC desta Tarefa

```text
fiserv-plan (este plano)
  ↓ ▶ Start Implementation
fiserv-implementation (implementação SDLC em Core, UI e Framework)
  ↓ 🔒 Security Pre-flight  [risco 🟠 Alto]
fiserv-security
  ↓ ✅ Validate DoD
fiserv-dod  →  fiserv-tester → fiserv-security → fiserv-architect → fiserv-reviewer → fiserv-techdocs
  ↓ 🚀 Release Check
fiserv-release
```

---

## Decisões e Escopo

- **Incluído**:
  - Avaliação automática e consultiva **AI-Ready (Soft Gate)** para Stories + ação sob demanda de **Split Assistido SPIDR**.
  - Modelo relacional de 3º nível (`AI_WORKFLOW_REQUIREMENTS_SUBTASKS` + `_HIST`), geração sob demanda do **DAG ATOMIC-AI**, validação topológica acíclica e UI completa em Requisitos e Coding.
  - Exportação, push, sync, cascata de arquivamento e transferência de `Sub-task` para o Jira via `fiserv-core-jira` (com feature-flag, anti-duplicação sem `@Retry` em POST e suporte imediato a `[CERTIFICACAO]`).
  - Propagação do DAG no `TaskContextCommitService` e evolução de `story-splitting`, `task-context-discovery` e `fiserv-plan` no `onefiserv-flow-framework`.
- **Excluído deliberadamente**:
  - Alteração direta do código-fonte do repositório externo `fiserv-core-jira` (fora deste workspace — coberto via especificação formal de contrato no `ADR-026` e feature-flag segura).
  - Importação avulsa de `Sub-task` legadas na aba "Importar do Jira" (mantida a decisão do [onefiserv-flow-core/docs/adr/ADR-022-importacao-requisitos-jira.md](onefiserv-flow-core/docs/adr/ADR-022-importacao-requisitos-jira.md) de importar até o nível Story/Task e tratar `Sub-task` como decomposição de execução).
  - Bloqueio rígido (*Hard Gate*) na aprovação de Story ou criação de branch por score `AI-Ready` baixo (alinhado com o usuário como *Soft Gate* consultivo).
- **Suposições**:
  - Os novos agentes INTERNAL (`Story SPIDR Split V1` e `Atomic Subtask Generation V1`) usarão o mesmo provedor/modelo padrão já configurado para os agentes V3 (`gpt-4`, `temperature = 0.2`), podendo ser ajustados na tela administrativa de Prompts sem novo deploy.

_ai generated by fiserv-plan v2.0.17_
