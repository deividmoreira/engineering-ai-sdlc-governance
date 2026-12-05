# Engineering SDLC Governance Operating Model

## Objetivo

Este repositório centraliza assets de governança de SDLC mantidos por Engineering. Conteúdo canônico fica na raiz, assets ativos de runtime ficam em `.github/` e automações reutilizáveis de validação ficam em `ci-hooks/`.

---

## Objetivos

- Padronizar práticas de engenharia (com e sem AI) entre squads
- Reduzir variabilidade em qualidade de código, postura de segurança e readiness de delivery
- Tornar orientações aprovadas reutilizáveis em escala
- Prover rollout controlado de assets SDLC para repositórios de squads

## Princípios operacionais

1. **Definição central, execução local** — assets são definidos aqui e consumidos nos repos de produto
2. **Reutilizar antes de reinventar** — buscar skill/instruction existente antes de criar novo
3. **Segurança e compliance by default** — guardrails são invioláveis, não opcionais
4. **Mudanças rastreáveis** — versionamento semântico + aprovações em MR
5. **Adoção incremental** — por fase do SDLC e criticidade do produto

---

## Tipos de assets

| Tipo | Descrição | Diretório | Governança |
|------|-----------|-----------|------------|
| Standards | Regras e princípios obrigatórios de engenharia | `.github/instructions/` | Architecture + Eng Enablement |
| Instructions | Orientações reutilizáveis por stack e concern | `.github/instructions/` | Engineering Enablement |
| Agents | Papéis focados (arquitetura, review, testes, segurança, release) | `.github/agents/` | Eng Enablement + Architecture |
| Workspace Hooks | Hooks nativos do workspace/Copilot | `.github/hooks/` | Eng Enablement |
| CI Hooks | Automações de validação e policy checks | `ci-hooks/` | Platform Eng + Eng Enablement |
| Skills | Orientações task-oriented organizadas por fase SDLC | `.github/skills/` | Eng Enablement |
| Templates | Assets bootstrap para novos serviços e repositórios | `templates/` | Platform Engineering |
| Governance | Modelo operacional, métricas, processos | `governance/` | Eng Enablement |
| Scripts | Automações de empacotamento, sync e validação | `scripts/` | Platform Engineering |

## Stacks suportadas

| Stack | Versão | Frameworks |
|-------|--------|------------|
| Java | 17+ (21 recomendado) | Spring Boot 3.x, Quarkus 3.x |
| Node.js | 18+ LTS | Express, NestJS |
| Python | 3.11+ | FastAPI, Flask |
| React | 18+ | Vite, Zustand, Storybook, Radix UI |
| Angular | 19+ | PrimeNG, Tailwind CSS, Signals |
| Flutter | 3.x | Riverpod, Material 3, GoRouter |

---

## Modelo de adoção

```
┌──────────────────┐     ┌──────────────────┐     ┌──────────────────┐
│ Governance Repo  │────▶│ Templates Repo   │────▶│ Product Repos    │
│ (source of truth)│     │ (subsets approved)│     │ (baseline + ext) │
└──────────────────┘     └──────────────────┘     └──────────────────┘
        │                                                  │
        └──────── sync-to-template.sh ─────────────────────┘
```

- Este repositório é a **source of truth**
- Templates consomem subsets aprovados
- Repositórios de produto recebem baseline via template generation ou `sync-to-template.sh`
- Times **podem estender** localmente para necessidades de domínio **sem violar** controles corporativos

## Quality gates obrigatórios

| Gate | Meta | Enforcement |
|------|------|-------------|
| Cobertura de testes | ≥ 90% | `ci-hooks/coverage-gate.sh` + CI |
| Fortify C/H/M | 0 findings | `ci-hooks/fortify-gate.sh` + CI |
| SonarQube quality gate | Passed | CI pipeline |
| Code review | ≥ 1 approval (2 para crítico) | GitLab MR settings |
| OpenAPI spec | Válida e atualizada | `ci-hooks/openapi-validate.sh` + CI |
| Documentação | README + changelog | `ci-hooks/pre-pr-check.sh` |

---

## Governança de mudanças

| Responsável | Escopo |
|-------------|--------|
| Engineering Enablement | Curadoria de conteúdo (skills, instructions, standards) |
| Platform Engineering | Rollout, automação, hooks, scripts |
| DevSecOps | Aprovação de mudanças security-sensitive |
| Architecture | Aprovação de orientações estruturais e de design |

## Cadência

| Atividade | Frequência |
|-----------|------------|
| Review de métricas de adoção | Mensal |
| Revisão de skills Draft/Deprecated | Mensal |
| Review completo de governance | Trimestral |
| Atualização de standards | Conforme necessário (MR-driven) |

## Referências

- `governance/adoption-metrics.md` — métricas e metas
- `governance/review-checklist.md` — checklist de revisão
- `governance/security-approval.md` — aprovações de segurança
- `governance/exception-process.md` — processo de exceções
- `governance/agent-lifecycle.md` — ciclo de vida de agents
- `governance/skill-lifecycle.md` — ciclo de vida de skills
- `.github/instructions/quality-gates.md` — gates numéricos
- `.github/instructions/guardrails.md` — regras invioláveis
