# Catalog

Inventário completo de assets de governança SDLC. Última atualização: v0.6.0.

---

## Governance

| Asset | Arquivo | Estado |
|-------|---------|--------|
| Operating Model | `governance/operating-model.md` | Approved |
| Skill Lifecycle | `governance/skill-lifecycle.md` | Approved |
| Agent Lifecycle | `governance/agent-lifecycle.md` | Approved |
| Review Checklist | `governance/review-checklist.md` | Approved |
| Security Approval | `governance/security-approval.md` | Approved |
| Adoption Metrics | `governance/adoption-metrics.md` | Approved |
| Exception Process | `governance/exception-process.md` | Approved |
| AI Governance | `governance/ai-governance.md` | Approved |
| Metrics Framework | `governance/metrics-framework.md` | Approved |
| DORA Baselines | `governance/dora-baselines.md` | Approved |

## Standards

| Asset | Arquivo | Estado |
|-------|---------|--------|
| Corporate Agent Guidance | `.github/instructions/AGENTS.md` | Approved |
| Engineering Principles | `.github/instructions/engineering-principles.md` | Approved |
| Secure Coding | `.github/instructions/secure-coding.md` | Approved |
| Observability | `.github/instructions/observability.md` | Approved |
| API Standards | `.github/instructions/api-standards.md` | Approved |
| Testing Strategy | `.github/instructions/testing-strategy.md` | Approved |
| Branching & PR Policy | `.github/instructions/branching-pr-policy.md` | Approved |
| Quality Gates | `.github/instructions/quality-gates.md` | Approved |
| Guardrails | `.github/instructions/guardrails.md` | Approved |
| Code Review Standards | `.github/instructions/code-review-standards.md` | Approved |
| Documentation Standards | `.github/instructions/documentation-standards.md` | Approved |
| Design System Standards | `.github/instructions/design-system-standards.md` | Approved |
| Frontend Standards | `.github/instructions/frontend-standards.md` | Approved |
| Accessibility Standards | `.github/instructions/accessibility-standards.md` | Approved |
| AI Usage Policy | `.github/instructions/ai-usage-policy.md` | Approved |
| SLO Governance | `.github/instructions/slo-governance.md` | Approved |
| Supply Chain Security | `.github/instructions/supply-chain-security.md` | Approved |

## Instructions

| Asset | Arquivo | Stack | Estado |
|-------|---------|-------|--------|
| Java | `.github/instructions/java.instructions.md` | Java | Approved |
| Spring Boot | `.github/instructions/springboot.instructions.md` | Java | Approved |
| Quarkus | `.github/instructions/quarkus.instructions.md` | Java | Approved |
| Node.js | `.github/instructions/nodejs.instructions.md` | Node.js | Approved |
| Python | `.github/instructions/python.instructions.md` | Python | Approved |
| Testing | `.github/instructions/testing.instructions.md` | Multi-stack | Approved |
| GitLab CI | `.github/instructions/gitlab-ci.instructions.md` | CI/CD | Approved |
| OpenShift | `.github/instructions/openshift.instructions.md` | Infra | Approved |
| AWS | `.github/instructions/aws.instructions.md` | Infra | Approved |
| PCI Data Handling | `.github/instructions/pci-data-handling.instructions.md` | Compliance | Approved |
| OpenAPI | `.github/instructions/openapi.instructions.md` | API | Approved |
| Docker | `.github/instructions/docker.instructions.md` | Infra | Approved |
| Code Review | `.github/skills/code-review-corporate-rules/SKILL.md` | Multi-stack | Approved |
| Fortify | `.github/instructions/fortify.instructions.md` | Security | Approved |
| React | `.github/instructions/react.instructions.md` | Frontend | Approved |
| Angular | `.github/instructions/angular.instructions.md` | Frontend | Approved |
| Flutter | `.github/instructions/flutter.instructions.md` | Frontend | Approved |
| Design Tokens | `.github/instructions/design-tokens.instructions.md` | Frontend | Approved |
| Storybook | `.github/instructions/storybook.instructions.md` | Frontend | Approved |
| Accessibility | `.github/instructions/accessibility.instructions.md` | Frontend | Approved |
| Definition of Done | `.github/instructions/task-definition-of-done.instructions.md` | Multi-stack | Approved |

## Agents

| Agent | Arquivo | Escopo | Estado |
|-------|---------|--------|--------|
| Architect | `.github/agents/architect.agent.md` | Decisões estruturais, ADRs, resiliência | Approved |
| Reviewer | `.github/agents/reviewer.agent.md` | Code review, qualidade, padrões | Approved |
| Tester | `.github/agents/tester.agent.md` | Testes, cobertura, estratégia | Approved |
| Security | `.github/agents/security.agent.md` | OWASP, Fortify, compliance | Approved |
| Release Manager | `.github/agents/release-manager.agent.md` | Release readiness, go/no-go | Approved |
| Design System | `.github/agents/design-system.agent.md` | Design system, frontend, a11y, tokens | Approved |
| Task Reviewer | `.github/agents/task-reviewer.agent.md` | Orquestrador DoD: tester→security→architect→reviewer | Approved |
| Cucumber Automator | `.github/agents/fiserv-cucumber-automator.agent.md` | Implementação de steps Gherkin com DefaultRestAssuredExprSteps | Approved |
| QA Specification | `.github/agents/fiserv-qa-specification.agent.md` | Especificação BDD/Gherkin a partir do requisito (jornada QA) | Approved |

## CI Hooks

| Hook | Arquivo | Quando executa | Estado |
|------|---------|----------------|--------|
| Pre-PR Check | `ci-hooks/pre-pr-check.sh` | Antes de abrir MR | Approved |
| Release Readiness | `ci-hooks/release-readiness-check.sh` | Antes de release | Approved |
| Coverage Gate | `ci-hooks/coverage-gate.sh` | CI pipeline | Approved |
| Fortify Gate | `ci-hooks/fortify-gate.sh` | CI pipeline | Approved |
| OpenAPI Validate | `ci-hooks/openapi-validate.sh` | CI pipeline | Approved |
| Lint Check | `ci-hooks/lint-check.sh` | CI pipeline | Approved |
| PR Description Check | `ci-hooks/pr-description-check.sh` | Antes de abrir MR | Approved |
| Design Token Check | `ci-hooks/design-token-check.sh` | CI pipeline | Approved |
| Accessibility Check | `ci-hooks/accessibility-check.sh` | CI pipeline | Approved |
| Storybook Check | `ci-hooks/storybook-check.sh` | CI pipeline | Approved |
| Frontend Performance Check | `ci-hooks/frontend-performance-check.sh` | CI pipeline | Approved |
| AI Tool Check | `ci-hooks/ai-tool-check.sh` | Pre-PR / CI pipeline | Approved |
| Collect Metrics | `ci-hooks/collect-metrics.sh` | Agendado / manual | Approved |
| Logging Standards Check | `ci-hooks/logging-standards-check.sh` | CI pipeline | Approved |
| SLO Definition Check | `ci-hooks/slo-definition-check.sh` | Antes de release | Approved |
| SBOM Check | `ci-hooks/sbom-check.sh` | CI pipeline | Approved |
| Dependency License Check | `ci-hooks/dependency-license-check.sh` | CI pipeline | Approved |

## Workspace Hooks

| Hook | Arquivo | Quando executa | Estado |
|------|---------|----------------|--------|
| Governance Guard | `.github/hooks/governance-guard.json` | Sessão e uso de ferramentas no workspace | Approved |
| Coverage Guard | `.github/hooks/coverage-guard.json` | Edição de código-fonte (.java/.ts/.py/.dart) | Approved |
| Lint Guard | `.github/hooks/lint-guard.json` | Edição de código-fonte e estilos | Approved |
| API Docs Guard | `.github/hooks/api-docs-guard.json` | Edição de controllers, routes e specs OpenAPI | Approved |
| Resilience Guard | `.github/hooks/resilience-guard.json` | Edição de código de integração (clients, gateways, adapters) | Approved |
| Code Review Guard | `.github/hooks/code-review-guard.json` | Edição de qualquer arquivo de fonte ou configuração | Approved |
| Logging Guard | `.github/hooks/logging-guard.json` | Edição de código-fonte e config de logging | Approved |

## Skills por fase SDLC

### Discovery

| Skill | Diretório | Stack | Estado |
|-------|-----------|-------|--------|
| PRD Refinement | `.github/skills/prd-refinement/` | Multi-stack | Approved |
| Story Splitting | `.github/skills/story-splitting/` | Multi-stack | Approved |
| Acceptance Criteria Checker | `.github/skills/acceptance-criteria-checker/` | Multi-stack | Approved |
| NFR Checker | `.github/skills/nfr-checker/` | Multi-stack | Approved |
| Technical Debt Mapper | `.github/skills/technical-debt-mapper/` | Multi-stack | Approved |
| Spike Documentation | `.github/skills/spike-documentation/` | Multi-stack | Approved |
| Engineering Context | `.github/skills/engineering-context/` | Multi-stack | Approved |
| Business Rules Extraction | `.github/skills/business-rules-extraction/` | Multi-stack | Approved |

### Design

| Skill | Diretório | Stack | Estado |
|-------|-----------|-------|--------|
| ADR Generator | `.github/skills/adr-generator/` | Multi-stack | Approved |
| API Contract Review | `.github/skills/api-contract-review/` | Multi-stack | Approved |
| Event-Driven Design | `.github/skills/event-driven-design/` | Multi-stack | Approved |
| Resilience Pattern Checker | `.github/skills/resilience-pattern-checker/` | Multi-stack | Approved |
| Threat Model Lite | `.github/skills/threat-model-lite/` | Multi-stack | Approved |
| OpenAPI Design | `.github/skills/openapi-design/` | API | Approved |
| Design Token Review | `.github/skills/design-token-review/` | Frontend | Approved |
| Component API Review | `.github/skills/component-api-review/` | Frontend | Approved |
| Responsive Layout Review | `.github/skills/responsive-layout-review/` | Frontend | Approved |

### Build

| Skill | Diretório | Stack | Estado |
|-------|-----------|-------|--------|
| Java Spring Boot Standards | `.github/skills/java-spring-boot-.github/instructions/` | Java | Approved |
| Quarkus Service Standards | `.github/skills/quarkus-service-.github/instructions/` | Java | Approved |
| Secure Coding Java | `.github/skills/secure-coding-java/` | Java | Approved |
| GitLab Pipeline Patterns | `.github/skills/gitlab-pipeline-patterns/` | CI/CD | Approved |
| OpenShift Deployment Patterns | `.github/skills/openshift-deployment-patterns/` | Infra | Approved |
| AWS Service Patterns | `.github/skills/aws-service-patterns/` | Infra | Approved |
| Node.js Service Standards | `.github/skills/nodejs-service-.github/instructions/` | Node.js | Approved |
| Python Service Standards | `.github/skills/python-service-.github/instructions/` | Python | Approved |
| Docker Best Practices | `.github/skills/docker-best-practices/` | Infra | Approved |
| React Component Standards | `.github/skills/react-component-.github/instructions/` | Frontend | Approved |
| Angular Component Standards | `.github/skills/angular-component-.github/instructions/` | Frontend | Approved |
| Flutter Widget Standards | `.github/skills/flutter-widget-.github/instructions/` | Frontend | Approved |
| Storybook Documentation | `.github/skills/storybook-documentation/` | Frontend | Approved |
| AI-Assisted Development | `.github/skills/ai-assisted-development/` | Multi-stack | Approved |
| SBOM Generator | `.github/skills/sbom-generator/` | Multi-stack | Approved |
| Structured Logging Standards | `.github/skills/structured-logging-.github/instructions/` | Multi-stack | Approved |

### Test

| Skill | Diretório | Stack | Estado |
|-------|-----------|-------|--------|
| Unit Test Generator | `.github/skills/unit-test-generator/` | Multi-stack | Approved |
| Integration Test Planner | `.github/skills/integration-test-planner/` | Multi-stack | Approved |
| Contract Test Checker | `.github/skills/contract-test-checker/` | Multi-stack | Approved |
| Test Data Strategy | `.github/skills/test-data-strategy/` | Multi-stack | Approved |
| Quality Gate Readiness | `.github/skills/quality-gate-readiness/` | Multi-stack | Approved |
| Coverage Enforcement | `.github/skills/coverage-enforcement/` | Multi-stack | Approved |
| Frontend Test Generator | `.github/skills/frontend-test-generator/` | Frontend | Approved |
| Visual Regression Testing | `.github/skills/visual-regression-testing/` | Frontend | Approved |
| Accessibility Testing | `.github/skills/accessibility-testing/` | Frontend | Approved |
| Cucumber Step Implementor | `.github/skills/cucumber-step-implementor/` | Java/Cucumber | Approved |
| BDD Specification | `.github/skills/bdd-specification/` | Multi-stack | Approved |
| Web E2E Playwright/Cypress | `.github/skills/web-e2e-playwright-cypress/` | TypeScript/JavaScript | Approved |
| Web E2E Selenium/Cucumber | `.github/skills/web-e2e-selenium-cucumber/` | Java/Multi-stack | Approved |
| Mobile Automation Appium | `.github/skills/mobile-automation-appium/` | Multi-stack | Approved |

### Security

| Skill | Diretório | Stack | Estado |
|-------|-----------|-------|--------|
| Dependency Risk Review | `.github/skills/dependency-risk-review/` | Multi-stack | Approved |
| API AuthZ Review | `.github/skills/api-authz-review/` | Multi-stack | Approved |
| Logging Sensitive Data Check | `.github/skills/logging-sensitive-data-check/` | Multi-stack | Approved |
| PCI Controls Review | `.github/skills/pci-controls-review/` | Compliance | Approved |
| Fortify Remediation | `.github/skills/fortify-remediation/` | Multi-stack | Approved |
| Frontend Security Review | `.github/skills/frontend-security-review/` | Frontend | Approved |

### Release / Ops

| Skill | Diretório | Stack | Estado |
|-------|-----------|-------|--------|
| PR Review Corporate | `.github/skills/pr-review-corporate/` | Multi-stack | Approved |
| Release Readiness | `.github/skills/release-readiness/` | Multi-stack | Approved |
| Rollback Checklist | `.github/skills/rollback-checklist/` | Multi-stack | Approved |
| Incident Triage | `.github/skills/incident-triage/` | Multi-stack | Approved |
| Postmortem Generator | `.github/skills/postmortem-generator/` | Multi-stack | Approved |
| Design System Release | `.github/skills/design-system-release/` | Frontend | Approved |
| Hotfix Process | `.github/skills/hotfix-process/` | Multi-stack | Approved |
| Change Risk Assessment | `.github/skills/change-risk-assessment/` | Multi-stack | Approved |

### Ops

| Skill | Diretório | Stack | Estado |
|-------|-----------|-------|--------|
| SLO Design | `.github/skills/slo-design/` | Multi-stack | Approved |
| Runbook Generator | `.github/skills/runbook-generator/` | Multi-stack | Approved |

## Templates

| Template | Diretório | Stack |
|----------|-----------|-------|
| Backend Java Service | `templates/backend-java-service/` | Java |
| Event-Driven Service | `templates/event-driven-service/` | Java |
| Batch Service | `templates/batch-service/` | Java |
| Frontend React App | `templates/frontend-react-app/` | React |
| Frontend Angular App | `templates/frontend-angular-app/` | Angular |
| Flutter App | `templates/flutter-app/` | Flutter |
| ADR | `templates/adr/` | Multi-stack |

## Prompts

| Prompt | Arquivo | Uso | Estado |
|--------|---------|-----|--------|
| Cucumber Automate | `.github/prompts/cucumber-automate.prompt.md` | Implementar steps Gherkin com DefaultRestAssuredExprSteps | Approved |
