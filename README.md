# Engineering SDLC Governance

Repositório central de governança SDLC mantido por Engineering. Define padrões, instruções, agents, hooks, skills e templates que orientam como times projetam, constroem, testam, protegem, liberam e operam software.

**Versão**: 0.5.0 | **Stacks**: Java 17+/21, Node.js 18+, Python 3.11+, React 18+, Angular 19+, Flutter 3.x | **Conteúdo**: Português

---

## Quick Start

1. Clone o repositório
2. Consulte o `CATALOG.md` para inventário completo de assets
3. Leia `governance/operating-model.md` para entender o modelo operacional
4. Distribua assets para repos de produto via `scripts/sync-to-template.sh`

## Quality Gates obrigatórios

| Gate | Meta | Enforcement |
|------|------|-------------|
| Cobertura de testes | ≥ 90% (70% unit, 20% integração, 10% e2e) | `hooks/coverage-gate.sh` |
| Fortify SAST/SCA | 0 findings Crítico/Alto/Médio | `hooks/fortify-gate.sh` |
| SonarQube | Quality gate passed | CI pipeline |
| Complexidade ciclomática | ≤ 10 por método | SonarQube |
| Duplicação de código | ≤ 3% | SonarQube |
| Code review | ≥ 1 approval (2 para mudança crítica) | GitLab MR settings |
| OpenAPI spec | Válida e atualizada (APIs REST) | `hooks/openapi-validate.sh` |
| Documentação | README + changelog atualizados | `hooks/pre-pr-check.sh` |

## Estrutura

```
├── governance/          Modelo operacional, métricas, processos, exceções
├── standards/           Padrões obrigatórios (quality gates, guardrails, API, testes, segurança)
├── instructions/        Instruções por stack e concern (20 arquivos)
├── agents/              Agents de AI (architect, reviewer, tester, security, release-manager, design-system)
├── hooks/               Scripts de validação para CI/CD (15 hooks)
├── skills/              Skills por fase SDLC (50+ skills em 7 categorias)
│   ├── discovery/       PRD, stories, acceptance criteria, NFRs, tech debt, spike
│   ├── design/          ADR, API contract, resiliência, threat model, OpenAPI, tokens, componentes
│   ├── build/           Java, Node.js, Python, Docker, GitLab CI, OpenShift, React, Angular, Flutter, AI, SBOM
│   ├── test/            Unitários, integração, contrato, cobertura, quality gate, frontend, a11y
│   ├── security/        Dependências, authz, logging, PCI, Fortify, frontend
│   ├── release-ops/     PR review, release readiness, rollback, incidentes, postmortem, hotfix, risk assessment
│   └── ops/             SLO design, runbook generator
├── templates/           Templates para novos serviços (backend Java, React, Angular, Flutter, ADR)
├── examples/            Exemplos de aplicação dos assets
└── scripts/             Automações (sync, validação, DORA metrics)
```

## Fluxo operacional

```
┌──────────┐    ┌───────────┐    ┌──────────┐    ┌──────────┐    ┌──────────┐    ┌──────────┐
│ Discovery│───▶│   Design  │───▶│   Build  │───▶│   Test   │───▶│ Security │───▶│ Release  │
│          │    │           │    │          │    │          │    │          │    │          │
│ PRD      │    │ ADR       │    │ Code     │    │ Unit     │    │ SAST     │    │ Readiness│
│ Stories  │    │ API spec  │    │ Standards│    │ Integr.  │    │ SCA      │    │ Rollback │
│ NFRs     │    │ Resilience│    │ Pipeline │    │ Contract │    │ PCI      │    │ Go/No-Go │
│ AC       │    │ Threat    │    │ Docker   │    │ Coverage │    │ Logging  │    │ Postmort.│
└──────────┘    └───────────┘    └──────────┘    └──────────┘    └──────────┘    └──────────┘
     │               │               │               │               │               │
     ▼               ▼               ▼               ▼               ▼               ▼
  4 skills        6 skills        9 skills        6 skills        5 skills        5 skills
```

## Agents

| Agent | Função | Skills principais |
|-------|--------|-------------------|
| `architect` | Decisões estruturais, ADRs, resiliência | adr-generator, api-contract-review, resilience-pattern-checker |
| `reviewer` | Code review, qualidade, padrões | pr-review-corporate, quality-gate-readiness |
| `tester` | Testes, cobertura ≥ 90%, estratégia | unit-test-generator, integration-test-planner, coverage-enforcement |
| `security` | OWASP, Fortify, compliance, PCI | api-authz-review, dependency-risk-review, fortify-remediation |
| `release-manager` | Release readiness, go/no-go | release-readiness, rollback-checklist, change-risk-assessment |
| `design-system` | Design system, frontend, a11y, tokens | design-token-review, component-api-review, accessibility-testing |

## Ownership

| Área | Responsabilidade |
|------|-----------------|
| Engineering Enablement | Curadoria de conteúdo (skills, instructions, standards) |
| Platform Engineering | Automação, hooks, scripts, templates |
| DevSecOps | Aprovação de assets de segurança |
| Architecture | Aprovação de orientações estruturais e design |

## Referências

- [CATALOG.md](CATALOG.md) — inventário completo de assets
- [CHANGELOG.md](CHANGELOG.md) — histórico de mudanças
- [OWNERS.md](OWNERS.md) — ownership por domínio
- [governance/operating-model.md](governance/operating-model.md) — modelo operacional
- [standards/quality-gates.md](standards/quality-gates.md) — quality gates
- [standards/guardrails.md](standards/guardrails.md) — regras invioláveis
