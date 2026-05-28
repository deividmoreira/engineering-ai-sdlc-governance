# Exception Process (Waiver de Guardrails)

## Objetivo

Definir o processo formal para solicitar, aprovar e rastrear exceções temporárias a guardrails e quality gates corporativos. Exceções são a **última opção** — antes de solicitar, verificar se existe alternativa técnica viável.

---

## Princípios

1. **Exceções são temporárias** — toda exceção tem data de expiração
2. **Exceções são rastreáveis** — registradas, aprovadas e auditáveis
3. **Exceções não são precedentes** — cada caso é avaliado individualmente
4. **O risco é aceito explicitamente** — o aprovador assume o risco

---

## Quando solicitar exceção

- Guardrail (GR-*) que impede deploy de mudança urgente (hotfix, incidente)
- Quality gate que não pode ser atingido em tempo hábil com justificativa técnica válida
- Incompatibilidade temporária entre guardrail e requisito de negócio

### NÃO é elegível para exceção

- Falta de tempo ou priorização — não é justificativa válida
- "Sempre fizemos assim" — não é justificativa válida
- Guardrails de segurança crítica (GR-SEC-01, GR-SEC-02) — **sem exceção possível**

---

## Processo

```
┌─────────────────┐     ┌──────────────────┐     ┌──────────────────┐
│ Solicitante      │────▶│ Engineering      │────▶│ Aprovador        │
│ abre issue       │     │ Enablement avalia│     │ (ver matriz)     │
└─────────────────┘     └──────────────────┘     └──────────────────┘
                                                          │
                                                 ┌────────▼─────────┐
                                                 │ Aprovado?        │
                                                 └──────────────────┘
                                                   │ Sim        │ Não
                                                   ▼            ▼
                                            Exceção ativa   Feedback +
                                            (com deadline)  alternativa
```

## Template de solicitação

```markdown
## Solicitação de Exceção

**Guardrail/Gate**: [ex: GR-QUA-01 — cobertura ≥ 90%]
**Repositório**: [repo afetado]
**Solicitante**: [nome + squad]
**Data**: [YYYY-MM-DD]

### Justificativa
[Por que a exceção é necessária? Qual o contexto técnico?]

### Impacto de não conceder
[O que acontece se a exceção for negada?]

### Plano de remediação
[Como e quando o guardrail será atendido novamente?]

### Deadline proposto
[Data em que a exceção expira — máximo 30 dias]

### Risco aceito
[Qual risco está sendo aceito durante o período da exceção?]
```

---

## Matriz de aprovação

| Guardrail | Aprovador(es) | SLA de resposta |
|-----------|---------------|-----------------|
| GR-SEC-01 a GR-SEC-02 | **Sem exceção possível** | — |
| GR-SEC-03 a GR-SEC-05 | DevSecOps lead + Engineering Manager | 4h (hotfix), 2 dias úteis (normal) |
| GR-QUA-01 a GR-QUA-05 | Engineering Manager + Tech Lead | 1 dia útil |
| GR-OPS-01 a GR-OPS-05 | Platform Engineering lead + Engineering Manager | 1 dia útil |

## Limites

| Restrição | Limite |
|-----------|--------|
| Duração máxima de uma exceção | 30 dias |
| Renovações permitidas | 1 (máximo 60 dias total) |
| Exceções ativas por squad | ≤ 3 simultâneas |
| Exceções ativas por repo | ≤ 2 simultâneas |

---

## Rastreamento

Exceções ativas devem ser registradas como **issues no GitLab** com:

- Label: `exception-waiver`
- Milestone: sprint em que a exceção expira
- Assignee: solicitante (responsável pela remediação)
- Due date: deadline da exceção

### Campos obrigatórios na issue

- Guardrail/gate afetado
- Aprovador(es) — com link para comentário de aprovação
- Data de início e expiração
- Plano de remediação com deadline
- Status: `ativa` / `remediada` / `expirada`

## Monitoramento

| Cadência | Ação |
|----------|------|
| Semanal | Verificar exceções próximas de expirar (≤ 7 dias) |
| Mensal | Review de todas exceções ativas — Engineering Enablement |
| Na expiração | Se não remediada: escalar para Engineering Manager |

## Expiração sem remediação

Se uma exceção expira e o guardrail ainda não é atendido:

1. Issue é escalada automaticamente para Engineering Manager
2. Pipeline bloqueia merge até guardrail ser atendido ou exceção renovada
3. Se não resolvido em 5 dias úteis: escalar para VP Engineering

---

## Referências

- `.github/instructions/guardrails.md` — lista completa de guardrails
- `.github/instructions/quality-gates.md` — quality gates numéricos
- `governance/security-approval.md` — aprovações de segurança
- `governance/adoption-metrics.md` — métrica de exceções ativas
