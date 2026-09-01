# Engineering SDLC Governance

Repositório central de governança SDLC mantido por Engineering. Mantém conteúdo canônico de governança na raiz, assets ativos de runtime em `.github/` e automações de validação em `ci-hooks/`.

**Versão**: 0.5.2 | **Stacks**: Java 17+/21, Node.js 18+, Python 3.11+, React 18+, Angular 19+, Flutter 3.x | **Conteúdo**: Português

---

## Quick Start

1. Clone o repositório
2. Consulte o `CATALOG.md` para inventário completo de assets
3. Leia `governance/operating-model.md` para entender o modelo operacional
4. Distribua assets para repos de produto via `scripts/sync-to-template.sh`

## Instalador seletivo de assets (.github)

Este repositório inclui um instalador Node.js na pasta `app/` para copiar assets da pasta `.github` de forma seletiva por preset, include/exclude e política de conflito.

Fluxo recomendado:

1. Entrar na pasta `app/`
2. Instalar dependências e gerar build do pacote
3. Executar o comando com preset explícito

Exemplo rápido:

```bash
cd app
npm install
npm run build
npx onefiserv-ai-flow init --preset cucumber --target ../meu-repo
```

### Instalar o preset `bankworks`

Para instalar o conjunto de assets Bankworks em um repositorio alvo, execute na pasta `app/`:

```bash
npx onefiserv-ai-flow init --preset bankworks --target ../meu-repo
```

Antes de copiar os arquivos, valide a selecao com `--dry-run`:

```bash
npx onefiserv-ai-flow init --preset bankworks --target ../meu-repo --dry-run
```

### Manter o CLI atualizado

```bash
npx onefiserv-ai-flow update --check
npx onefiserv-ai-flow update --yes
```

O CLI também avisa automaticamente (com cache de 24h) quando há uma versão nova disponível ao final de `init`/`help`. Detalhes em `app/docs/Install-doc.md`.

Guia completo com exemplos práticos:

- `app/Install-doc.md`

## Quality Gates obrigatórios

| Gate | Meta | Enforcement |
|------|------|-------------|
| Cobertura de testes | ≥ 90% (70% unit, 20% integração, 10% e2e) | `ci-hooks/coverage-gate.sh` |
| Fortify SAST/SCA | 0 findings Crítico/Alto/Médio | `ci-hooks/fortify-gate.sh` |
| SonarQube | Quality gate passed | CI pipeline |
| Complexidade ciclomática | ≤ 10 por método | SonarQube |
| Duplicação de código | ≤ 3% | SonarQube |
| Code review | ≥ 1 approval (2 para mudança crítica) | GitLab MR settings |
| OpenAPI spec | Válida e atualizada (APIs REST) | `ci-hooks/openapi-validate.sh` |
| Documentação | README + changelog atualizados | `ci-hooks/pre-pr-check.sh` |

## Estrutura

```
├── governance/          Modelo operacional, métricas, processos, exceções
├── .github/instructions/           Padrões obrigatórios (quality gates, guardrails, API, testes, segurança)
├── ci-hooks/            Scripts de validação para CI/CD e automação local
├── scripts/             Automações de sync, validação e métricas DORA
├── templates/           Templates para novos serviços (backend Java, React, Angular, Flutter, ADR)
└── .github/
  ├── agents/          Agents de AI ativos no workspace
  ├── hooks/           Hooks nativos do workspace/Copilot
  ├── instructions/    Instruções por stack e concern
  ├── prompts/         Prompts e artefatos auxiliares
  └── skills/          Skills task-oriented consumidas pelos agents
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
- [.github/instructions/quality-gates.md](.github/instructions/quality-gates.md) — quality gates
- [.github/instructions/guardrails.md](.github/instructions/guardrails.md) — regras invioláveis
