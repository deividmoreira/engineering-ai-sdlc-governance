---
name: postmortem-generator
description: Estruturar postmortems com causa, impacto e ações corretivas.
category: release-ops
appliesTo: [Java, Node.js, Python]
version: 1.0.0
---

# Objetivo

Estruturar postmortems blameless com análise de causa raiz, impacto quantificado e ações corretivas rastreadas, promovendo aprendizado organizacional e prevenção de recorrência.

# Quando usar

- Após incidente SEV1 ou SEV2 (obrigatório)
- Após incidente SEV3 com impacto em usuários externos
- Após falha de release que exigiu rollback
- Após evento de segurança (vazamento, acesso não autorizado)
- Quando o time identifica padrão de falhas recorrentes

# Instruções

1. Adote cultura **blameless** — foque em processos e sistemas, nunca em culpar indivíduos
2. Construa a **timeline** detalhada:
   - Hora da detecção, notificação, diagnóstico, contenção e resolução
   - Como foi detectado (alerta automático, usuário, monitoração)
3. Quantifique o **impacto**:
   - Duração total, usuários afetados, transações perdidas, receita impactada
4. Execute análise de **causa raiz com 5 Whys**:
   - Pergunte "por quê?" 5 vezes até chegar na causa sistêmica
   - Documente cada nível de "por quê" com evidências
5. Identifique **fatores contribuintes** (além da causa principal):
   - Falta de teste, monitoring gap, processo falho, documentação desatualizada
6. Defina **ações corretivas** com:
   - Descrição clara da ação
   - Dono responsável
   - Prazo (SLA: críticas 1 semana, médias 2 semanas, melhorias 1 mês)
   - Ticket vinculado
7. Classifique ações como: **preventiva** (evitar recorrência), **detectiva** (detectar mais rápido), **mitigadora** (reduzir impacto)
8. Agende **revisão de follow-up** em 2 semanas para validar execução das ações
9. Compartilhe postmortem com o time e stakeholders
10. Registre métricas: MTTD (detecção), MTTR (recuperação), MTBF (entre falhas)

# Checklist de verificação

- [ ] Tom blameless mantido em todo o documento
- [ ] Timeline completa (detecção → resolução)
- [ ] Impacto quantificado (duração, usuários, receita)
- [ ] 5 Whys aplicados com evidências
- [ ] Fatores contribuintes identificados
- [ ] Ações corretivas com dono e prazo
- [ ] Tickets criados para cada ação
- [ ] Follow-up agendado
- [ ] MTTD e MTTR registrados
- [ ] Postmortem compartilhado

# Exemplos

## Bom: postmortem com 5 Whys e ações claras
```markdown
## Postmortem: Indisponibilidade API Pagamentos — 2025-03-15

### Timeline
- 14:20 — Deploy v2.4.1 em produção
- 14:32 — Alerta de error rate > 50% (PagerDuty)
- 14:35 — Eng. de platão inicia investigação
- 14:38 — Rollback para v2.4.0 acionado
- 14:40 — Serviço restaurado

### Impacto
Duração: 8 minutos | Usuários: ~2.000 | Transações perdidas: 47

### 5 Whys
1. Por que o serviço ficou indisponível? → Pool de conexões do banco esgotou
2. Por que esgotou? → Query N+1 em novo endpoint carregava 500+ registros
3. Por que a query N+1 passou? → Sem teste de performance no pipeline
4. Por que não tinha teste? → Não é obrigatório no checklist de PR
5. Por que não é obrigatório? → Processo não cobre validação de queries

### Ações
| Ação | Tipo | Dono | Prazo | Ticket |
|-------|------|------|-------|--------|
| Adicionar check de N+1 no pipeline | Preventiva | @joao | 22/03 | TECH-456 |
| Alerta de pool de conexões < 20% | Detectiva | @maria | 19/03 | OPS-789 |
```

## Ruim: postmortem sem causa raiz e sem ações
```
O serviço caiu e fizemos rollback. Não deve acontecer novamente.
```

# Escalation

- Incidente com perda de dados de cliente → envolver DPO e jurídico
- Causa raiz em código de fornecedor/parceiro → abrir chamado com SLA
- Incidente recorrente (3x em 30 dias) → escalar para direção de engenharia

# Referências

- `.github/instructions/observability.md`
- `.github/instructions/quality-gates.md`
