---
name: slo-design
description: Guia a definição de SLOs para um serviço, derivando SLIs relevantes, metas realistas, error budget policy e alertas de burn rate
version: 1.0.0
appliesTo:
  - Multi-stack
  - Backend
  - Operations
---

# Skill: SLO Design

## Quando aplicar esta skill

Use esta skill ao definir SLOs para um serviço novo, revisar SLOs existentes, ou ajudar a criar a Error Budget Policy. Referência: `.github/instructions/slo-governance.md`.

---

## Instrução 1 — Entender o serviço e sua criticidade

Antes de derivar SLOs, coletar contexto:

```
Para [nome-do-serviço], identifique:

1. Tipo de serviço:
   - API REST síncrona / BFF / gateway
   - Processamento assíncrono / mensageria
   - Batch / scheduled job
   - Serviço de dados / relatórios

2. Criticidade para o negócio:
   - Crítico: path de pagamento, autenticação, dados financeiros
   - Importante: APIs de produto, BFFs, notifications
   - Suporte: admin panels, relatórios, internal tools

3. SLA externo existente?
   - SLA com cliente/produto: ______%
   - Penalidades por violação: ______

4. Volume atual:
   - Requisições/dia: ______
   - Pico: ______

5. Dependências críticas do serviço que limitam seu SLO:
   - [serviço A] — SLO: _____%
   - [serviço B] — SLO: _____%
```

**Regra**: SLOs nunca podem ser mais rígidos do que o produto das disponibilidades das dependências críticas.

---

## Instrução 2 — Derivar SLIs relevantes

Com base no tipo de serviço, sugerir SLIs:

### Para APIs REST síncronas

| SLI | Como medir | Por que importa |
|-----|-----------|-----------------|
| Disponibilidade | `(total_requests - 5xx) / total_requests` | Indica se o serviço está respondendo |
| Latência p99 | percentil 99 de `http_request_duration_seconds` | Experiência do usuário no pior caso |
| Latência p95 | percentil 95 | Experiência típica do usuário avançado |
| Taxa de erros | `5xx / total_requests` | Proporção de falhas visíveis ao cliente |

```promql
# Prometheus — disponibilidade
sum(rate(http_requests_total{job="meu-servico",code!~"5.."}[5m]))
/
sum(rate(http_requests_total{job="meu-servico"}[5m]))

# Latência p99
histogram_quantile(0.99, rate(http_request_duration_seconds_bucket{job="meu-servico"}[5m]))
```

### Para serviços de mensageria

| SLI | Como medir |
|-----|-----------|
| Taxa de processamento | `mensagens_acked / mensagens_recebidas` |
| Latência de entrega | `timestamp_consumo - timestamp_publicacao` |
| DLQ ratio | `dlq_count / total_count` |

### Para batch jobs

| SLI | Como medir |
|-----|-----------|
| Taxa de sucesso | `jobs_success / total_jobs` |
| Freshness | tempo desde último job bem-sucedido |

---

## Instrução 3 — Definir metas de SLO

**Anti-padrão comum**: definir SLO de 99.9999% ("six nines") sem evidência de que é necessário ou atingível.

**Processo correto**:

1. Verificar os últimos 30 dias de dados reais
2. Identificar a disponibilidade observada atual
3. Definir meta levemente acima da atual (incremental)
4. Alinhar com SLA externo com margem de segurança (SLO deve ser ≥ 0.5% melhor que SLA)

```markdown
# Exemplo: cálculo de error budget

SLO = 99.5%
Error Budget = 100% - 99.5% = 0.5%
Período: 30 dias = 43.200 minutos
Budget em minutos: 43.200 × 0.005 = 216 minutos/mês ≈ 3.6 horas/mês
```

**Template de SLO para `docs/slo.md`**:

```yaml
service: [nome-do-servico]
squad: [squad-owner]
criticidade: [critico | importante | suporte]
versao: 1.0.0
revisao: [data]

slos:
  - name: Disponibilidade
    sli: successful_rate
    window: rolling_30d
    target: 99.5%
    error_budget: 0.5%
    notas: Exclui manutenções agendadas com aviso ≥ 24h

  - name: Latência p99
    sli: http_request_duration_p99
    window: rolling_7d
    target: 500ms
    notas: Medido no servidor (não inclui latência de rede)

sla_externo: 99.0%
margem_seguranca: 0.5%
```

---

## Instrução 4 — Error Budget Policy

Toda definição de SLO deve ser acompanhada de uma Error Budget Policy que define comportamento quando o budget é consumido:

```markdown
# Error Budget Policy — [Nome do Serviço]

## Budget > 50% restante
Operação normal.

## Budget entre 25% e 50%
- Revisar backlog de confiabilidade
- Alocar 20% da sprint para confiabilidade

## Budget < 25%
- Feature freeze parcial — 50% da sprint para confiabilidade
- Postmortem de qualquer incidente

## Budget em 0% (SLO violado)
- Feature freeze total
- Escalação para Engineering Manager
- Postmortem obrigatório em 48h
- Retorno ao desenvolvimento somente após SLO estável por 72h
```

---

## Instrução 5 — Alertas de burn rate

Alertas de burn rate são superiores a alertas de threshold porque detectam problemas antes que o budget seja esgotado:

```yaml
# Exemplo: alertas multi-janela (recomendado pelo SRE Book do Google)
alertas:
  - name: "Alta taxa de consumo do error budget (P1)"
    condicao: |
      burn_rate_1h > 14.4 AND burn_rate_5m > 14.4
    window: 1h | 5m
    severidade: critico (PagerDuty P1)
    interpretacao: >
      Budget será totalmente consumido em < 2h se mantida essa taxa.
      Agir imediatamente.

  - name: "Consumo acelerado do error budget (P2)"
    condicao: |
      burn_rate_6h > 6 AND burn_rate_30m > 6
    window: 6h | 30m
    severidade: alto
    interpretacao: >
      Budget será consumido em < 5h. Investigar causa.

  - name: "Consumo moderado detectado"
    condicao: burn_rate_24h > 3
    window: 24h
    severidade: aviso
    interpretacao: >
      Consumo acima do sustentável. Monitorar com atenção.
```

**Fórmula de burn rate**:
$$\text{burn\_rate} = \frac{\text{taxa\_de\_erro\_atual}}{\text{taxa\_de\_erro\_budget}}$$

Exemplo: SLO 99.5% → budget = 0.5%. Se taxa atual de erros = 5%, burn rate = 5/0.5 = 10x.

---

## Checklist de SLO completo

```
[ ] SLIs definidos baseados no tipo de serviço
[ ] Metas baseadas em dados históricos (não aspiracionais)
[ ] SLO mais rígido que SLA externo por ≥ 0.5%
[ ] SLO não mais rígido que dependências permitem
[ ] Error budget calculado explicitamente
[ ] Error budget policy documentada (4 níveis)
[ ] Alertas de burn rate configurados (multi-janela)
[ ] Runbooks linkados nos alertas
[ ] docs/slo.md criado e commitado
[ ] Revisão trimestral agendada
```

---

## Referências

- `.github/instructions/slo-governance.md` — política completa
- `.github/instructions/observability.md` — métricas RED e instrumentação
- `.github/instructions/guardrails.md` — GR-OPS-02, GR-OPS-06
- Google SRE Book — Cap. 4 e 5 (SLOs e Error Budgets)
