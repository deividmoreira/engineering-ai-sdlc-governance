# Adoption Metrics

## Objetivo

Medir a adoção e eficácia dos assets de governança (skills, agents, hooks, standards, instructions) para garantir que estão entregando valor real e identificar oportunidades de melhoria.

---

## Métricas de adoção

| Métrica | Meta | Frequência | Fonte |
|---------|------|------------|-------|
| Repositórios com skills instaladas | ≥ 80% dos repos ativos | Mensal | GitLab API |
| Execuções por skill/mês | ≥ 50 por skill ativa | Mensal | Telemetria do agente |
| Taxa de aceitação de sugestões | ≥ 70% | Mensal | Telemetria do agente |
| Skills com zero execuções (30 dias) | 0 | Mensal | Telemetria do agente |
| Agents ativos por squad | ≥ 3 (reviewer, tester, security) | Trimestral | Config repos |

## Métricas de impacto

| Métrica | Meta | Frequência | Fonte |
|---------|------|------------|-------|
| Cobertura de testes (média) | ≥ 90% | Semanal | JaCoCo / Istanbul / coverage.py |
| PR lead time (merge) | ≤ 24h | Semanal | GitLab MR analytics |
| Findings Fortify C/H/M recorrentes | Redução ≥ 30% trimestral | Trimestral | Fortify SSC |
| Findings novos por sprint | Tendência decrescente | Quinzenal | Fortify SSC |
| Taxa de override manual de hooks | ≤ 5% | Mensal | Pipeline logs |
| Testes flaky | ≤ 2% do total | Mensal | CI/CD reports |
| Complexidade média (SonarQube) | ≤ 10 | Mensal | SonarQube |
| Duplicação de código | ≤ 3% | Mensal | SonarQube |

## Métricas de governança

| Métrica | Meta | Frequência | Fonte |
|---------|------|------------|-------|
| Skills em estado Draft > 60 dias | 0 | Mensal | CATALOG.md |
| Skills Deprecated sem sucessora | 0 | Mensal | CATALOG.md |
| Exceções de guardrail ativas | ≤ 3 por domínio | Mensal | exception-process.md |
| Tempo médio de aprovação de skill | ≤ 5 dias úteis | Mensal | GitLab MR analytics |

---

## Dimensões de análise

- **Por squad**: identificar squads com baixa adoção para suporte direcionado
- **Por domínio**: comparar adoção entre domínios de negócio
- **Por stack**: Java vs Node.js vs Python — identificar gaps de skill por stack
- **Por fase SDLC**: discovery vs build vs test vs release — identificar fases menos cobertas

## Métricas DORA

> Definição completa em `governance/dora-baselines.md`. Metas corporativas: meta High em todos os indicadores.

| Métrica DORA | Meta (High) | Meta (Elite) | Frequência | Fonte |
|---|---|---|---|---|
| Deployment Frequency | ≥ 1/semana | ≥ 1/dia | Semanal | GitLab Deployments API |
| Lead Time for Changes | ≤ 24h | ≤ 1h | Semanal | GitLab MR Analytics |
| Change Failure Rate | ≤ 15% | ≤ 5% | Mensal | Issues label `incident` |
| Failed Deployment Recovery Time | ≤ 24h | ≤ 1h | Mensal | GitLab Deployments + Issues |
| Deployment Rework Rate | ≤ 10% | ≤ 2% | Mensal | Commits em hotfix branches |

**Coleta automatizada**: `ci-hooks/collect-metrics.sh` via GitLab API

## Métricas de uso de IA

| Métrica | Meta | Frequência | Fonte |
|---------|------|------------|-------|
| Taxa de aceitação de sugestões Copilot | ≥ 30% | Mensal | GitHub Copilot telemetria |
| Taxa de retrabalho em código AI-assisted | ≤ 15% | Mensal | Git blame + PR annotations |
| Bypass de hooks por AI code | ≤ 0% | Mensal | Pipeline CI logs |
| Violações GR-AI detectadas | 0 | Contínuo | `ai-tool-check.sh` logs |
| Developers com training AI completed | ≥ 100% | Trimestral | LMS / onboarding tracking |
| Skills de IA invocadas por sprint | ≥ 5 por squad | Quinzenal | Copilot chat telemetria |

## Métricas de frontend / Design System

| Métrica | Meta | Frequência | Fonte |
|---------|------|------------|-------|
| Lighthouse Performance Score | ≥ 90 | Por release | Lighthouse CI |
| Bundle size principal (gzip) | ≤ 200 KB | Por build | Webpack analyzer / esbuild |
| axe-core violations (WCAG AA) | 0 | CI contínuo | `accessibility-check.sh` |
| Cobertura Storybook (componentes) | ≥ 80% | Quinzenal | `storybook-check.sh` |
| Regressões visuais detectadas | 0 não aprovadas | Por PR | Chromatic |
| Tokens hardcoded detectados | 0 | Pre-commit | `design-token-check.sh` |
| Paridade cross-framework | 100% componentes core | Mensal | Audit manual + visual diff |

## Ferramentas de coleta

| Ferramenta | O que mede |
|------------|-----------|
| JaCoCo | Cobertura Java |
| Istanbul/nyc | Cobertura Node.js/TypeScript |
| coverage.py | Cobertura Python |
| Fortify SSC | SAST/SCA findings e tendências |
| SonarQube | Complexidade, duplicação, code smells |
| GitLab MR Analytics | PR lead time, review cycles |
| Pipeline CI/CD logs | Execução de hooks, override rate |
| `ci-hooks/collect-metrics.sh` | DORA via GitLab API (automático) |
| GitHub Copilot telemetria | Aceitação de sugestões, uso por developer |
| Lighthouse CI | Performance score, Core Web Vitals |
| Chromatic | Regressões visuais do design system |

## Cadência de revisão

| Cadência | Ação |
|----------|------|
| Semanal | Dashboard automático de cobertura e PR lead time |
| Mensal | Review de adoção por squad — Engineering Enablement |
| Trimestral | Review completo com todas as métricas — apresentação para Engineering Leadership |
| Semestral | Revisão estratégica de skills e agents — deprecação de assets sem uso |

## Ações por resultado

- **Baixa adoção (< 50%)**: Workshop + office hours + pair programming
- **Alta taxa de override (> 10%)**: Investigar se hook é muito restritivo ou skill incorreta
- **Skills sem uso (30+ dias)**: Notificar owner. Se 60+ dias: mover para Deprecated
- **Cobertura < 85%**: Plano de ação por squad com deadline de 2 sprints
