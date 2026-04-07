# Framework de Métricas de Engenharia

Catálogo mestre de métricas de engenharia que orienta decisões sobre qualidade, delivery, eficiência e uso de IA. Cada métrica tem definição precisa, fórmula, meta e fonte de dados.

> Para definições DORA detalhadas e metas por nível, ver `governance/dora-baselines.md`.
> Para métricas de adoção de assets de governança, ver `governance/adoption-metrics.md`.

---

## 1. Métricas DORA — Software Delivery Performance

Baseado no modelo DORA 2025 (5 métricas). Medem throughput e estabilidade do processo de entrega.

| Métrica | O que mede | Fórmula | Meta corporativa | Fonte |
|---------|------------|---------|-----------------|-------|
| **Deployment Frequency** | Com que frequência entregamos em produção | Deployments/semana por serviço | ≥ 1/semana (High) | GitLab pipelines |
| **Lead Time for Changes** | Tempo de commit até produção | `deploy_timestamp - commit_timestamp` (mediana) | ≤ 1 dia (High) | GitLab API |
| **Change Failure Rate** | % de deploys que causam incidente | `incidentes / total_deploys × 100` | ≤ 15% (High) | GitLab + incident system |
| **Failed Deployment Recovery Time** | Tempo de recuperação de falha de deploy | `resolved_timestamp - incident_timestamp` (mediana) | ≤ 1 dia (High) | Incident management |
| **Deployment Rework Rate** | % de deploys que são hotfix/rollback não planejados | `rework_deploys / total_deploys × 100` | ≤ 5% | GitLab tags/labels |

**Coleta**: `scripts/collect-dora-metrics.sh` — executa mensalmente via CI scheduled job.

---

## 2. Métricas de Qualidade de Código

| Métrica | Meta | Frequência | Ferramenta | Guardrail |
|---------|------|------------|-----------|-----------|
| Cobertura de testes total | ≥ 90% | Por PR | JaCoCo / Istanbul / coverage.py | GR-QUA-01 |
| Complexidade ciclomática (média) | ≤ 10 | Semanal | SonarQube | GR-QUA-03 |
| Duplicação de código | ≤ 3% | Semanal | SonarQube | GR-QUA-05 |
| Findings Fortify C/H/M | 0 por serviço | Por PR | Fortify SSC | GR-SEC-02 |
| Findings novos por sprint | Tendência decrescente | Quinzenal | Fortify SSC | — |
| Code smells novos | 0 | Por PR | SonarQube | — |
| Testes flaky | ≤ 2% | Mensal | CI/CD reports | — |

---

## 3. Métricas de Uso de IA

Medem a adoção, qualidade e compliance do uso de ferramentas de IA no desenvolvimento.

| Métrica | Definição | Meta | Frequência | Fonte |
|---------|-----------|------|------------|-------|
| **AI acceptance rate** | % de sugestões AI aceitas sem modificação sobre total mostrado | ≥ 60% | Mensal | Telemetria Copilot (se disponível) |
| **AI rework rate** | % de commits que modificam código originalmente aceito de AI em < 24h | ≤ 15% | Mensal | GitLab blame + timestamp |
| **Hook bypass rate** | % de pushes com `--no-verify` sobre total de pushes | ≤ 2% | Mensal | Git server hooks / CI audit |
| **AI guardrail violations** | Número de GR-AI-01..04 violados por sprint | 0 por sprint | Por sprint | CI pipeline logs |
| **AI tools fora do catálogo** | Ferramentas detectadas pelo `ai-tool-check.sh` não no catálogo | 0 | Por PR | Hook output |
| **Developer AI NPS** | Net Promoter Score de desenvolvedores sobre ferramentas AI | ≥ 30 | Trimestral | Survey |
| **PR lead time (com AI)** | Lead time de PRs onde developer usa AI tools vs. não usa | Referência | Mensal | GitLab API + label |
| **Skill invocations / mês** | Invocações de cada skill/agent de governance | ≥ 50 por skill ativa | Mensal | Telemetria de agente |

---

## 4. Métricas de Processo

| Métrica | Definição | Meta | Frequência | Fonte |
|---------|-----------|------|------------|-------|
| PR lead time (review) | Tempo de open até primeiro review | ≤ 4 horas | Semanal | GitLab MR Analytics |
| PR lead time (merge) | Tempo de open até merge | ≤ 24 horas | Semanal | GitLab MR Analytics |
| PR cycle time | Tempo de first commit até merge | ≤ 3 dias | Semanal | GitLab API |
| Review rounds por PR | Rounds de review antes de aprovação | ≤ 2 | Mensal | GitLab MR Analytics |
| Backlog aging | % de issues > 30 dias sem atualização | ≤ 10% | Mensal | GitLab Issues |
| Hotfix ratio | % de releases que são hotfixes não planejados | ≤ 10% | Mensal | GitLab tags |

---

## 5. Métricas de Frontend / Design System

| Métrica | Meta | Frequência | Ferramenta | Guardrail |
|---------|------|------------|-----------|-----------|
| Lighthouse Performance | ≥ 90 | Por deploy | Lighthouse CI | GR-FDS-05 |
| Lighthouse Accessibility | ≥ 90 | Por deploy | Lighthouse CI | GR-FDS-02 |
| Bundle size principal (gzip) | ≤ 200 KB | Por PR | Bundlesize / webpack-bundle-analyzer | GR-FDS-05 |
| axe-core violations | 0 | Por PR | axe-core / accessibility-check.sh | GR-FDS-02 |
| Storybook coverage | 100% componentes DS | Por PR | storybook-check.sh | GR-FDS-03 |
| Visual regression diffs | 0 não-revisados | Por PR | Chromatic / golden_toolkit | GR-FDS-04 |
| Tokens hardcoded | 0 | Por commit | design-token-check.sh | GR-FDS-01 |

---

## 6. Métricas de Adoção de Governança

| Métrica | Meta | Frequência | Fonte |
|---------|------|------------|-------|
| Repos com hooks instalados | ≥ 90% dos repos ativos | Mensal | GitLab API |
| Repos com instructions configuradas | ≥ 80% dos repos ativos | Mensal | GitLab API |
| Skills com zero execuções (30 dias) | 0 | Mensal | Telemetria do agente |
| Agents ativos por squad | ≥ 3 (reviewer, tester, security) | Trimestral | Config repos |
| Skills em Draft > 60 dias | 0 | Mensal | CATALOG.md |
| Exceções de guardrail ativas | ≤ 3 por domínio | Mensal | exception-process.md |
| Tempo médio de aprovação de skill | ≤ 5 dias úteis | Mensal | GitLab MR analytics |

---

## 7. Métricas de Segurança e Compliance

| Métrica | Meta | Frequência | Fonte |
|---------|------|------------|-------|
| Findings Fortify críticos/altos sem remediação | 0 | Diário | Fortify SSC |
| SLA de remediação C (24h) cumprido | 100% | Semanal | Fortify SSC |
| SLA de remediação H (72h) cumprido | 100% | Semanal | Fortify SSC |
| Dependências com CVE crítico não-mitigado | 0 | Por PR | Fortify SCA / Sonatype |
| Secrets detectados pre-commit | 0 chegam ao remoto | Contínuo | validate-no-secrets.sh + GitLab |
| Exceções de guardrail de segurança ativas | ≤ 1 por serviço | Mensal | exception-process.md |

---

## Cadência e collection

```
Contínuo (por commit/PR):
  ├── cobertura, lint, Fortify, SonarQube (CI pipeline)
  ├── design-token-check, accessibility-check (hooks)
  └── ai-tool-check, validate-no-secrets (pre-commit)

Semanal:
  ├── Dashboard: cobertura média, PR lead time, Fortify trends
  └── scripts/collect-dora-metrics.sh (scheduled GitLab CI job)

Mensal:
  ├── Adoção de governança (hooks, instructions, agents)
  ├── Métricas de AI usage (acceptance rate, rework rate, bypass rate)
  └── Review: Engineering Enablement → times

Trimestral:
  ├── Developer AI NPS survey
  ├── DORA performance review (deployment freq, lead time, CFR)
  └── Apresentação de métricas para Engineering Leadership

Semestral:
  └── Revisão estratégica de assets + deprecação + roadmap
```

---

## Dashboard recomendado

Estrutura sugerida para dashboard central (GitLab / Grafana / DataStudio):

```
┌─────────────────────────────────────────────────────────┐
│  ENGINEERING METRICS DASHBOARD                          │
├─────────────────┬───────────────┬───────────────────────┤
│  DORA           │  QUALIDADE    │  AI USAGE             │
│  Deploy Freq ↑  │  Coverage %   │  Acceptance Rate      │
│  Lead Time ↓    │  Complexity   │  Rework Rate          │
│  CFR ↓          │  Fortify C/H  │  Bypass Rate          │
│  Recovery ↓     │  Duplication  │  Tool violations      │
├─────────────────┴───────────────┴───────────────────────┤
│  FRONTEND       │  ADOÇÃO       │  SEGURANÇA            │
│  Lighthouse     │  Hooks %      │  CVEs ativos          │
│  Bundle size    │  Skills usage │  Secrets detectados   │
│  a11y violations│  NPS dev      │  Exceções ativas      │
└─────────────────┴───────────────┴───────────────────────┘
```

---

## Alertas automáticos

| Condição | Ação | Responsável |
|----------|------|-------------|
| Hook bypass rate > 5% | Alert para Engineering Enablement | Platform Eng |
| AI rework rate > 20% | Review de práticas de AI no squad | Eng Enablement |
| Deployment Frequency cai > 50% | Investigação de bloqueios no SDLC | Tech Lead |
| Cobertura média < 85% | Plano de ação em 2 sprints | Squad + Eng Enablement |
| CFR > 20% | Root cause analysis obrigatório | Release Manager |

---

## Referências

- `governance/dora-baselines.md` — definições DORA detalhadas e histórico
- `governance/adoption-metrics.md` — métricas de adoção de assets (detalhe)
- `governance/ai-governance.md` — política de uso de IA
- `scripts/collect-dora-metrics.sh` — script de coleta automática
- DORA 2025 State of AI-assisted Software Development
- DORA AI Capabilities Model (2025) — Google Cloud
