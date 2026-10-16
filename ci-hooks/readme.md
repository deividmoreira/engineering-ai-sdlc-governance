# Hooks

Hooks são pontos de automação reutilizáveis a nível de projeto que podem ser copiados para repositórios de produto e conectados a workflows locais, scripts de build ou checkpoints de agentes AI.

## Inventário de hooks

| Hook | Propósito | Momento | Bloqueante |
|------|-----------|---------|------------|
| `pre-pr-check.sh` | Compilação, lint, testes, secrets, README | Pre-PR | Sim |
| `validate-no-secrets.sh` | Detecta secrets em código e configuração | Pre-commit / Pre-PR | Sim |
| `coverage-gate.sh` | Verifica cobertura ≥ 90% | Merge-gate | Sim |
| `fortify-gate.sh` | Verifica 0 findings Fortify C/H/M | Merge-gate | Sim |
| `logging-standards-check.sh` | Verifica logging estruturado compatível com Splunk/Dynatrace | Pre-PR / Merge-gate | Sim |
| `openapi-validate.sh` | Valida existência e sintaxe da spec OpenAPI | Merge-gate | Sim (APIs REST) |
| `lint-check.sh` | Lint por stack (Checkstyle/ESLint/Ruff) | Pre-PR / Merge-gate | Sim |
| `pr-description-check.sh` | Valida PR description contra template | Merge-gate | Sim |
| `release-readiness-check.sh` | Verifica prontidão para release (README, runbook, ADR, OpenAPI, cobertura) | Release-gate | Sim |
| `design-token-check.sh` | Detecta valores hardcoded (cores hex, px, font-family, !important) | Pre-commit / Pre-PR / Merge-gate | Sim |
| `accessibility-check.sh` | Valida acessibilidade via axe-core (web) ou Semantics (Flutter) | Merge-gate | Sim |
| `storybook-check.sh` | Verifica existência de stories, autodocs e mínimo 3 stories por componente | Merge-gate | Sim |
| `frontend-performance-check.sh` | Valida bundle size, Lighthouse CI e dependências não-utilizadas | Merge-gate | Sim |
| `telemetry-evidence-check.sh` | Sinaliza (sem bloquear) evidência de telemetria de uso de IA (`.1flow/metrics/*.json`, schema 1.0) no diff do MR | Merge-gate | Não (informativo, `allow_failure`) |

## Quando executar cada hook

```
Desenvolvimento local:
  pre-commit ──→ validate-no-secrets.sh + design-token-check.sh

Abertura de PR:
  pre-PR ──────→ pre-pr-check.sh (compila, testa, verifica secrets, README e logging)

Merge gate (CI job na PR):
  lint ────────→ lint-check.sh
  coverage ────→ coverage-gate.sh
  logging ─────→ logging-standards-check.sh
  security ────→ fortify-gate.sh + validate-no-secrets.sh
  api docs ────→ openapi-validate.sh
  pr desc ─────→ pr-description-check.sh

Release gate (antes de deploy para produção):
  readiness ───→ release-readiness-check.sh

Frontend gate (projetos com componentes UI):
  tokens ──────→ design-token-check.sh
  a11y ────────→ accessibility-check.sh
  storybook ───→ storybook-check.sh
  performance ─→ frontend-performance-check.sh
```

## Como integrar

### 1. Copiar para o repositório de produto
```bash
cp ci-hooks/*.sh <repo-alvo>/ci-hooks/
chmod +x <repo-alvo>/ci-hooks/*.sh
```

### 2. Configurar no GitLab CI
```yaml
pre-pr-check:
  stage: validate
  script:
    - bash ci-hooks/pre-pr-check.sh
  rules:
    - if: $CI_PIPELINE_SOURCE == "merge_request_event"

logging-standards:
  stage: quality
  script:
    - bash ci-hooks/logging-standards-check.sh
  rules:
    - if: $CI_PIPELINE_SOURCE == "merge_request_event"

coverage-gate:
  stage: quality
  script:
    - bash ci-hooks/coverage-gate.sh
  rules:
    - if: $CI_PIPELINE_SOURCE == "merge_request_event"

telemetry-evidence-check:
  stage: quality
  script:
    - bash ci-hooks/telemetry-evidence-check.sh
  allow_failure: true
  rules:
    - if: $CI_PIPELINE_SOURCE == "merge_request_event"
```

`telemetry-evidence-check.sh` é deliberadamente informativo (`allow_failure: true`, e o próprio script sempre retorna exit 0) — ver
[docs/adr/0009-instalacao-verificavel-de-hooks.md](../docs/adr/0009-instalacao-verificavel-de-hooks.md). Ele nunca bloqueia merge,
nunca lê transcript de chat, e não prova completude/autenticidade da coleta local — apenas sinaliza se há (ou não) evidência
versionada de telemetria no diff do MR.

### 3. Configurar como pre-commit (local)
```bash
# .git/hooks/pre-commit
#!/bin/bash
bash ci-hooks/validate-no-secrets.sh
bash ci-hooks/design-token-check.sh  # projetos frontend (React/Angular/Flutter)
```

## Pré-requisitos

- Bash 4.0+
- Python 3.x (para `openapi-validate.sh` — validação de YAML/JSON)
- Ferramentas de teste e lint instaladas conforme a stack

## Referências

- `.github/instructions/quality-gates.md` — metas numéricas e gates de CI
- `.github/instructions/guardrails.md` — regras invioláveis e enforcement
- `.github/instructions/branching-pr-policy.md` — template de PR e quality gates
