# SLO Governance

Definição e gestão de Service Level Objectives para serviços em produção.

---

## Objetivo

Garantir que todo serviço em produção tenha SLOs claramente definidos, monitorados e revisados de forma contínua, como pré-requisito para confiabilidade e maturidade operacional.

---

## Conceitos fundamentais

| Conceito | Definição |
|----------|-----------|
| **SLI** (Service Level Indicator) | Medida quantitativa real de um comportamento do serviço (ex: taxa de erros, latência p99) |
| **SLO** (Service Level Objective) | Meta interna para um SLI em determinado período (ex: ≥ 99.5% de requisições com sucesso em 30 dias) |
| **SLA** (Service Level Agreement) | Acordo externo com penalidades. Deve ser menos rigoroso que o SLO |
| **Error Budget** | Margem de indisponibilidade permitida: `Error Budget = 1 - SLO` |
| **Burn Rate** | Velocidade de consumo do error budget. Burn rate > 1 significa consumo mais rápido que o sustentável |

---

## SLIs obrigatórios por tipo de serviço

### APIs REST / serviços síncronos

| SLI | Fórmula | SLO padrão |
|-----|---------|------------|
| Disponibilidade | `requisições_success / total_requisições` | ≥ 99.5% (rolling 30d) |
| Latência p99 | percentil 99 da latência de resposta | ≤ 500ms |
| Latência p95 | percentil 95 da latência de resposta | ≤ 200ms |
| Taxa de erros | `requisições_5xx / total_requisições` | ≤ 0.5% |

### Serviços de processamento / batch

| SLI | Fórmula | SLO padrão |
|-----|---------|------------|
| Taxa de sucesso | `jobs_success / total_jobs` | ≥ 99% |
| Latência de processamento | tempo até completar job | definir por SLA de negócio |
| Freshness | tempo desde última execução bem-sucedida | ≤ SLA de negócio |

### Serviços assíncronos / mensageria

| SLI | Fórmula | SLO padrão |
|-----|---------|------------|
| Taxa de processamento | `mensagens_processadas / mensagens_recebidas` | ≥ 99.9% |
| Latência de entrega | tempo desde publicação até consumo | ≤ SLA de negócio |
| Dead Letter Queue ratio | `DLQ_messages / total_messages` | ≤ 0.1% |

---

## Processo de definição de SLO

### 1. Identificar SLIs relevantes

Baseado no tipo de serviço e críticidade para o negócio:

- **Crítico** (processamento de pagamento, autenticação): todos os SLIs obrigatórios
- **Importante** (APIs de produto, BFFs): disponibilidade + latência p99
- **Suporte** (APIs internas, batch non-critical): disponibilidade apenas

### 2. Definir metas de SLO

```yaml
# Exemplo de documento SLO — colocar em docs/slo.md de cada serviço
service: pagamento-api
criticidade: crítico
owner: squad-pagamentos

slos:
  - name: Disponibilidade
    sli: successful_requests / total_requests
    window: rolling_30d
    target: 99.5%
    error_budget: 0.5%  # = 3.6h/mês

  - name: Latência p99
    sli: http_request_duration_p99
    window: rolling_7d
    target: 500ms

alertas:
  - name: Error Budget Burn Rate Alto
    condition: burn_rate_1h > 14.4  # consumirá budget em < 2h
    severity: critical
    ação: PagerDuty P1

  - name: Error Budget Burn Rate Moderado
    condition: burn_rate_6h > 6
    severity: warning
    ação: Slack #alertas-[squad]
```

### 3. Implementar métricas

Adicionar ao serviço:

```java
// Spring Boot — métricas RED obrigatórias (Micrometer)
@Bean
MeterRegistryCustomizer<MeterRegistry> metricsCommonTags() {
    return registry -> registry.config()
        .commonTags("service", "pagamento-api", "squad", "pagamentos");
}
```

```yaml
# application.yml — expor métricas
management:
  endpoints:
    web:
      exposure:
        include: health,info,metrics,prometheus
  metrics:
    export:
      prometheus:
        enabled: true
```

### 4. Configurar alertas de Error Budget

Alertas de burn rate são mais eficazes que alertas de threshold:

| Burn Rate | Janela de consumo | Severidade | Ação |
|-----------|-------------------|------------|------|
| > 14.4x | budget gasto em 2h | P1 — crítico | PagerDuty imediato |
| > 6x | budget gasto em 5h | P2 — alto | PagerDuty normal |
| > 3x | budget gasto em 10h | P3 — aviso | Slack squad |
| > 1x | consumo acima do sustentável | Info | Revisão semanal |

### 5. Revisar SLOs

- **Mensal**: verificar tendência de consumo do error budget
- **Trimestral**: validar se metas ainda alinham com expectativas do produto
- **Anual**: renegociar SLAs externos com base nos SLOs observados

---

## Error Budget Policy

```markdown
# Error Budget Policy — [Nome do Serviço]

## Quando error budget > 50% restante
- Operação normal — trabalho de features continua

## Quando error budget entre 25% e 50% restante
- Feature work reduzido — 20% da capacidade da sprint vai para confiabilidade
- Revisão de alertas e runbooks

## Quando error budget < 25% restante
- Feature freeze provisório — foco total em confiabilidade
- Postmortem de qualquer incidente mesmo sem SLO breach
- Review de capstone de confiabilidade com Engineering Lead

## Quando error budget em 0% (SLO violado)
- Feature freeze imediato até SLO recuperado por 72h
- Escalação automática para Engineering Manager
- Obrigatório: postmortem detalhado dentro de 48h
```

---

## Artefatos obrigatórios por serviço

| Artefato | Local | Quando |
|----------|-------|--------|
| `docs/slo.md` | Repositório do serviço | Antes de ir para produção |
| `docs/runbooks/` | Repositório do serviço | Antes de ir para produção |
| Alertas configurados | Plataforma de observabilidade | Antes de ir para produção |
| Error Budget Policy | `docs/slo.md` | Antes de ir para produção |
| Revisão trimestral | Registro no MR | Trimestral |

---

## Integração com guardrails

- **GR-OPS-02**: Observabilidade mínima — pré-requisito para SLOs funcionarem
- **GR-OPS-03**: Runbook obrigatório — complementar ao SLO (o que fazer quando SLO breaches)
- **GR-OPS-04**: Rollback plan — acionado quando error budget critica

Hook de validação: `ci-hooks/slo-definition-check.sh`

---

## Referências

- Google SRE Book — Cap. 4 (Service Level Objectives)
- `governance/dora-baselines.md` — DORA e SLOs são complementares
- `.github/instructions/observability.md` — métricas e logs
- `.github/instructions/guardrails.md` — GR-OPS-02, GR-OPS-03, GR-OPS-06
