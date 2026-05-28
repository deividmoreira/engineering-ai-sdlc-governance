---
name: change-risk-assessment
description: Avalia o risco de uma mudança antes do deploy, gerando Score de Risco e recomendações de go/no-go com base em histórico, complexidade, dependências e estado do error budget
version: 1.0.0
appliesTo:
  - Multi-stack
  - Release
---

# Skill: Change Risk Assessment

## Quando aplicar esta skill

Use esta skill antes de qualquer release para produção — especialmente deployments em horários de pico, mudanças em serviços críticos, ou quando o error budget está baixo. Complementa a skill `release-readiness`. Referência: `.github/instructions/slo-governance.md`, `.github/instructions/guardrails.md` GR-OPS-04.

---

## Instrução 1 — Coletar dados para avaliação de risco

```
Para a release [versão] do serviço [nome]:

1. COMPLEXIDADE DA MUDANÇA
   a. Quantos arquivos alterados? [___ ]
   b. Quantas linhas de código (net change)? [___ ]
   c. Mudanças em banco de dados? [sim/não] — se sim, reversível? [sim/não]
   d. Mudanças em contratos de API? [sem mudança | retrocompatível | breaking change]
   e. Novas dependências adicionadas? [sim/não]
   f. Mudanças em configuração de infra/deploy? [sim/não]

2. HISTÓRICO DO SERVIÇO
   a. Último incidente relacionado: [data ou "nunca anterior a X"]
   b. CFR das últimas 4 semanas: [___%]
   c. Última release estável: [data]
   d. Bugs abertos severity high/critical: [N]

3. STATO DO ERROR BUDGET (do docs/slo.md)
   a. Error budget restante: [___% de ___ horas este mês]
   b. Burn rate atual: [___ x]

4. CONTEXTO DE DEPLOY
   a. Horário do deploy: [data/hora]
   b. É horário de pico do produto? [sim/não]
   c. Times de suporte disponíveis? [sim/não]
   d. Todos os reviewers disponíveis por 2h pós-deploy? [sim/não]
   e. Janela de rollback máximo: [___ minutos]
```

---

## Instrução 2 — Calcular Score de Risco

Usando as respostas da Instrução 1, calcular o Risk Score (0-100):

### Tabela de pontuação

| Dimensão | Critério | Pontos |
|----------|---------|--------|
| **Complexidade** | > 500 linhas de código | +15 |
| | Mudança de esquema de banco não reversível | +20 |
| | Breaking change de API | +20 |
| | Mudança retrocompatível de API | +10 |
| | Novas dependências adicionadas | +10 |
| | Mudança de infra/deploy | +10 |
| **Histórico** | Incidente nos últimos 7 dias | +20 |
| | CFR > 20% últimas 4 semanas | +15 |
| | CFR entre 10-20% | +10 |
| | Bugs high/critical abertos > 3 | +10 |
| **Error Budget** | Budget < 10% restante | +25 |
| | Budget entre 10-25% | +15 |
| | Budget entre 25-50% | +5 |
| **Contexto** | Deploy em horário de pico | +15 |
| | Suporte não disponível | +15 |
| | Rollback > 30 minutos | +10 |

### Interpretação do Score

| Score | Nível de Risco | Recomendação |
|-------|----------------|--------------|
| 0-20 | 🟢 Baixo | Go — deploy normal |
| 21-40 | 🟡 Moderado | Go com monitoramento extra (30min pós-deploy) |
| 41-60 | 🟠 Alto | Go condicional — requer aprovação extra + monitoring plan |
| 61-80 | 🔴 Muito Alto | Recomendação de adiamento — revisar pré-requisitos |
| > 80 | ⛔ Crítico | No-Go — agendar para janela de menor risco |

---

## Instrução 3 — Modelo de avaliação a preencheer

```markdown
# Change Risk Assessment — [Serviço] [Versão]

**Data**: [YYYY-MM-DD HH:MM]  
**Avaliador**: [nome]  
**Aprovador**: [nome — obrigatório para score > 40]

---

## Pontuação de risco

| Dimensão | Fator | Pontos |
|----------|-------|--------|
| Complexidade | [fatores identificados] | [_] |
| Histórico | [fatores identificados] | [_] |
| Error Budget | [% restante] | [_] |
| Contexto | [fatores identificados] | [_] |
| **TOTAL** | | **[_]** |

**Nível de risco**: [Baixo | Moderado | Alto | Muito Alto | Crítico]

---

## Pré-requisitos antes do deploy

- [ ] Smoke tests em staging passando
- [ ] Runbook atualizado (se mudanças operacionais)
- [ ] Rollback plan documentado e testável
- [ ] Alertas configurados para os componentes alterados
- [ ] Feature flags configurados (se applicable)
- [ ] Comunicação enviada para stakeholders (se impacto visível)

---

## Monitoring plan (pós-deploy)

Período de monitoramento: [30min | 1h | 4h] baseado no score de risco

Métricas a observar:
- [ ] Taxa de erro: `[URL do dashboard]`
- [ ] Latência p99: `[URL do dashboard]`
- [ ] [Métrica específica do componente alterado]

Critério de rollback imediato:
- Taxa de erro > [threshhold]% por > 3 minutos
- [outros critérios específicos da mudança]

---

## Decisão

**GO / NO-GO**: [decisão]  
**Justificativa**: [texto]  
**Condições (se GO condicional)**: [lista]
```

---

## Instrução 4 — Mitigações para riscos altos

Quando o score é alto (> 40), aplicar mitigações:

| Risco identificado | Mitigação |
|-------------------|-----------|
| Breaking change de API | Feature flag + período de compatibilidade + consumer notifications |
| Migração de banco não reversível | Separar em 2 releases: schema (deploy-able sem feature) + code |
| Deploy em horário de pico | Reagendar para janela de baixo tráfego (< 10% pico) |
| Error budget baixo | Agendar para início do mês (budget renovado) ou feature freeze |
| Dependência nova não avaliada | Rodar CVE scan e license check antes de prosseguir |
| CFR alto recente | Investigar causa raiz dos incidentes anteriores antes de novo deploy |

---

## Anti-padrões de risk assessment

| Anti-padrão | Consequência |
|-------------|-------------|
| "é só uma mudança pequena, não precisa de assessment" | Pequenas mudanças em código crítico causam grandes incidentes |
| Score > 60 e deploy mesmo assim sem mitigação | Probabilidade alta de incidente |
| Assessment feito após o deploy | Não é assessment, é postmortem antecipado |
| Reviewer que escreveu o código fazendo o assessment | Viés de confirmação — envolver alguém externo |

---

## Referências

- `.github/instructions/slo-governance.md` — Error Budget Policy
- `.github/instructions/guardrails.md` — GR-OPS-04 (rollback plan)
- `.github/skills/release-readiness/` — verifica pré-requisitos de release
- `.github/skills/rollback-checklist/` — execução do rollback
- `governance/dora-baselines.md` — Change Failure Rate
