# DORA Baselines — Definições e Metas Corporativas

Definições precisas das 5 métricas-chave DORA adaptadas ao contexto Fiserv, com fórmulas de cálculo, níveis de performance e planos de ação.

> Baseado em: DORA 2025 State of AI-assisted Software Development + DORA Metrics Four Keys Guide (Jan/2026)

---

## As 5 métricas DORA

### 1. Deployment Frequency

**Definição**: Com que frequência a organização realiza deploys bem-sucedidos para o ambiente de produção (ou equivalente de release para clientes).

**Fórmula**:
```
Deployment Frequency = número de deploys bem-sucedidos para produção / período de tempo
```

**O que conta como deploy válido**:
- Pipeline GitLab CI com stage `deploy-prod` com status `success`
- Qualquer nível de tráfego (incluindo canary/blue-green parcial)
- Exclui: deploys apenas para staging/UAT, rollbacks, infrastructure-only

**Metas por nível**:

| Nível | Meta | Descrição |
|-------|------|-----------|
| **Low** | < 1/mês | Deploy mensal ou menos |
| **Medium** | 1/mês – 1/semana | Deploy semanal |
| **High** | 1/semana – 1/dia | Deploy diário ou quase diário |
| **Elite** | > 1/dia | Múltiplos deploys diários |

**Meta corporativa**: **High** (≥ 1 deploy/semana por serviço)

---

### 2. Lead Time for Changes

**Definição**: Tempo mediano entre um commit de código chegar ao repositório principal e esse commit estar em produção.

**Fórmula**:
```
Lead Time = deploy_timestamp - first_commit_timestamp
Usar MEDIANA (não média) para eliminar outliers
```

**O que medir**:
- Desde o primeiro commit da feature/fix no branch de trabalho
- Até o deploy desse commit em produção
- Incluir tempo de revisão, CI, aprovação e deploy

**Metas por nível**:

| Nível | Meta |
|-------|------|
| **Low** | > 1 mês |
| **Medium** | 1 semana – 1 mês |
| **High** | 1 dia – 1 semana |
| **Elite** | < 1 hora |

**Meta corporativa**: **High** (≤ 1 dia — mediana por serviço, medido mensalmente)

---

### 3. Change Failure Rate

**Definição**: Porcentagem de mudanças para produção que resultam em degradação de serviço e exigem remediação imediata (hotfix, rollback, patch de emergência).

**Fórmula**:
```
CFR = (deploys que causaram incidente / total de deploys) × 100
```

**O que conta como falha**:
- Incidente de severidade P1 ou P2 aberto em até 1 hora após deploy
- Rollback de deploy
- Hotfix criado dentro de 24h do deploy relacionado
- Exclui: incidentes de infraestrutura sem relação com o deploy

**Metas por nível**:

| Nível | Meta |
|-------|------|
| **Low** | > 46% |
| **Medium** | 16% – 30% |
| **High** | 0% – 15% |
| **Elite** | 0% – 5% |

**Meta corporativa**: **High** (≤ 15%)

---

### 4. Failed Deployment Recovery Time

**Definição**: Tempo mediano para restaurar o serviço após uma falha causada por um deploy.

> Nota: DORA 2021+ substituiu MTTR (Mean Time to Recover) por esta métrica mais precisa.

**Fórmula**:
```
Recovery Time = resolved_timestamp - incident_open_timestamp
Usar MEDIANA, medir apenas incidentes relacionados a deploys
```

**Metas por nível**:

| Nível | Meta |
|-------|------|
| **Low** | > 1 semana |
| **Medium** | 1 dia – 1 semana |
| **High** | < 1 dia |
| **Elite** | < 1 hora |

**Meta corporativa**: **High** (≤ 1 dia — mediana)

---

### 5. Deployment Rework Rate

**Definição**: Porcentagem de deploys que são não-planejados — resultado de incidentes em produção e não de features ou melhorias programadas.

**Fórmula**:
```
Rework Rate = (deploys de hotfix/rollback não-planejados / total de deploys) × 100
```

**Identificação no GitLab**:
- Deploy com label `hotfix` ou branch `hotfix/*`
- Deploy criado como resposta a issue de incidente aberto
- Rollback (pipeline de reversal / tag de rollback)

**Meta corporativa**: ≤ 10%

---

## Método de coleta

### Via GitLab API (automatizado)

O script `scripts/collect-dora-metrics.sh` realiza as seguintes queries:

```bash
# Deployment Frequency
GET /projects/{id}/deployments?environment=production&status=success&updated_after={period_start}

# Lead Time for Changes
GET /projects/{id}/repository/commits — join com deployments.sha para calcular delta

# Change Failure Rate
# Requires incident labels or related issues linked to deployments

# Recovery Time
GET /projects/{id}/issues?labels=incident&state=closed — calcular created_at → closed_at
```

### Via pesquisa (alternativa de bootstrap)

Enquanto a coleta automática não estiver configurada, usar o [DORA Quick Check](https://dora.dev/quickcheck/) para autoavaliação trimestral da equipe. Registrar resultado em `governance/adoption-metrics.md`.

---

## Níveis de performance por serviço

Cada serviço deve ser classificado trimestralmente:

```
📊 DORA Performance Card — [Nome do Serviço] — Q[X]/[ANO]

  Deployment Frequency:  [valor]  → [Low/Medium/High/Elite]
  Lead Time for Changes: [valor]  → [Low/Medium/High/Elite]
  Change Failure Rate:   [valor]% → [Low/Medium/High/Elite]
  Recovery Time:         [valor]  → [Low/Medium/High/Elite]
  Rework Rate:           [valor]% → [—/meta ≤10%]
  
  Performance Overall:   [Low/Medium/High/Elite]
  Delta vs. trimestre anterior: [↑ melhorou / ↓ piorou / → estável]
```

---

## Planos de ação por gap

### Deployment Frequency baixa (< 1/semana)
- Investigar: tamanho de PR muito grande? Pipeline lento? Processo de aprovação?
- Ações: decomposição de features, trunk-based development, feature flags, otimização de pipeline

### Lead Time alto (> 1 semana)
- Investigar: bottleneck em review? Ambientes lentos? Deploy manual?
- Ações: automação de deploy, revisão do processo de MR, redução de batch size

### Change Failure Rate alto (> 15%)
- Investigar: cobertura de testes insuficiente? Falta de testes de integração? Falta de feature flags?
- Ações: aumentar cobertura, adicionar testes de contrato, implementar canary deploys

### Recovery Time alto (> 1 dia)
- Investigar: runbook ausente? Observabilidade insuficiente? Processo de on-call?
- Ações: runbooks atualizados, alertas mais precisos, game days, blameless postmortem culture

### Rework Rate alto (> 10%)
- Investigar: testes insuficientes? Qualidade de code review?
- Ações: aumentar coverage, melhorar review process, adicionar testes de smoke em produção

---

## Armadilhas a evitar

- **Goodhart's Law**: não definir deploy frequency como meta de equipe — isso incentiva deploys vazios
- **Comparação entre serviços diferentes**: métricas são contexto-específicas (mainframe ≠ microserviço)
- **Ownership siloado**: todas as 5 métricas devem ser compartilhadas entre dev, ops e release
- **Measuring instead of improving**: métricas são guia, não fim — foco no improvement cycle
- **Não confundir CFR com taxa de bugs**: CFR mede apenas falhas causadas por deploys em produção

---

## Referências

- `governance/metrics-framework.md` — catálogo completo de métricas
- `scripts/collect-dora-metrics.sh` — script de coleta automática
- [DORA Metrics Guide](https://dora.dev/guides/dora-metrics-four-keys/) — dora.dev
- [DORA 2025 Report](https://dora.dev/research/2025/dora-report/) — State of AI-assisted Software Development
- [DORA Quick Check](https://dora.dev/quickcheck/) — autoavaliação de equipe
