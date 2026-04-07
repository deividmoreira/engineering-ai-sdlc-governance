# Agent Lifecycle

## Objetivo

Definir o ciclo de vida de agents desde proposta até aposentadoria, garantindo qualidade, rastreabilidade e alinhamento com padrões corporativos.

---

## Stages

```
Draft ──▶ Review ──▶ Approved ──▶ Published ──▶ Deprecated ──▶ Retired
  │         │                                       │
  │         ▼                                       ▼
  │     Rejeitado                              Aponta sucessor
  │     (feedback)
  ▼
 Descartado
 (sem uso)
```

| Stage | Descrição | Critério de entrada |
|-------|-----------|---------------------|
| Draft | Agent proposto, em desenvolvimento | MR aberto com purpose documentado |
| Review | Em revisão técnica e de segurança | Checklist de `review-checklist.md` preenchido |
| Approved | Aprovado para uso corporativo | Score ≥ 3.5 + aprovações necessárias |
| Published | Disponível em templates e repos | Merge no main + sync executado |
| Deprecated | Marcado para substituição | Sucessor identificado + comunicação enviada |
| Retired | Removido de distribuição | Zero execuções em 90 dias + comunicação enviada |

## Requisitos de aprovação

| Requisito | Draft → Review | Review → Approved |
|-----------|----------------|-------------------|
| Purpose e use cases documentados | ✅ | ✅ |
| Boundaries e non-goals documentados | ✅ | ✅ |
| Skills invocados listados | — | ✅ |
| Decision tree definido | — | ✅ |
| Critérios de escalação definidos | — | ✅ |
| Standards de referência listados | — | ✅ |
| Security impact review (DevSecOps) | — | ✅ (se toca auth, dados sensíveis) |
| Alinhamento com standards confirmado | — | ✅ |
| Teste em pelo menos 1 squad (pilot) | — | ✅ |

## Versionamento

- **Patch** (0.x.1): correções de texto, referências
- **Minor** (0.1.0): ajustes de prompt, orientações, skills adicionados
- **Major** (1.0.0): mudança de comportamento, escopo ou compatibilidade

> Agents seguem versionamento semântico alinhado com o `VERSION` do repositório.

## Critérios de deprecação

- Superseded por novo standard ou agent
- Duplica outro agent aprovado
- Incentiva padrões obsoletos ou ferramentas não suportadas
- Zero execuções em 60+ dias sem justificativa

## Critérios de retirement

- Deprecated há 90+ dias
- Comunicação enviada para todos os squads consumidores
- Removido de templates e scripts de sync
- MR de remoção aprovado por Engineering Enablement

## Owners

| Agent | Owner |
|-------|-------|
| architect | Architecture lead |
| reviewer | Engineering Enablement |
| tester | Engineering Enablement |
| security | DevSecOps lead |
| release-manager | Platform Engineering |
| design-system | Engineering Enablement |

## Referências

- `governance/review-checklist.md` — checklist de revisão
- `governance/security-approval.md` — aprovação de segurança
- `CATALOG.md` — inventário de agents
