# Quality Gates

Metas numéricas obrigatórias para promoção de código entre ambientes. Todo serviço deve cumprir estes gates para ser promovido a produção.

## Cobertura de testes

| Tipo de teste | Meta mínima | Enforcement |
|---------------|-------------|-------------|
| Unitário | ≥ 70% do total de testes | SonarQube + CI |
| Integração | ≥ 20% do total de testes | SonarQube + CI |
| E2E / contrato | ≥ 10% do total de testes | SonarQube + CI |
| **Cobertura total** | **≥ 90%** | **SonarQube + CI — bloqueante** |

- Cobertura medida por linha (line coverage)
- Ferramentas por stack:
  - Java: JaCoCo
  - Node.js/TypeScript: Istanbul/nyc
  - Python: coverage.py + pytest-cov
- Exceções de cobertura (não contam para o cálculo): DTOs puros, classes de configuração, main class, código gerado automaticamente
- Código novo deve ter cobertura ≥ 90% (delta coverage)

## Segurança — Fortify (SAST/SCA)

| Severidade | Meta | SLA de remediação | Enforcement |
|------------|------|-------------------|-------------|
| Crítica | 0 findings | 24 horas | CI — bloqueante |
| Alta | 0 findings | 72 horas | CI — bloqueante |
| Média | 0 findings | 1 semana | CI — bloqueante |
| Baixa | Acompanhar | Próximo sprint | Dashboard — não bloqueante |
| Informacional | Acompanhar | Backlog | Dashboard — não bloqueante |

- Supressões de falso positivo devem ser documentadas e aprovadas por DevSecOps
- Scan executado em toda PR e no pipeline de release

## Qualidade de código — SonarQube

| Métrica | Meta | Enforcement |
|---------|------|-------------|
| Complexidade ciclomática | ≤ 10 por método | SonarQube — bloqueante |
| Duplicação de código | ≤ 3% | SonarQube — bloqueante |
| Code smells | 0 novos (classificação A) | SonarQube — bloqueante |
| Bugs | 0 novos | SonarQube — bloqueante |
| Vulnerabilidades SonarQube | 0 novas | SonarQube — bloqueante |
| Debt ratio | ≤ 5% | SonarQube — alerta |

## Documentação de APIs

| Requisito | Meta | Enforcement |
|-----------|------|-------------|
| Spec OpenAPI 3.0+ | Obrigatória para toda API REST | Hook `openapi-validate.sh` — bloqueante |
| Spec atualizada | Refletir 100% dos endpoints | Code review — bloqueante |
| Exemplos de request/response | Obrigatório para endpoints críticos | Code review — recomendado |

## Code review

| Requisito | Meta | Enforcement |
|-----------|------|-------------|
| Aprovações para mudanças normais | ≥ 1 reviewer | GitLab merge rules |
| Aprovações para mudanças críticas | ≥ 2 reviewers (incluindo owner do domínio) | GitLab merge rules |
| SLA de review — mudanças normais | ≤ 4 horas | Métrica de acompanhamento |
| SLA de review — hotfixes | ≤ 1 hora | Métrica de acompanhamento |
| PR description | Template preenchido com risco e evidência | Hook `pr-description-check.sh` |

## Definição de mudança crítica

Uma mudança é classificada como **crítica** quando atende a **qualquer** dos seguintes critérios:

- Toca em dados PCI, PII ou dados sensíveis regulados
- Altera lógica de autenticação ou autorização
- Modifica infraestrutura (pipelines CI/CD, Dockerfiles, configuração de cloud)
- Está em domínio core banking ou de alta criticidade de negócio
- Altera mais de 500 linhas de código
- Impacta mais de 3 serviços ou componentes

## Pipeline — gates por estágio

```
build → lint → test → coverage-gate → fortify-gate → sonar-gate → review → deploy-staging → deploy-prod
```

| Estágio | Gate | Bloqueante |
|---------|------|------------|
| Build | Compilação sem erros | Sim |
| Lint | 0 violações de lint | Sim |
| Test | 100% dos testes passando | Sim |
| Coverage | ≥ 90% cobertura total | Sim |
| Fortify | 0 findings C/H/M | Sim |
| SonarQube | Quality gate "passed" | Sim |
| Review | Aprovações mínimas | Sim |
| Deploy staging | Smoke tests passando | Sim |
| Deploy prod | Release readiness checklist ✓ | Sim |

## Exceções

- Exceções aos quality gates devem seguir o processo documentado em `governance/exception-process.md`
- Toda exceção requer aprovação de Engineering Enablement + DevSecOps
- Exceções têm validade máxima de 30 dias e devem ser reavaliadas

## Logging e Observabilidade

| Requisito | Meta | Enforcement |
|-----------|------|-------------|
| Formato JSON estruturado (single-line) | 100% dos logs | Hook `logging-standards-check.sh` — bloqueante |
| Campos Splunk CIM presentes | timestamp, level, service, traceId, environment | Hook `logging-standards-check.sh` — bloqueante |
| Dynatrace context propagation | `dt.trace_id` presente nos logs | Code review — bloqueante |
| Sem `System.out.println` / `console.log` / `print()` | 0 ocorrências em código de produção | Lint + Hook `logging-standards-check.sh` — bloqueante |
| Sem dados sensíveis em logs | 0 ocorrências (PII, PCI, tokens, senhas) | Fortify + skill `logging-sensitive-data-check` — bloqueante |
| Taxonomia de eventos | `event.category` em logs de negócio | Code review — recomendado |
| Tamanho por evento | ≤ 10 KB | Code review — recomendado |
| Frontend — Dynatrace RUM | Habilitado em aplicações web/mobile | Code review — bloqueante |
| Frontend — Error tracking | Erros capturados e enviados para Dynatrace | Code review — bloqueante |

## Frontend — Quality Gates

### Performance

| Métrica | Meta | Enforcement |
|---------|------|-------------|
| Bundle principal (gzip) | ≤ 200 KB | Hook `frontend-performance-check.sh` — bloqueante |
| Largest Contentful Paint (LCP) | ≤ 2.5s | Lighthouse CI — bloqueante |
| First Input Delay (FID) | ≤ 100ms | Lighthouse CI — alerta |
| Cumulative Layout Shift (CLS) | ≤ 0.1 | Lighthouse CI — alerta |
| Lighthouse Performance | ≥ 90 | Lighthouse CI — bloqueante |
| Lighthouse Best Practices | ≥ 90 | Lighthouse CI — bloqueante |

### Acessibilidade

| Métrica | Meta | Enforcement |
|---------|------|-------------|
| Violações axe-core | 0 | Hook `accessibility-check.sh` — bloqueante |
| Lighthouse Accessibility | ≥ 90 | Lighthouse CI — bloqueante |
| Contraste texto normal | ≥ 4.5:1 | axe-core + code review |
| Contraste texto grande | ≥ 3:1 | axe-core + code review |
| Touch targets | ≥ 44×44px (web), ≥ 48×48dp (Flutter) | Code review |

### Design System

| Métrica | Meta | Enforcement |
|---------|------|-------------|
| Componentes com Storybook | 100% | Hook `storybook-check.sh` — bloqueante |
| Stories por componente | ≥ 3 | Hook `storybook-check.sh` — alerta |
| Visual regression (Chromatic) | 0 diffs não-revisados | Chromatic CI — bloqueante |
| Tokens hardcoded | 0 | Hook `design-token-check.sh` — bloqueante |
| Paridade cross-framework | 100% (componentes publicados) | Code review |

### Cobertura de testes frontend

| Tipo de teste | Meta | Ferramentas |
|---------------|------|-------------|
| Unitário (componentes) | ≥ 80% | RTL (React), Spectator (Angular), widget tests (Flutter) |
| Visual regression | 100% componentes DS | Chromatic (web), golden_toolkit (Flutter) |
| Acessibilidade | 100% páginas | axe-core, pa11y |
| E2E | Fluxos críticos | Cypress / Playwright |

## Referências

- `.github/instructions/testing-strategy.md` — estratégia detalhada de testes
- `.github/instructions/secure-coding.md` — práticas de codificação segura
- `.github/instructions/api-standards.md` — padrões de API e OpenAPI
- `.github/instructions/code-review-standards.md` — padrão de code review
- `governance/exception-process.md` — processo de exceção
