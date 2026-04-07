# Catalog

Inventário completo de assets de governança SDLC. Última atualização: v0.5.1.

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
| Corporate Agent Guidance | `standards/AGENTS.md` | Approved |
| Engineering Principles | `standards/engineering-principles.md` | Approved |
| Secure Coding | `standards/secure-coding.md` | Approved |
| Observability | `standards/observability.md` | Approved |
| API Standards | `standards/api-standards.md` | Approved |
| Testing Strategy | `standards/testing-strategy.md` | Approved |
| Branching & PR Policy | `standards/branching-pr-policy.md` | Approved |
| Quality Gates | `standards/quality-gates.md` | Approved |
| Guardrails | `standards/guardrails.md` | Approved |
| Code Review Standards | `standards/code-review-standards.md` | Approved |
| Documentation Standards | `standards/documentation-standards.md` | Approved |
| Design System Standards | `standards/design-system-standards.md` | Approved |
| Frontend Standards | `standards/frontend-standards.md` | Approved |
| Accessibility Standards | `standards/accessibility-standards.md` | Approved |
| AI Usage Policy | `standards/ai-usage-policy.md` | Approved |
| SLO Governance | `standards/slo-governance.md` | Approved |
| Supply Chain Security | `standards/supply-chain-security.md` | Approved |

## Instructions

| Asset | Arquivo | Stack | Estado |
|-------|---------|-------|--------|
| Java | `instructions/java.instructions.md` | Java | Approved |
| Spring Boot | `instructions/springboot.instructions.md` | Java | Approved |
| Quarkus | `instructions/quarkus.instructions.md` | Java | Approved |
| Node.js | `instructions/nodejs.instructions.md` | Node.js | Approved |
| Python | `instructions/python.instructions.md` | Python | Approved |
| Testing | `instructions/testing.instructions.md` | Multi-stack | Approved |
| GitLab CI | `instructions/gitlab-ci.instructions.md` | CI/CD | Approved |
| OpenShift | `instructions/openshift.instructions.md` | Infra | Approved |
| AWS | `instructions/aws.instructions.md` | Infra | Approved |
| PCI Data Handling | `instructions/pci-data-handling.instructions.md` | Compliance | Approved |
| OpenAPI | `instructions/openapi.instructions.md` | API | Approved |
| Docker | `instructions/docker.instructions.md` | Infra | Approved |
| Code Review | `instructions/code-review.instructions.md` | Multi-stack | Approved |
| Fortify | `instructions/fortify.instructions.md` | Security | Approved |
| React | `instructions/react.instructions.md` | Frontend | Approved |
| Angular | `instructions/angular.instructions.md` | Frontend | Approved |
| Flutter | `instructions/flutter.instructions.md` | Frontend | Approved |
| Design Tokens | `instructions/design-tokens.instructions.md` | Frontend | Approved |
| Storybook | `instructions/storybook.instructions.md` | Frontend | Approved |
| Accessibility | `instructions/accessibility.instructions.md` | Frontend | Approved |
| Definition of Done | `instructions/task-definition-of-done.instructions.md` | Multi-stack | Approved |

## Agents

| Agent | Arquivo | Escopo | Estado |
|-------|---------|--------|--------|
| Architect | `agents/architect.agent.md` | Decisões estruturais, ADRs, resiliência | Approved |
| Reviewer | `agents/reviewer.agent.md` | Code review, qualidade, padrões | Approved |
| Tester | `agents/tester.agent.md` | Testes, cobertura, estratégia | Approved |
| Security | `agents/security.agent.md` | OWASP, Fortify, compliance | Approved |
| Release Manager | `agents/release-manager.agent.md` | Release readiness, go/no-go | Approved |
| Design System | `agents/design-system.agent.md` | Design system, frontend, a11y, tokens | Approved |
| Task Reviewer | `agents/task-reviewer.agent.md` | Orquestrador DoD: tester→security→architect→reviewer | Approved |

## Hooks

| Hook | Arquivo | Quando executa | Estado |
|------|---------|----------------|--------|
| Pre-PR Check | `hooks/pre-pr-check.sh` | Antes de abrir MR | Approved |
| Release Readiness | `hooks/release-readiness-check.sh` | Antes de release | Approved |
| Coverage Gate | `hooks/coverage-gate.sh` | CI pipeline | Approved |
| Fortify Gate | `hooks/fortify-gate.sh` | CI pipeline | Approved |
| OpenAPI Validate | `hooks/openapi-validate.sh` | CI pipeline | Approved |
| Lint Check | `hooks/lint-check.sh` | CI pipeline | Approved |
| PR Description Check | `hooks/pr-description-check.sh` | Antes de abrir MR | Approved |
| Design Token Check | `hooks/design-token-check.sh` | CI pipeline | Approved |
| Accessibility Check | `hooks/accessibility-check.sh` | CI pipeline | Approved |
| Storybook Check | `hooks/storybook-check.sh` | CI pipeline | Approved |
| Frontend Performance Check | `hooks/frontend-performance-check.sh` | CI pipeline | Approved |
| AI Tool Check | `hooks/ai-tool-check.sh` | Pre-PR / CI pipeline | Approved |
| Collect Metrics | `hooks/collect-metrics.sh` | Agendado / manual | Approved |
| SLO Definition Check | `hooks/slo-definition-check.sh` | Antes de release | Approved |
| SBOM Check | `hooks/sbom-check.sh` | CI pipeline | Approved |
| Dependency License Check | `hooks/dependency-license-check.sh` | CI pipeline | Approved |

## Skills por fase SDLC

### Discovery

| Skill | Diretório | Stack | Estado |
|-------|-----------|-------|--------|
| PRD Refinement | `skills/discovery/prd-refinement/` | Multi-stack | Approved |
| Story Splitting | `skills/discovery/story-splitting/` | Multi-stack | Approved |
| Acceptance Criteria Checker | `skills/discovery/acceptance-criteria-checker/` | Multi-stack | Approved |
| NFR Checker | `skills/discovery/nfr-checker/` | Multi-stack | Approved |
| Technical Debt Mapper | `skills/discovery/technical-debt-mapper/` | Multi-stack | Approved |
| Spike Documentation | `skills/discovery/spike-documentation/` | Multi-stack | Approved |

### Design

| Skill | Diretório | Stack | Estado |
|-------|-----------|-------|--------|
| ADR Generator | `skills/design/adr-generator/` | Multi-stack | Approved |
| API Contract Review | `skills/design/api-contract-review/` | Multi-stack | Approved |
| Event-Driven Design | `skills/design/event-driven-design/` | Multi-stack | Approved |
| Resilience Pattern Checker | `skills/design/resilience-pattern-checker/` | Multi-stack | Approved |
| Threat Model Lite | `skills/design/threat-model-lite/` | Multi-stack | Approved |
| OpenAPI Design | `skills/design/openapi-design/` | API | Approved |
| Design Token Review | `skills/design/design-token-review/` | Frontend | Approved |
| Component API Review | `skills/design/component-api-review/` | Frontend | Approved |
| Responsive Layout Review | `skills/design/responsive-layout-review/` | Frontend | Approved |

### Build

| Skill | Diretório | Stack | Estado |
|-------|-----------|-------|--------|
| Java Spring Boot Standards | `skills/build/java-spring-boot-standards/` | Java | Approved |
| Quarkus Service Standards | `skills/build/quarkus-service-standards/` | Java | Approved |
| Secure Coding Java | `skills/build/secure-coding-java/` | Java | Approved |
| GitLab Pipeline Patterns | `skills/build/gitlab-pipeline-patterns/` | CI/CD | Approved |
| OpenShift Deployment Patterns | `skills/build/openshift-deployment-patterns/` | Infra | Approved |
| AWS Service Patterns | `skills/build/aws-service-patterns/` | Infra | Approved |
| Node.js Service Standards | `skills/build/nodejs-service-standards/` | Node.js | Approved |
| Python Service Standards | `skills/build/python-service-standards/` | Python | Approved |
| Docker Best Practices | `skills/build/docker-best-practices/` | Infra | Approved |
| React Component Standards | `skills/build/react-component-standards/` | Frontend | Approved |
| Angular Component Standards | `skills/build/angular-component-standards/` | Frontend | Approved |
| Flutter Widget Standards | `skills/build/flutter-widget-standards/` | Frontend | Approved |
| Storybook Documentation | `skills/build/storybook-documentation/` | Frontend | Approved |
| AI-Assisted Development | `skills/build/ai-assisted-development/` | Multi-stack | Approved |
| SBOM Generator | `skills/build/sbom-generator/` | Multi-stack | Approved |

### Test

| Skill | Diretório | Stack | Estado |
|-------|-----------|-------|--------|
| Unit Test Generator | `skills/test/unit-test-generator/` | Multi-stack | Approved |
| Integration Test Planner | `skills/test/integration-test-planner/` | Multi-stack | Approved |
| Contract Test Checker | `skills/test/contract-test-checker/` | Multi-stack | Approved |
| Test Data Strategy | `skills/test/test-data-strategy/` | Multi-stack | Approved |
| Quality Gate Readiness | `skills/test/quality-gate-readiness/` | Multi-stack | Approved |
| Coverage Enforcement | `skills/test/coverage-enforcement/` | Multi-stack | Approved |
| Frontend Test Generator | `skills/test/frontend-test-generator/` | Frontend | Approved |
| Visual Regression Testing | `skills/test/visual-regression-testing/` | Frontend | Approved |
| Accessibility Testing | `skills/test/accessibility-testing/` | Frontend | Approved |

### Security

| Skill | Diretório | Stack | Estado |
|-------|-----------|-------|--------|
| Dependency Risk Review | `skills/security/dependency-risk-review/` | Multi-stack | Approved |
| API AuthZ Review | `skills/security/api-authz-review/` | Multi-stack | Approved |
| Logging Sensitive Data Check | `skills/security/logging-sensitive-data-check/` | Multi-stack | Approved |
| PCI Controls Review | `skills/security/pci-controls-review/` | Compliance | Approved |
| Fortify Remediation | `skills/security/fortify-remediation/` | Multi-stack | Approved |
| Frontend Security Review | `skills/security/frontend-security-review/` | Frontend | Approved |

### Release / Ops

| Skill | Diretório | Stack | Estado |
|-------|-----------|-------|--------|
| PR Review Corporate | `skills/release-ops/pr-review-corporate/` | Multi-stack | Approved |
| Release Readiness | `skills/release-ops/release-readiness/` | Multi-stack | Approved |
| Rollback Checklist | `skills/release-ops/rollback-checklist/` | Multi-stack | Approved |
| Incident Triage | `skills/release-ops/incident-triage/` | Multi-stack | Approved |
| Postmortem Generator | `skills/release-ops/postmortem-generator/` | Multi-stack | Approved |
| Design System Release | `skills/release-ops/design-system-release/` | Frontend | Approved |
| Hotfix Process | `skills/release-ops/hotfix-process/` | Multi-stack | Approved |
| Change Risk Assessment | `skills/release-ops/change-risk-assessment/` | Multi-stack | Approved |

### Ops

| Skill | Diretório | Stack | Estado |
|-------|-----------|-------|--------|
| SLO Design | `skills/ops/slo-design/` | Multi-stack | Approved |
| Runbook Generator | `skills/ops/runbook-generator/` | Multi-stack | Approved |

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
