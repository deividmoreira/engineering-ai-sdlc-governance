# Changelog

Formato baseado em [Keep a Changelog](https://keepachangelog.com/pt-BR/1.1.0/).

## Unreleased

### Adicionado
- `.github/skills/business-rules-extraction/SKILL.md` — taxonomia de regra de negócio, criticidade, heurísticas determinísticas de extração por stack, cartão de regra em duas camadas (linguagem de negócio + rastreabilidade `arquivo:linha`), formato de página de jornada/catálogo único, métrica de cobertura e regras de segurança. Consumida por `fiserv-context-discovery`, `fiserv-context-auditor` e `fiserv-techdocs`. Ver [ADR-0012](docs/adr/0012-regras-de-negocio-por-jornada.md)
- `docs/adr/0012-regras-de-negocio-por-jornada.md` — decisão de detalhar regras de negócio por jornada (uma página por jornada + catálogo único), em duas camadas, evolução da ADR-0011
- `scripts/test-validate-engineering-context.sh` — teste de regressão de `scripts/validate-engineering-context.sh` com 8 cenários sintéticos (formato antigo sem `journeys/`, formato novo válido, e as falhas C1/C2/C3/unicidade/V8)
- `app/src/utils/corporateTlsTransport.ts` — módulo corporativo reutilizável (não exclusivo do Jira): CA raiz Fiserv embutida (`FISERV_CORPORATE_ROOT_CAS`), `buildCorporateTrustStore()` (combina CAs públicas + CA corporativa + `NODE_EXTRA_CA_CERTS` + store do SO quando disponível) e `createCorporateTransport()` (transporte `node:https`/`node:http` genérico GET/POST). Qualquer client HTTP novo do CLI deve usar este módulo em vez de reimplementar confiança TLS. `app/src/update/registryClient.ts` já o consome: se o `fetch` global falhar por confiança TLS (`isTlsTrustError`), tenta novamente uma vez com o transporte corporativo antes do fallback `npm view`
- `.github/hooks/pre-tool-use-guard-dispatcher.sh` + `.github/hooks/pre-tool-use-guard-dispatcher.json` — dispatcher único de `PreToolUse` que consolida os 7 guards consultivos de edição de arquivo (api-docs, code-review, coverage, governance, lint, logging, resilience). Corrige achado reportado por múltiplos usuários: cada guard registrava seu próprio `PreToolUse` de forma independente, e uma única edição de arquivo disparava até 7 processos `check-file-edit.sh` simultâneos no host do editor (percebido como "loop abrindo várias janelas"). O dispatcher roda as checagens no mesmo processo, descobrindo dinamicamente `.github/hooks/*/check-file-edit.sh` presentes no repositório alvo; cada guard mantém seu próprio `SKIP_<NOME>_GUARD` e comportamento inalterado. `instructions-guard` fica fora da consolidação (emite decisão de bloqueio via JSON, não um banner consultivo)
- `app/src/jira/config.ts` — `ONEFISERV_AI_FLOW_JIRA_BASE_URL` passa a ser **opcional**: se não definida, usa `JIRA_DEFAULT_BASE_URL` (ambiente CAT `appdeveng-cat-app.apps.hbosxpftsm0001.fiserv.one`), válido para qualquer ambiente de uso do CLI. A variável de ambiente, quando definida, sempre sobrescreve o padrão. Toda execução que usar o padrão emite aviso explícito em `warnings` (texto e JSON), nunca de forma silenciosa. Ver [ADR-0008](docs/adr/0008-url-padrao-fiserv-core-jira.md)
- `app/src/jira/htmlToText.ts` — conversor HTML→texto zero-dependency aplicado a `summary`/`description` de `jira issue`; corrige achado real (ambiente de produção do `fiserv-core-jira` retorna `description` renderizado em HTML, ex. `<p dir="auto">...</p>`) onde o texto cru vazava para stdout/JSON/cache. Heurística conservadora evita falso positivo em texto simples com `<`/`>` soltos
- `app/src/jira/` — flags `--refresh` (força consulta de rede ignorando cache fresco) e `--max-age <segundos>` (sobrescreve o TTL padrão) em `jira issue`; cache local passa a **suprimir a chamada de rede** quando fresco (TTL padrão 15 min), com teto de 24h para o fallback de contingência e limpeza automática de entradas expiradas/excedentes (máx. 200). Envelope de resposta ganha `ageSeconds` e `revalidated`. Ver [ADR-0007](docs/adr/0007-frescor-cache-jira-sob-demanda.md)
- `app/src/jira/` — comando `1flow-sdlc jira issue <jira-id>` no CLI: consulta somente a issue informada (task ou feature) no `fiserv-core-jira` via `POST /api/jira/issues/search`, sem hierarquia/pais/filhos. Alimenta o fluxo `fiserv-plan -> fiserv-implementation -> fiserv-dod` sem exigir o arquivo de contexto de task versionado em `docs/contexts/task/`. Inclui timeout/retry limitado (transporte/429/502/503/504), circuit breaker persistente por serviço e cache local não versionado (`~/.onefiserv-ai-flow/jira-cache/`). Ver [ADR-0006](docs/adr/0006-contexto-jira-sob-demanda-no-cli.md)
- `app/manifest/assets-manifest.json` — campo opcional `dependencies` (`Record<string, string[]>`) para fechamento transitivo de assets na resolução de presets/includes; ciclo de dependências e exclusão conflitante agora são erro explícito em vez de instalação incompleta silenciosa. Ver [ADR-0005](docs/adr/0005-dependencias-transitivas-presets.md)
- `.github/templates/checkpoint/task-checkpoint.template.md` — template de checkpoint durável por task (`docs/contexts/task/<FEATURE-KEY>/<TASK-KEY>-checkpoint.md`), consumido por `fiserv-plan`/`fiserv-implementation`/`fiserv-dod`. Ver [ADR-0004](docs/adr/0004-checkpoint-durvel-e-cache-multiroot.md)

### Corrigido
- `.github/agents/fiserv-techdocs.agent.md` — frontmatter YAML inválido (aspas duplas não escapadas dentro de `description`) truncava a descrição do agente no seletor; `templates/techdocs/README.md` — link para "Regras críticas" usava âncora com acento, que o mkdocs não gera
- `app/src/jira/client.ts` — `jira issue` falhava com `[unavailable] ... fetch failed` depois que o OpenShift do `fiserv-core-jira` passou a usar certificado da PKI interna (First Data Root CA), desconhecida pelo bundle de CAs do Node.js. O client agora usa o transporte corporativo compartilhado (`app/src/utils/corporateTlsTransport.ts`), com trust store = CAs públicas + CA corporativa embutida + `NODE_EXTRA_CA_CERTS` + store do SO quando disponível. Nenhuma configuração é exigida do desenvolvedor, e a validação TLS continua sempre ativa. Falhas de transporte passam a exibir o código real (ex.: `UNABLE_TO_GET_ISSUER_CERT_LOCALLY`) em vez de só `fetch failed`
- `app/src/jira/client.ts` — resposta `HTTP 400` do `fiserv-core-jira` para uma issue inexistente agora é classificada como `[not_found]` (era `[unavailable]`, sugerindo indisponibilidade transiente). Achado confirmado contra ambiente real: o Jira upstream rejeita a JQL com 400 em vez de devolver array vazio quando a chave não existe

### Alterado
- `.github/agents/fiserv-context-discovery.agent.md` — Fase 4 reescrita como "Jornadas e regras de negócio" (7 passos: inventário de gatilhos, rastreio por jornada, cartões RN em duas camadas, variações/estados, catálogo, cobertura, índices), novos parâmetros `Foco` (`completo`/`regras`) e `Jornadas`, meta de 40% de perguntas de referência no nível de regra
- `.github/agents/fiserv-context-auditor.agent.md` — nova verificação V10 (completude, fidelidade, dupla camada, consistência de regras de negócio), aplicável apenas quando `docs/context/journeys/` existir; novos critérios de aprovação "RN fiéis" e "Cobertura de casos de uso"; modo PR passa a verificar atualização do cartão RN quando um caso de uso/validação muda
- `.github/agents/fiserv-techdocs.agent.md`, `templates/techdocs/README.md` — nova seção "Regras de negócio" nas docs de feature (cartão RN, sem criar IDs novos quando há contexto de APM); publicação da navegação "Jornadas" como grupo hierárquico no `mkdocs.yml` (índice + uma subentrada `JRN-NNN — título` por página de jornada, em ordem crescente; catálogo de regras como entrada irmã) e bloco "Como ler as regras de negócio" em `docs/index.md`; o handoff "Publish TechDocs" do `fiserv-context-discovery` repassa essa regra
- `.github/skills/engineering-context/SKILL.md` — frontmatter ganha `journey_id`/`rule_ids` e o `type: business-rules`; regra de posse única de `RN-NNN` na jornada primária; validador documentado com as checagens C1–C5
- `.github/templates/engineering-context/README.md` — `journeys.md`/`domains/*.md` viram índices; novos templates `docs/context/journeys/JRN-{NNN}-{slug}.md` e `docs/context/business-rules.md`; `_progress.md` ganha matriz jornada × Component; `golden-questions.md` exige mix de perguntas no nível de regra
- `scripts/validate-engineering-context.sh` — checagens C1 (cartão de regra completo), C2 (referência/catálogo sem pendência), C3 (`journey_id` coerente com o H1), C4 (jornada listada no índice/nav) e C5 (aviso de `[C]` com uma só fonte), aplicadas apenas quando `docs/context/journeys/` existir; padrão de definição de ID ampliado para H1/H2
- `app/manifest/assets-manifest.json` — `dependencies` ganha `agents/fiserv-techdocs.agent.md` → `skills/business-rules-extraction` (fechamento transitivo, ADR-0005)
- `.github/skills/task-context-discovery/SKILL.md` — nova seção "Política de frescor por etapa" e bloco de metadados de sessão (`/memories/session/jira-context.md`, apenas chave/hash/origem, nunca conteúdo da issue)
- `.github/agents/fiserv-plan.agent.md`, `fiserv-implementation.agent.md`, `fiserv-dod.agent.md` — passam a consultar `1flow-sdlc jira issue <chave> --refresh --json` no início de cada etapa, aceitando cache fresco (sem `--refresh`) em chamadas subsequentes dentro da mesma etapa
- `.github/skills/task-context-discovery/SKILL.md` — nova seção "Precedência com contexto Jira sob demanda" descrevendo a ordem entre chave Jira explícita, contexto de arquivo versionado e fallback legado
- `app/` — CLI: comando `check` fundido ao `doctor`. `doctor` agora valida pre-requisitos de ambiente (Node.js >= 18, pasta alvo gravavel, manifesto legivel), integridade dos assets `.github` e compara a versao instalada com a mais recente publicada no registry (`installedVersion`/`latestVersion`/`updateAvailable` no relatorio, fail-open e respeitando `ONEFISERV_AI_FLOW_NO_UPDATE_CHECK=1`)
- `app/` — CLI: painel "Assets" do `doctor` agora tambem conta (recursivamente, sem validar frontmatter) `hooks` (`.github/hooks`), `instructions` (`.github/instructions`) e `templates` (`templates/` na raiz do repo alvo, fora de `.github`). Os 3 campos sao sempre "ok" e nao influenciam o status geral do comando
- `app/docs/Install-doc.md` — nova seção "Dependencias entre assets" documentando o campo `dependencies` e o comportamento de fechamento transitivo
- `.github/skills/task-context-discovery/SKILL.md` — cache de sessão (`/memories/session/task-context.md`) passa a incluir `repo`/`worktree`/`head_sha`/`checkpoint` na chave de revalidação; campo renomeado `status` → `discovery_status`; nova seção "Checkpoint Durável por Task"
- `.github/agents/fiserv-plan.agent.md`, `fiserv-implementation.agent.md`, `fiserv-dod.agent.md` — criam/atualizam o checkpoint durável nas fases de aprovação de plano, implementação e decisão de DoD

### Removido
- `app/` — comando `check` do CLI (funcionalidade incorporada ao `doctor`, ver acima)

### Corrigido
- `app/` — dependência transitiva de testes atualizada para remover a vulnerabilidade do tinypool e alinhar o pacote com a linha segura do vitest
- `app/` — CLI instalador (`engineering-ai-sdlc-governance-installer`) agora funciona corretamente quando instalado via npm/Nexus. Problema: `__dirname` não estava disponível em CommonJS. Solução: adicionar `"type": "commonjs"` ao package.json e declarar `__dirname`/`__filename` no TypeScript. Lógica de busca de `.github` melhorada para procurar em múltiplos locais.
- `app/` — pacote npm do instalador agora inclui os assets de `.github` no tarball publicado. Problema: a publicação ocorria a partir de `app/`, mas os assets ficavam fora dessa pasta e não eram empacotados. Solução: scripts `prepack`/`postpack` para preparar e limpar `app/.github` durante `npm pack`/`npm publish`.

## 0.6.0

### Adicionado
- `.github/instructions/observability.md` — 3 novas seções: **Splunk — Formato e boas práticas** (source type, campos CIM, JSON single-line, taxonomia de eventos, anti-patterns), **Dynatrace — Integração e context propagation** (OneAgent auto-instrumentation, campos dt.trace_id/dt.span_id, context por stack, métricas, anti-patterns), **Correlação Splunk ↔ Dynatrace** (mapeamento cross-platform, exemplos SPL e DQL)
- `.github/instructions/guardrails.md` — novo guardrail **GR-OPS-07: Logging padronizado Splunk/Dynatrace** — JSON single-line com campos Splunk CIM + Dynatrace context propagation obrigatório
- `.github/instructions/quality-gates.md` — nova seção **Logging e Observabilidade** com 9 quality gates (JSON estruturado, campos Splunk CIM, Dynatrace context, zero console.log/System.out/print, Dynatrace RUM frontend)
- `.github/skills/structured-logging-.github/instructions/` — skill completo de validação de logging por stack (Java, Node.js, Python, Angular, React, Flutter) com checklists backend/frontend, exemplos bom/ruim e referências cruzadas
- `.github/hooks/logging-guard.json` — workspace hook com 2 PreToolUse (config de logging + código com console.log/print) e SessionStart que injeta política Splunk/Dynatrace
- `ci-hooks/logging-standards-check.sh` — CI hook que detecta System.out.println (Java), console.log (TS/JS), print() (Python), print/debugPrint (Dart) e verifica configuração de logger JSON

### Alterado
- `ci-hooks/pre-pr-check.sh` — fluxo expandido de 8 para 9 etapas com execução bloqueante de `logging-standards-check.sh` antes da validação OpenAPI
- `ci-hooks/readme.md` — inventário, fluxo e exemplo GitLab CI atualizados para incluir o gate de logging Splunk/Dynatrace
- `.github/instructions/java.instructions.md` — seção Logging expandida: MDC obrigatório (traceId, dt.trace_id, service, environment), JSON single-line Splunk, sanitização anti-Log Forging, taxonomia de eventos
- `.github/instructions/springboot.instructions.md` — nova subseção **Logging — Splunk/Dynatrace**: logback-spring.xml com Splunk CIM, Micrometer Dynatrace registry, W3C propagation, MDC filter dt.trace_id
- `.github/instructions/quarkus.instructions.md` — nova subseção **Logging — Splunk/Dynatrace**: quarkus-logging-json, additional-field Splunk CIM, OpenTelemetry Dynatrace exporter
- `.github/instructions/nodejs.instructions.md` — seção Logging expandida + nova subseção **Splunk/Dynatrace**: Pino com campos Splunk CIM, AsyncLocalStorage, middleware trace context, @dynatrace/oneagent-sdk
- `.github/instructions/python.instructions.md` — seção Logging expandida + nova subseção **Splunk/Dynatrace**: structlog com processors Splunk CIM, contextvars, FastAPI middleware, OpenTelemetry Dynatrace exporter
- `.github/instructions/angular.instructions.md` — nova seção **Logging e Monitoramento**: LoggingService centralizado, HttpInterceptor com tracing, ErrorHandler global, Dynatrace RUM (@dynatrace/dtrum-api-types)
- `.github/instructions/react.instructions.md` — nova seção **Logging e Monitoramento**: logger utility, Error Boundary com logging, hooks useLogger/useErrorTracking/usePerformanceMark, Dynatrace RUM, web-vitals
- `.github/instructions/flutter.instructions.md` — nova seção **Logging e Monitoramento**: AppLogger centralizado, error handling global (FlutterError.onError, PlatformDispatcher, runZonedGuarded), Dynatrace Mobile Agent (dynatrace_flutter_plugin)
- `.github/skills/logging-sensitive-data-check/SKILL.md` — adicionadas referências cruzadas para GR-OPS-07, observability.md seções Splunk/Dynatrace e skill structured-logging-standards

## 0.5.3

### Adicionado
- `.github/hooks/coverage-guard.json` — workspace hook que alerta ao editar código-fonte sem considerar cobertura ≥ 90% (GR-QUA-01); injeta política de coverage na sessão
- `.github/hooks/lint-guard.json` — workspace hook que alerta ao editar código para garantir 0 violações de lint; injeta padrões de lint por stack na sessão
- `.github/hooks/api-docs-guard.json` — workspace hook que alerta ao editar controllers/routes/specs para manter OpenAPI 3.0+ atualizada; injeta política contract-first na sessão
- `.github/hooks/resilience-guard.json` — workspace hook que alerta ao editar código de integração (clients, gateways, adapters) para garantir timeout, retry, circuit breaker, fallback e bulkhead
- `.github/hooks/code-review-guard.json` — workspace hook que injeta as 6 dimensões de code review (design, segurança, testes, performance, legibilidade, operabilidade) e critérios de blocking

### Alterado
- `.github/hooks/governance-guard.json` — expandido filePathPattern para proteger também arquivos `.json` em `.github/hooks/` (além de `.md`)
- `CATALOG.md` — adicionados 5 novos workspace hooks na seção Workspace Hooks

## 0.5.2

### Alterado
- Conteúdo canônico movido de `.github/repository/` para a raiz do repositório: `governance/`, `.github/instructions/`, `scripts/`, `templates/`, `CATALOG.md`, `CHANGELOG.md`, `OWNERS.md`, `README.md` e `VERSION`
- Diretório de hooks de automação renomeado de `hooks/` para `ci-hooks/` para separar claramente scripts de CI/CD dos hooks nativos do workspace em `.github/hooks/`
- Referências internas atualizadas para o novo padrão: raiz para conteúdo canônico, `.github/` para assets ativos de runtime e `ci-hooks/` para validações automatizadas

## 0.5.1

### Adicionado
- `.github/agents/task-reviewer.agent.md` — agent orquestrador de Definition of Done: sequência tester→security→architect(condicional)→reviewer, emite Relatório DoD com decisão APROVADO/BLOQUEADO
- `.github/instructions/task-definition-of-done.instructions.md` — instrução passiva com `applyTo: **/*.java, **/*.ts, **/*.py, **/*.dart`; 5 critérios DoD com checklist para PR

### Alterado
- `ci-hooks/pre-pr-check.sh` — expandido de 5 para 8 steps: adicionados [6/8] coverage-gate.sh, [7/8] openapi-validate.sh (condicional), [8/8] ai-tool-check.sh
- `.github/instructions/springboot.instructions.md` — adicionado `applyTo: **/*.java, **/pom.xml, **/application.yml, **/application*.properties`
- `.github/instructions/java.instructions.md` — adicionado `applyTo: **/*.java`
- `.github/instructions/testing.instructions.md` — adicionado `applyTo` para arquivos de teste por stack (Java/TS/Python/Dart)
- `.github/instructions/code-review.instructions.md` — adicionado `applyTo: "**"` para auto-injeção universal

## 0.5.0

### Adicionado
- `governance/ai-governance.md` — política mestre de IA: princípios, catálogo de ferramentas aprovadas, níveis de criticidade (L1/L2/L3), data residency, anti-complacência
- `governance/metrics-framework.md` — catálogo completo de métricas: DORA 5, qualidade, uso de IA, processo, frontend, governança, segurança
- `governance/dora-baselines.md` — definições DORA adaptadas ao contexto Fiserv com coleta via GitLab API
- `.github/instructions/ai-usage-policy.md` — regras técnicas por stack (Java/TS/Python/Flutter), checklist L2, template de PR, config VS Code
- `.github/skills/ai-assisted-development/SKILL.md` — skill de desenvolvimento assistido por IA com anti-padrões por stack
- `ci-hooks/ai-tool-check.sh` — hook de verificação de ferramentas de IA aprovadas (extensões, npm deps, config dirs)
- `ci-hooks/collect-metrics.sh` — hook de coleta de métricas DORA via GitLab API (Deployment Frequency, Lead Time, CFR)

### Alterado
- `.github/instructions/guardrails.md` — adicionado domínio IA (GR-AI-01 a GR-AI-04) e linhas no resumo de enforcement
- `governance/adoption-metrics.md` — adicionadas seções de métricas DORA, uso de IA e frontend/DS; ferramentas de coleta atualizadas
- `governance/agent-lifecycle.md` — adicionado design-system agent à tabela de owners
- `CATALOG.md` — registro de 10 novos assets (fase 1)
- `.github/instructions/slo-governance.md` — política de SLO: SLIs obrigatórios, error budget, alertas de burn rate, process
- `.github/instructions/supply-chain-security.md` — SBOM obrigatório, CVE policy, licenças, registros privados, integridade
- `.github/skills/slo-design/SKILL.md` — skill de design de SLOs (derivar SLIs, metas, error budget, alertas)
- `.github/skills/sbom-generator/SKILL.md` — skill de geração de SBOM por stack (Maven/npm/pip/Flutter)
- `ci-hooks/slo-definition-check.sh` — hook verificação de docs/slo.md antes de release
- `ci-hooks/sbom-check.sh` — hook verificação de SBOM e CVEs críticos/altos
- `ci-hooks/dependency-license-check.sh` — hook verificação de licenças de dependências
- `scripts/collect-dora-metrics.sh` — script de coleta DORA consolidada de múltiplos projetos GitLab
- `.github/skills/runbook-generator/SKILL.md` — skill geração de runbooks operacionais estruturados
- `.github/skills/hotfix-process/SKILL.md` — skill de processo de hotfix com checklist e merge-back
- `.github/skills/change-risk-assessment/SKILL.md` — skill de avaliação de risco de mudança (Risk Score 0-100)
- `.github/skills/technical-debt-mapper/SKILL.md` — skill mapeamento e priorização de dívida técnica
- `.github/skills/spike-documentation/SKILL.md` — skill documentação de spikes técnicos
- `templates/adr/README.md` — template de Architecture Decision Record com ciclo de vida

### Alterado (fase 3)
- `governance/operating-model.md` — adicionadas stacks React 18+, Angular 19+, Flutter 3.x à tabela
- `README.md` — versão atualizada para 0.5.0, stacks atualizadas, counts de assets corrigidos, design-system agent adicionado
- `CATALOG.md` — registro de todos os novos assets v0.5.0 (25 novos no total)

### Alterado
- `.github/instructions/guardrails.md` — adicionados GR-OPS-06 (SLO), GR-SEC-06 (SBOM), GR-SEC-07 (licenças) + enforcement table
- `governance/adoption-metrics.md` — adicionadas seções de métricas DORA, uso de IA e frontend/DS; ferramentas de coleta atualizadas
- `governance/agent-lifecycle.md` — adicionado design-system agent à tabela de owners
- `CATALOG.md` — registro de 10 novos assets

### Adicionado
- `.github/instructions/design-system-standards.md` — padrão de design system (tokens, cores, tipografia, espaçamento, componentes, Storybook)
- `.github/instructions/frontend-standards.md` — padrão de frontend (atomic design, estado, performance, CSS, i18n)
- `.github/instructions/accessibility-standards.md` — padrão de acessibilidade WCAG 2.1 AA
- `.github/instructions/react.instructions.md` — instruções React 18+ / TypeScript / Vite / Zustand / Storybook
- `.github/instructions/angular.instructions.md` — instruções Angular 19+ / PrimeNG / Tailwind / Signals
- `.github/instructions/flutter.instructions.md` — instruções Flutter 3.x / Riverpod / Material 3
- `.github/instructions/design-tokens.instructions.md` — instruções de consumo de design tokens cross-framework
- `.github/instructions/storybook.instructions.md` — instruções Storybook CSF 3.0 / Chromatic
- `.github/instructions/accessibility.instructions.md` — instruções práticas de acessibilidade por framework
- `.github/agents/design-system.agent.md` — agent guardião de design system (tokens, a11y, Storybook, paridade, release)
- `.github/skills/design-token-review/` — skill validação de design tokens
- `.github/skills/component-api-review/` — skill revisão de API de componentes
- `.github/skills/responsive-layout-review/` — skill revisão de layouts responsivos
- `.github/skills/react-component-.github/instructions/` — skill padrões de componentes React
- `.github/skills/angular-component-.github/instructions/` — skill padrões de componentes Angular
- `.github/skills/flutter-widget-.github/instructions/` — skill padrões de widgets Flutter
- `.github/skills/storybook-documentation/` — skill documentação Storybook
- `.github/skills/frontend-test-generator/` — skill geração de testes frontend
- `.github/skills/visual-regression-testing/` — skill testes de regressão visual (Chromatic/golden)
- `.github/skills/accessibility-testing/` — skill testes de acessibilidade
- `.github/skills/frontend-security-review/` — skill revisão de segurança frontend
- `.github/skills/design-system-release/` — skill release de design system
- `ci-hooks/design-token-check.sh` — hook detecção de tokens hardcoded
- `ci-hooks/accessibility-check.sh` — hook validação de acessibilidade (axe-core)
- `ci-hooks/storybook-check.sh` — hook validação de cobertura Storybook
- `ci-hooks/frontend-performance-check.sh` — hook validação de performance frontend
- `templates/frontend-react-app/` — template de aplicação React
- `templates/frontend-angular-app/` — template de aplicação Angular
- `templates/flutter-app/` — template de aplicação Flutter

### Alterado
- `.github/instructions/guardrails.md` — adicionado domínio Frontend/Design System (GR-FDS-01 a GR-FDS-05)
- `.github/instructions/quality-gates.md` — adicionadas quality gates de frontend
- `.github/instructions/AGENTS.md` — adicionadas referências a frontend e design system
- `ci-hooks/readme.md` — adicionados 4 novos hooks ao inventário
- `CATALOG.md` — registro de 29 novos assets

## 0.3.0

### Adicionado
- `.github/instructions/quality-gates.md` — quality gates numéricos obrigatórios
- `.github/instructions/guardrails.md` — 15 guardrails invioláveis (GR-SEC, GR-QUA, GR-OPS)
- `.github/instructions/code-review-standards.md` — padrão de code review com 6 dimensões
- `.github/instructions/documentation-standards.md` — padrões de documentação (README, ADR, runbook, changelog)
- `.github/instructions/nodejs.instructions.md` — instruções Node.js/TypeScript
- `.github/instructions/python.instructions.md` — instruções Python/FastAPI
- `.github/instructions/openapi.instructions.md` — instruções OpenAPI/Swagger
- `.github/instructions/docker.instructions.md` — instruções Docker/container
- `.github/instructions/code-review.instructions.md` — instruções de code review
- `.github/instructions/fortify.instructions.md` — instruções Fortify SAST/SCA
- `.github/skills/nodejs-service-.github/instructions/` — skill Node.js service standards
- `.github/skills/python-service-.github/instructions/` — skill Python service standards
- `.github/skills/docker-best-practices/` — skill Docker best practices
- `.github/skills/openapi-design/` — skill OpenAPI design
- `.github/skills/fortify-remediation/` — skill Fortify remediation
- `.github/skills/coverage-enforcement/` — skill coverage enforcement
- `ci-hooks/coverage-gate.sh` — gate de cobertura multi-stack
- `ci-hooks/fortify-gate.sh` — gate Fortify (0 C/H/M)
- `ci-hooks/openapi-validate.sh` — validação OpenAPI
- `ci-hooks/lint-check.sh` — lint multi-stack
- `ci-hooks/pr-description-check.sh` — validação de descrição de PR
- `governance/exception-process.md` — processo de exceção/waiver de guardrails

### Alterado
- Enriquecidos todos os 5 agents com skills invocados, decision trees, escalação e referências
- Enriquecidos 30 skills existentes com instruções detalhadas, checklists, exemplos e referências
- Enriquecidas 8 instructions existentes com regras específicas por stack
- Enriquecidos `pre-pr-check.sh` e `release-readiness-check.sh` com validações multi-stack
- Enriquecidos 6 arquivos de governance com métricas numéricas, SLAs, processos e templates
- `.github/instructions/testing-strategy.md` — meta 90%, pirâmide rígida, regras por stack
- `.github/instructions/secure-coding.md` — OWASP Top 10, SLAs, criptografia, Fortify
- `.github/instructions/api-standards.md` — OpenAPI 3.0+, idempotência, paginação, rate limiting
- `.github/instructions/branching-pr-policy.md` — naming, PR template, review matrix
- `.github/instructions/observability.md` — SLO/SLI, logs JSON, métricas RED, alertas
- `operating-model.md` — tabela de assets, stacks, quality gates, cadência
- `CATALOG.md` — inventário completo com tabelas, estado e stack
- `README.md` — quick start, quality gates, fluxo operacional, agents
- Conteúdo migrado para Português

## 0.2.0
- Renamed repository positioning to `engineering-sdlc-governance`
- Reframed the repository as Engineering-owned SDLC governance source of truth
- Added hooks directory and baseline hook scripts
- Added templates directory for service archetypes
- Added operating model and agent lifecycle governance documents
- Added testing strategy standard

## 0.1.0
- Initial baseline with governance, standards, instructions, agents, skills, examples, and scripts
