---
name: postmortem-generator
description: Estruturar postmortems com causa, impacto e ações corretivas.
category: release-ops
appliesTo: [Java, Node.js, Python, SQL, PLSQL, Oracle]
version: 1.1.0
---

# Objetivo

Estruturar postmortems blameless com análise de causa raiz, impacto quantificado e ações corretivas rastreadas, promovendo aprendizado organizacional e prevenção de recorrência.

# Quando usar

- Após incidente SEV1 ou SEV2 (obrigatório)
- Após incidente SEV3 com impacto em usuários externos
- Após falha de release que exigiu rollback
- Após evento de segurança (vazamento, acesso não autorizado)
- Quando o time identifica padrão de falhas recorrentes
- Após falha na execução de script de mudança `scripts/BAN-XXXX/` em produção (DDL/DML)
- Após deploy Liquibase que deixou objetos inválidos ou exigiu recompilação emergencial
- Após incidente causado por performance de query/package (full table scan, lock, contenção de sessão)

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

## Específico para SQL/PL-SQL/Oracle (bankworks-core)

Quando o incidente envolver artefatos de banco, complemente as etapas acima:

- **Evidências**: anexar o log de `spool` (`BAN-XXXXX.log`) com os `ORA-`, o resultado do `XX.validation.sql` e a lista de objetos `INVALID` em `ALL_OBJECTS`
- **Rastreabilidade**: identificar o BAN-ID e o changeset Liquibase envolvido (`liquibase/changelog-master.xml`)
- **Impacto**: quantificar linhas afetadas por DML indevido, tempo de indisponibilidade de jobs/processos SOA e transações represadas
- **Causa raiz**: investigar também plano de execução (full table scan, índice ausente), locks/`ROW EXCLUSIVE`, `COMMIT` ausente ou tardio, dependências entre schemas (BW3, CBR, CHT) e ordem de aplicação DDL → DML → package
- **Recuperação**: registrar se houve script reverso, restore de backup (`..._BKP_BANXXXXX`) e execução de `FSV_UTIL.recompila_invalidos`
- **Ações preventivas típicas**: `XX.validation.sql` obrigatório no script, teste do script em SIT, revisão de plano de execução antes do merge, backup de tabela antes de DDL destrutivo
- **Ações detectivas típicas**: monitoração de objetos inválidos pós-deploy, alerta de erro em job/`DBMS_SCHEDULER`, alerta de sessões bloqueadas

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
- [ ] (PL/SQL) BAN-ID, release e changeset Liquibase identificados
- [ ] (PL/SQL) Log de `spool` e erros `ORA-` anexados como evidência
- [ ] (PL/SQL) Objetos inválidos e ações de recompilação registrados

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

## Bom: postmortem PL/SQL (bankworks-core)
```markdown
## Postmortem: Falha na execução do BAN-17270 — 2026-02-11 (R26.7.0.0)

### Timeline
- 22:05 — Execução de `scripts/BAN-17270/00.setup.sql` em produção (schema BW3)
- 22:08 — `ORA-01400` no log `BAN-17270.log` durante o `01.dmls.sql`
- 22:12 — Job `BW3.JOB_INT_ADDENDUM` falha; processo SOA para de consumir
- 22:25 — Execução de `rollback-BAN-17270.sql` + `FSV_UTIL.recompila_invalidos`
- 22:34 — `02.validation.sql` OK e zero objetos INVALID; job reabilitado

### Impacto
Duração: 29 minutos | Job SOA parado: 26 min | Registros represados: 1.180 | Sem perda de dados

### 5 Whys
1. Por que o script falhou? → `INSERT` sem valor para coluna `NOT NULL` nova
2. Por que a coluna ficou sem valor? → DDL adicionou `NOT NULL` sem `DEFAULT` e o DML não preenchia o campo
3. Por que passou na revisão? → Script foi testado em SIT com tabela já populada por outro processo
4. Por que o teste em SIT não representou produção? → Sem massa de teste equivalente ao volume/estado produtivo
5. Por que não há massa equivalente? → Processo não exige validação com dataset representativo antes do deploy

### Ações
| Ação | Tipo | Dono | Prazo | Ticket |
|------|------|------|-------|--------|
| Exigir `XX.validation.sql` em todo script `scripts/BAN-XXXX/` | Preventiva | @ana | 18/02 | BAN-17410 |
| Monitorar objetos INVALID pós-deploy Liquibase | Detectiva | @dba | 25/02 | OPS-1220 |
| Definir massa de teste representativa em SIT | Preventiva | @squad | 11/03 | BAN-17411 |
```

## Ruim: postmortem sem causa raiz e sem ações
```
O serviço caiu e fizemos rollback. Não deve acontecer novamente.
```

# Escalation

- Incidente com perda de dados de cliente → envolver DPO e jurídico
- Causa raiz em código de fornecedor/parceiro → abrir chamado com SLA
- Incidente recorrente (3x em 30 dias) → escalar para direção de engenharia
- Perda ou corrupção de dados em produção por DDL/DML → envolver DBA e acionar restore validado

# Referências

- `.github/instructions/observability.md`
- `.github/instructions/quality-gates.md`
- `.github/instructions/plsql.instructions.md`
- `.github/skills/rollback-checklist/SKILL.md`
- `.github/skills/plsql-performance/SKILL.md`
