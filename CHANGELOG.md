# Changelog

Formato baseado em [Keep a Changelog](https://keepachangelog.com/pt-BR/1.1.0/).

## 0.5.1

### Adicionado
- `agents/task-reviewer.agent.md` — agent orquestrador de Definition of Done: sequência tester→security→architect(condicional)→reviewer, emite Relatório DoD com decisão APROVADO/BLOQUEADO
- `instructions/task-definition-of-done.instructions.md` — instrução passiva com `applyTo: **/*.java, **/*.ts, **/*.py, **/*.dart`; 5 critérios DoD com checklist para PR

### Alterado
- `hooks/pre-pr-check.sh` — expandido de 5 para 8 steps: adicionados [6/8] coverage-gate.sh, [7/8] openapi-validate.sh (condicional), [8/8] ai-tool-check.sh
- `instructions/springboot.instructions.md` — adicionado `applyTo: **/*.java, **/pom.xml, **/application.yml, **/application*.properties`
- `instructions/java.instructions.md` — adicionado `applyTo: **/*.java`
- `instructions/testing.instructions.md` — adicionado `applyTo` para arquivos de teste por stack (Java/TS/Python/Dart)
- `instructions/code-review.instructions.md` — adicionado `applyTo: "**"` para auto-injeção universal

## 0.5.0

### Adicionado
- `governance/ai-governance.md` — política mestre de IA: princípios, catálogo de ferramentas aprovadas, níveis de criticidade (L1/L2/L3), data residency, anti-complacência
- `governance/metrics-framework.md` — catálogo completo de métricas: DORA 5, qualidade, uso de IA, processo, frontend, governança, segurança
- `governance/dora-baselines.md` — definições DORA adaptadas ao contexto Fiserv com coleta via GitLab API
- `standards/ai-usage-policy.md` — regras técnicas por stack (Java/TS/Python/Flutter), checklist L2, template de PR, config VS Code
- `skills/build/ai-assisted-development/SKILL.md` — skill de desenvolvimento assistido por IA com anti-padrões por stack
- `hooks/ai-tool-check.sh` — hook de verificação de ferramentas de IA aprovadas (extensões, npm deps, config dirs)
- `hooks/collect-metrics.sh` — hook de coleta de métricas DORA via GitLab API (Deployment Frequency, Lead Time, CFR)

### Alterado
- `standards/guardrails.md` — adicionado domínio IA (GR-AI-01 a GR-AI-04) e linhas no resumo de enforcement
- `governance/adoption-metrics.md` — adicionadas seções de métricas DORA, uso de IA e frontend/DS; ferramentas de coleta atualizadas
- `governance/agent-lifecycle.md` — adicionado design-system agent à tabela de owners
- `CATALOG.md` — registro de 10 novos assets (fase 1)
- `standards/slo-governance.md` — política de SLO: SLIs obrigatórios, error budget, alertas de burn rate, process
- `standards/supply-chain-security.md` — SBOM obrigatório, CVE policy, licenças, registros privados, integridade
- `skills/ops/slo-design/SKILL.md` — skill de design de SLOs (derivar SLIs, metas, error budget, alertas)
- `skills/build/sbom-generator/SKILL.md` — skill de geração de SBOM por stack (Maven/npm/pip/Flutter)
- `hooks/slo-definition-check.sh` — hook verificação de docs/slo.md antes de release
- `hooks/sbom-check.sh` — hook verificação de SBOM e CVEs críticos/altos
- `hooks/dependency-license-check.sh` — hook verificação de licenças de dependências
- `scripts/collect-dora-metrics.sh` — script de coleta DORA consolidada de múltiplos projetos GitLab
- `skills/ops/runbook-generator/SKILL.md` — skill geração de runbooks operacionais estruturados
- `skills/release-ops/hotfix-process/SKILL.md` — skill de processo de hotfix com checklist e merge-back
- `skills/release-ops/change-risk-assessment/SKILL.md` — skill de avaliação de risco de mudança (Risk Score 0-100)
- `skills/discovery/technical-debt-mapper/SKILL.md` — skill mapeamento e priorização de dívida técnica
- `skills/discovery/spike-documentation/SKILL.md` — skill documentação de spikes técnicos
- `templates/adr/README.md` — template de Architecture Decision Record com ciclo de vida

### Alterado (fase 3)
- `governance/operating-model.md` — adicionadas stacks React 18+, Angular 19+, Flutter 3.x à tabela
- `README.md` — versão atualizada para 0.5.0, stacks atualizadas, counts de assets corrigidos, design-system agent adicionado
- `CATALOG.md` — registro de todos os novos assets v0.5.0 (25 novos no total)

### Alterado
- `standards/guardrails.md` — adicionados GR-OPS-06 (SLO), GR-SEC-06 (SBOM), GR-SEC-07 (licenças) + enforcement table
- `governance/adoption-metrics.md` — adicionadas seções de métricas DORA, uso de IA e frontend/DS; ferramentas de coleta atualizadas
- `governance/agent-lifecycle.md` — adicionado design-system agent à tabela de owners
- `CATALOG.md` — registro de 10 novos assets

### Adicionado
- `standards/design-system-standards.md` — padrão de design system (tokens, cores, tipografia, espaçamento, componentes, Storybook)
- `standards/frontend-standards.md` — padrão de frontend (atomic design, estado, performance, CSS, i18n)
- `standards/accessibility-standards.md` — padrão de acessibilidade WCAG 2.1 AA
- `instructions/react.instructions.md` — instruções React 18+ / TypeScript / Vite / Zustand / Storybook
- `instructions/angular.instructions.md` — instruções Angular 19+ / PrimeNG / Tailwind / Signals
- `instructions/flutter.instructions.md` — instruções Flutter 3.x / Riverpod / Material 3
- `instructions/design-tokens.instructions.md` — instruções de consumo de design tokens cross-framework
- `instructions/storybook.instructions.md` — instruções Storybook CSF 3.0 / Chromatic
- `instructions/accessibility.instructions.md` — instruções práticas de acessibilidade por framework
- `agents/design-system.agent.md` — agent guardião de design system (tokens, a11y, Storybook, paridade, release)
- `skills/design/design-token-review/` — skill validação de design tokens
- `skills/design/component-api-review/` — skill revisão de API de componentes
- `skills/design/responsive-layout-review/` — skill revisão de layouts responsivos
- `skills/build/react-component-standards/` — skill padrões de componentes React
- `skills/build/angular-component-standards/` — skill padrões de componentes Angular
- `skills/build/flutter-widget-standards/` — skill padrões de widgets Flutter
- `skills/build/storybook-documentation/` — skill documentação Storybook
- `skills/test/frontend-test-generator/` — skill geração de testes frontend
- `skills/test/visual-regression-testing/` — skill testes de regressão visual (Chromatic/golden)
- `skills/test/accessibility-testing/` — skill testes de acessibilidade
- `skills/security/frontend-security-review/` — skill revisão de segurança frontend
- `skills/release-ops/design-system-release/` — skill release de design system
- `hooks/design-token-check.sh` — hook detecção de tokens hardcoded
- `hooks/accessibility-check.sh` — hook validação de acessibilidade (axe-core)
- `hooks/storybook-check.sh` — hook validação de cobertura Storybook
- `hooks/frontend-performance-check.sh` — hook validação de performance frontend
- `templates/frontend-react-app/` — template de aplicação React
- `templates/frontend-angular-app/` — template de aplicação Angular
- `templates/flutter-app/` — template de aplicação Flutter

### Alterado
- `standards/guardrails.md` — adicionado domínio Frontend/Design System (GR-FDS-01 a GR-FDS-05)
- `standards/quality-gates.md` — adicionadas quality gates de frontend
- `standards/AGENTS.md` — adicionadas referências a frontend e design system
- `hooks/readme.md` — adicionados 4 novos hooks ao inventário
- `CATALOG.md` — registro de 29 novos assets

## 0.3.0

### Adicionado
- `standards/quality-gates.md` — quality gates numéricos obrigatórios
- `standards/guardrails.md` — 15 guardrails invioláveis (GR-SEC, GR-QUA, GR-OPS)
- `standards/code-review-standards.md` — padrão de code review com 6 dimensões
- `standards/documentation-standards.md` — padrões de documentação (README, ADR, runbook, changelog)
- `instructions/nodejs.instructions.md` — instruções Node.js/TypeScript
- `instructions/python.instructions.md` — instruções Python/FastAPI
- `instructions/openapi.instructions.md` — instruções OpenAPI/Swagger
- `instructions/docker.instructions.md` — instruções Docker/container
- `instructions/code-review.instructions.md` — instruções de code review
- `instructions/fortify.instructions.md` — instruções Fortify SAST/SCA
- `skills/build/nodejs-service-standards/` — skill Node.js service standards
- `skills/build/python-service-standards/` — skill Python service standards
- `skills/build/docker-best-practices/` — skill Docker best practices
- `skills/design/openapi-design/` — skill OpenAPI design
- `skills/security/fortify-remediation/` — skill Fortify remediation
- `skills/test/coverage-enforcement/` — skill coverage enforcement
- `hooks/coverage-gate.sh` — gate de cobertura multi-stack
- `hooks/fortify-gate.sh` — gate Fortify (0 C/H/M)
- `hooks/openapi-validate.sh` — validação OpenAPI
- `hooks/lint-check.sh` — lint multi-stack
- `hooks/pr-description-check.sh` — validação de descrição de PR
- `governance/exception-process.md` — processo de exceção/waiver de guardrails

### Alterado
- Enriquecidos todos os 5 agents com skills invocados, decision trees, escalação e referências
- Enriquecidos 30 skills existentes com instruções detalhadas, checklists, exemplos e referências
- Enriquecidas 8 instructions existentes com regras específicas por stack
- Enriquecidos `pre-pr-check.sh` e `release-readiness-check.sh` com validações multi-stack
- Enriquecidos 6 arquivos de governance com métricas numéricas, SLAs, processos e templates
- `standards/testing-strategy.md` — meta 90%, pirâmide rígida, regras por stack
- `standards/secure-coding.md` — OWASP Top 10, SLAs, criptografia, Fortify
- `standards/api-standards.md` — OpenAPI 3.0+, idempotência, paginação, rate limiting
- `standards/branching-pr-policy.md` — naming, PR template, review matrix
- `standards/observability.md` — SLO/SLI, logs JSON, métricas RED, alertas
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
