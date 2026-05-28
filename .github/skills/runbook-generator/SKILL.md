---
name: runbook-generator
description: Gera runbook operacional completo para um serviço, cobrindo operações rotineiras, troubleshooting, alertas e escalonamento
version: 1.0.0
appliesTo:
  - Multi-stack
  - Operations
---

# Skill: Runbook Generator

## Quando aplicar esta skill

Use esta skill para criar ou atualizar um runbook de serviço. Ativada obrigatoriamente antes de release para produção (GR-OPS-03). Referência: `.github/instructions/guardrails.md` GR-OPS-03.

---

## Instrução 1 — Coletar informações do serviço

```
Para criar o runbook de [nome-do-serviço], responda:

1. Propósito do serviço em 1-2 frases:
2. Squad responsável (nome + canal Slack + PagerDuty):
3. Ambientes: [dev | staging | produção | outros]
4. Dependências críticas: [outros serviços, bancos, filas, APIs externas]
5. Porta de saúde / health check URL:
6. Onde estão os logs: [Elasticsearch index | CloudWatch group | outros]
7. Dashboard de observabilidade (link):
8. Alertas configurados (lista dos principais):
9. Classificação de criticidade: [crítico | importante | suporte]
10. Processo de on-call / plantão: [sim | não | rotativo]
```

---

## Instrução 2 — Estrutura obrigatória do runbook

Gerar o runbook em `docs/runbooks/[nome-do-servico].md`:

```markdown
# Runbook — [Nome do Serviço]

**Squad**: [squad-name]  
**Canal de suporte**: `#[slack-channel]`  
**PagerDuty**: [link ou policy name]  
**Criticidade**: [Crítico | Importante | Suporte]  
**Última revisão**: [YYYY-MM-DD]  
**Versão**: [X.Y.Z]

---

## Visão geral

[Propósito do serviço em 2-3 parágrafos. O que ele faz, para quem, impacto de falha.]

**Dependências críticas**:
- `[serviço-A]` — [o que consome]
- `[banco-de-dados]` — [tipo, pool size]
- `[fila/tópico]` — [nome, o que processa]

---

## URLs e resources

| Recurso | URL / Referência |
|---------|-----------------|
| Health check | `https://[host]/actuator/health` |
| Métricas | `https://[host]/actuator/prometheus` |
| Dashboard | [link Grafana/Datadog] |
| Logs (prod) | [link Kibana/CloudWatch] |
| Repositório | [link GitLab] |
| Pipeline | [link CI/CD] |

---

## Operações rotineiras

### Deploy

```sh
# Verificar pipeline de produção
# O deploy é automatizado via CI/CD — não há deploy manual

# Verificar status após deploy
curl -f https://[host]/actuator/health
```

### Rollback

Consultar `docs/rollback.md` ou skill `rollback-checklist`.

Critério de rollback automático: [definir]

### Monitoramento de saúde

```sh
# Health check básico
curl -s https://[host]/actuator/health | jq '.status'

# Verificar métricas RED
# Acessar dashboard: [link]
```

---

## Alertas e respostas

### [ALERTA-01] Alta taxa de erro (CFR > X%)

**Gatilho**: `http_error_rate_5xx > 5% por 5 minutos`  
**Severidade**: Crítico (P1)  
**Impacto**: [descrição do impacto para o usuário final]

**Diagnóstico**:
```sh
# 1. Verificar logs de erro
kubectl logs -n [namespace] -l app=[serviço] --since=10m | grep ERROR

# 2. Verificar dependências
curl -s https://[host]/actuator/health | jq '.components'

# 3. Verificar últimos deploys
# Acessar pipeline GitLab
```

**Respostas**:
1. [ ] Verificar se deploy recente → se sim, considerar rollback
2. [ ] Checar saúde das dependências (banco, filas, APIs externas)
3. [ ] Verificar recursos (CPU, memória, conexões de banco)
4. [ ] Se não resolvido em 15min → escalonar para Tier 2

---

### [ALERTA-02] Alta latência (p99 > Xms)

**Gatilho**: `http_request_duration_p99 > 500ms por 10 minutos`  
**Severidade**: Alto (P2)

**Diagnóstico**:
```sh
# 1. Identificar endpoints lentos
# Ver dashboard de latência por endpoint

# 2. Verificar slow queries
# [passos específicos da stack]

# 3. Checar pool de conexões
curl -s https://[host]/actuator/metrics/hikaricp.connections.active
```

---

### [ALERTA-03] Serviço down (health check falha)

**Gatilho**: Health check retorna != 200 por 2min  
**Severidade**: Crítico (P1) — Escalonamento imediato

**Resposta imediata**:
1. [ ] Confirmar se é instância única ou todas as réplicas
2. [ ] Verificar eventos do pod: `kubectl describe pod -n [namespace]`
3. [ ] Verificar OOMKilled: `kubectl get events -n [namespace]`
4. [ ] Restart controlado: `kubectl rollout restart deployment/[nome]`
5. [ ] Se não recuperar em 5min → escalonar imediatamente

---

## Escalonamento

| Nível | Quando | Contato | SLA de resposta |
|-------|--------|---------|-----------------|
| L1 — Plantão | Qualquer alerta | PagerDuty rotativo | 15min |
| L2 — Squad | Não resolvido em 30min | Slack `#[canal]` | 30min |
| L3 — Engenheiro sênior | Produto afetado > 1h | [nome + contato] | 1h |
| L4 — Manager | P1 com impacto amplo | [nome + contato] | Imediato |

---

## Troubleshooting comum

### Problema: OOMKilled

**Causa provável**: Consumo de memória acima do limit configurado  
**Solução**:
1. `kubectl describe pod [pod-name] -n [namespace]` → checar "Last State"
2. Checar heap dumps se disponíveis
3. Aumentar memory limit (temporário) + criar issue de investigação

### Problema: Database connection pool exausto

**Causa provável**: Queries lentas ou connection leak  
**Solução**:
1. Ver `hikaricp.connections.active` vs `hikaricp.connections.max`
2. Identificar queries lentas no banco
3. Reiniciar pool se necessário (restart do pod)

### Problema: Mensagens em DLQ acumulando

**Causa provável**: Exceção não tratada no consumer  
**Solução**:
1. Ver logs do consumer nas últimas horas
2. Processar DLQ manualmente após correção
3. Criar incident se acúmulo > [threshold]

---

## Manutenção e janelas de manutenção

- **Janela de manutenção**: [dia/hora permitidos]
- **Comunicação mínima**: 24h de antecedência via `#[canal]`
- **Processo**: criar MR com flag de manutenção + comunicar stakeholders

---

## Histórico de incidentes recentes

| Data | Incidente | Causa raiz | Resolução | PIR |
|------|-----------|------------|-----------|-----|
| [data] | [descrição] | [causa] | [ação] | [link] |

---

## Referências

- `docs/slo.md` — SLOs e error budget
- `docs/architecture.md` — diagrama de sistema
- `.github/instructions/observability.md` — configs de métricas e logs
- `.github/instructions/guardrails.md` GR-OPS-02, GR-OPS-03
```

---

## Instrução 3 — Validar completude do runbook

```
Verificar que o runbook criado contém:

[ ] Squad e canais de contact documentados
[ ] URLs de saúde, métricas e logs listados
[ ] Pelo menos 2 runbooks de alerta documentados (problema + diagnóstico + resposta)
[ ] Tabela de escalonamento (L1-L4 ou equivalente)
[ ] Seção de troubleshooting com os 3 problemas mais comuns
[ ] Processo de manutenção e comunicação
[ ] SLO referenciado (link para docs/slo.md)
[ ] Último review atualizado
```

---

## Referências

- `.github/instructions/slo-governance.md` — SLOs complementam runbooks
- `.github/instructions/guardrails.md` — GR-OPS-02, GR-OPS-03
- `.github/instructions/observability.md` — métricas e logs
- Google SRE Book — Cap. 8 (On-Call) e Cap. 14 (Managing Incidents)
