# Skill Lifecycle

## Objetivo

Definir o ciclo de vida de skills desde criação até aposentadoria, garantindo qualidade, utilidade e alinhamento com padrões corporativos.

---

## Estados

```
Draft ──▶ Pilot ──▶ Approved ──▶ Deprecated ──▶ Retired
  │                                   │
  ▼                                   ▼
 Descartado                      Aponta sucessora
 (sem uso 60d)
```

| Estado | Descrição | Critério de transição |
|--------|-----------|----------------------|
| Draft | Skill criada, em desenvolvimento | MR aberto com objetivo claro |
| Pilot | Em teste com 1-2 squads | Owner definido + evidência de uso + review-checklist score ≥ 3.0 |
| Approved | Validada e disponível para todos | Validação técnica + score ≥ 3.5 + doc mínima + pilot bem-sucedido |
| Deprecated | Marcada para substituição | Sucessora identificada + comunicação aos consumidores |
| Retired | Removida de distribuição | Zero execuções em 90 dias + removida de templates |

## Regras de transição

### Draft → Pilot
- [ ] Owner definido (nome/squad)
- [ ] Objetivo claro em uma frase
- [ ] Instruções acionáveis (não genéricas)
- [ ] Pelo menos 1 squad voluntária para piloto
- [ ] Review-checklist score ≥ 3.0

### Pilot → Approved
- [ ] Validação técnica por Engineering Enablement
- [ ] Review-checklist score ≥ 3.5
- [ ] Alinhamento com standards confirmado
- [ ] DevSecOps review (se security-sensitive — ver `security-approval.md`)
- [ ] Documentação mínima:
  - Descrição e objetivo
  - Quando usar / quando não usar
  - Checklist verificável
  - Exemplos de bom e mau uso
  - Referências a standards
- [ ] Feedback do pilot positivo (≥ 70% aceitação)
- [ ] Versão definida no frontmatter

### Approved → Deprecated
- [ ] Sucessora identificada e aprovada
- [ ] Comunicação enviada para squads consumidores
- [ ] Anotação no CATALOG.md com link para sucessora
- [ ] Prazo de migração definido (padrão: 90 dias)

### Deprecated → Retired
- [ ] Prazo de migração expirado
- [ ] Zero execuções nos últimos 30 dias
- [ ] Removida de templates e scripts de sync
- [ ] MR de remoção aprovado

---

## Versionamento

- **Patch** (0.x.1): correções de texto, referências, typos
- **Minor** (0.1.0): novas instruções, checklist items, exemplos
- **Major** (1.0.0): mudança de escopo, categoria ou comportamento

## Categorias

| Categoria | Diretório | Fase SDLC |
|-----------|-----------|-----------|
| Discovery | `.github/skills/discovery/` | Refinamento, user stories |
| Design | `.github/skills/design/` | Arquitetura, API, ADR |
| Build | `.github/skills/build/` | Codificação, frameworks |
| Test | `.github/skills/test/` | Testes, cobertura, qualidade |
| Security | `.github/skills/security/` | SAST, SCA, compliance |
| Release-ops | `.github/skills/release-ops/` | Release, rollback, incidentes |

## SLAs

| Ação | SLA |
|------|-----|
| Draft → primeira review | ≤ 5 dias úteis |
| Pilot duration | 2-4 semanas |
| Approved → disponível em templates | ≤ 3 dias úteis |
| Deprecated → retired (prazo de migração) | 90 dias |

## Monitoramento

- Skills em Draft > 60 dias **sem atividade**: notificar owner, mover para Descartado se 90 dias
- Skills Approved com < 10 execuções/mês: investigar utilidade
- Skills com alta taxa de rejeição (< 50% aceitação): investigar qualidade

## Referências

- `governance/review-checklist.md` — checklist detalhado
- `governance/security-approval.md` — aprovação de segurança
- `governance/adoption-metrics.md` — métricas de uso
- `CATALOG.md` — inventário de skills
