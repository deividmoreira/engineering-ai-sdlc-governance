---
name: rollback-checklist
description: Estruturar checklist de rollback para mudanças com risco operacional.
category: release-ops
appliesTo: [Java, Node.js, Python, SQL, PLSQL, Oracle]
version: 1.1.0
---

# Objetivo

Estruturar checklist de rollback detalhado e acionável para mudanças com risco operacional, garantindo que a reversão possa ser executada de forma segura, rápida e com o mínimo de impacto em caso de falha.

# Quando usar

- Antes de releases que alteram schema de banco de dados
- Antes de deploy de mudança crítica em serviço de pagamentos/core
- Ao modificar configurações de infraestrutura (DNS, load balancer, firewall)
- Ao realizar migração de dados em produção
- Ao deploy de nova versão de dependência crítica
- Ao executar scripts de mudança `scripts/BAN-XXXX/` (DDL/DML) em Oracle
- Ao publicar packages, functions, procedures e types via changesets Liquibase (`src/`, `liquibase/changelog-master.xml`)

# Instruções

1. Defina **critérios de decisão** para acionar rollback:
   - Error rate > 5% por 2 minutos consecutivos
   - Latência p99 > 2x baseline por 3 minutos
   - Regressão funcional confirmada em fluxo crítico
   - Perda de dados detectada
2. Documente passos de rollback por **tipo de mudança**:
   - **Aplicação**: redeploy versão anterior, feature flag off, traffic shift
   - **Banco de dados**: script de rollback DDL/DML, backup restore point
   - **Configuração**: revert ConfigMap/Secret, restart pods
   - **Infraestrutura**: revert Terraform/manifests, DNS rollback
3. Para cada passo, defina: ação, comando/procedimento, responsável, tempo estimado
4. Valide que scripts de rollback de banco são **idempotentes** e testados
5. Confirme que **backup** ou **snapshot** foi criado antes do deploy
6. Defina **ordem de rollback**: aplicação primeiro, banco depois (nunca o inverso)
7. Prepare **template de comunicação** para stakeholders durante rollback
8. Teste o rollback em ambiente de homologação antes de produção
9. Atribua **donos** para cada etapa do rollback
10. Defina **critérios de sucesso** do rollback (como confirmar que voltou ao normal)

## Específico para SQL/PL-SQL/Oracle (bankworks-core)

Quando a mudança contiver artefatos de banco, adapte os passos acima:

- **Critérios de acionamento**: objetos inválidos em `ALL_OBJECTS` após deploy, `ORA-` no log de `spool`, divergência nas contagens do `XX.validation.sql`, ou regressão em job/processo SOA dependente
- **Script reverso**: sem padrão de arquivo separado no repositório — criar `scripts/BAN-XXXXX/rollback-BAN-XXXXX.sql` explícito ou incluir bloco `BEGIN`/`EXCEPTION` com `ROLLBACK` no script principal
- **DML**: script reverso idempotente (`DELETE`/`UPDATE` restritos por chave e pelo BAN-ID da mudança); evitar `WHERE` amplo que apague dados pré-existentes
- **DDL**: sempre destrutivo ou custoso de reverter — exigir backup/export da tabela (`CREATE TABLE ..._BKP_BANXXXXX AS SELECT`) antes da execução; `DROP COLUMN` não é revertido por `ADD COLUMN` (dados são perdidos)
- **Packages/functions/procedures**: guardar a versão anterior do fonte (`src/package_spec/`, `src/package_body/`) e reinstalar via `CREATE OR REPLACE`; após o rollback, executar `FSV_UTIL.recompila_invalidos` (`liquibase/recompile/recompile.xml`)
- **Ordem de rollback**: consumidores/aplicação primeiro → packages → DML → DDL, sempre no inverso da ordem de aplicação e respeitando dependências entre schemas (BW3, CBR, CHT)
- **Transação e sessão**: manter `ALTER SESSION SET CURRENT_SCHEMA` e `spool` também no script de rollback; usar `COMMIT` explícito apenas após validação, nunca autocommit implícito em DML massivo
- **Validação pós-rollback**: reexecutar `XX.validation.sql` e confirmar zero objetos inválidos

# Checklist de verificação

- [ ] Critérios de decisão para rollback definidos (error rate, latência, regressão)
- [ ] Passos de rollback documentados por tipo (app, banco, config, infra)
- [ ] Cada passo tem responsável atribuído
- [ ] Scripts de rollback de banco testados e idempotentes
- [ ] Backup/snapshot criado antes do deploy
- [ ] Ordem de rollback definida (app → banco)
- [ ] Template de comunicação preparado
- [ ] Rollback testado em homologação
- [ ] Critérios de sucesso do rollback definidos
- [ ] Tempo estimado total de rollback documentado
- [ ] (PL/SQL) Script reverso criado (`rollback-BAN-XXXXX.sql` ou bloco inline) e testado em SIT
- [ ] (PL/SQL) Versão anterior de packages/functions guardada para reinstalação
- [ ] (PL/SQL) Ordem inversa de aplicação documentada (app → package → DML → DDL)
- [ ] (PL/SQL) `FSV_UTIL.recompila_invalidos` previsto após o rollback
- [ ] (PL/SQL) Validação pós-rollback definida (`XX.validation.sql` + `ALL_OBJECTS` INVALID = 0)
- [ ] (PL/SQL) Janela de execução e impacto em jobs concorrentes avaliados

# Exemplos

## Bom: checklist de rollback com passos detalhados
```markdown
## Rollback Plan — payment-service v2.5.0

### Critérios de rollback:
- Error rate > 5% por 2 min
- Latência p99 > 1000ms por 3 min
- Transação duplicada detectada

### Passos:
| # | Ação | Comando | Dono | Tempo |
|---|-------|---------|------|-------|
| 1 | Desabilitar feature flag | `ff disable FF-PAY-LIMIT` | @maria | 30s |
| 2 | Rollback aplicação | `oc rollback dc/payment-service` | @joao | 2min |
| 3 | Verificar health check | `curl /health/ready` | @joao | 30s |
| 4 | Rollback migração DB | `flyway undo` | @ana | 3min |
| 5 | Validar métricas normais | Dashboard Grafana | @maria | 5min |

**Tempo total estimado**: 11 minutos
```

## Bom: checklist de rollback PL/SQL (bankworks-core)
```markdown
## Rollback Plan — BAN-17270 (R26.7.0.0)

### Critérios de rollback:
- Qualquer `ORA-` no log `BAN-17270.log`
- Objetos com `status = 'INVALID'` em `ALL_OBJECTS` após recompilação
- Contagens do `02.validation.sql` divergentes do baseline (1.482 linhas)

### Pré-requisitos:
- Versão anterior de `src/package_body/BW_FDB_INTERNAL_APIS.sql` (tag R26.6.0.0)

### Passos (ordem inversa da aplicação):
| # | Ação | Comando | Dono | Tempo |
|---|------|---------|------|-------|
| 1 | Parar jobs/processo SOA dependente | `DBMS_SCHEDULER.disable('BW3.JOB_INT_ADDENDUM')` | @ana | 1min |
| 2 | Reinstalar package anterior | `@@rollback/BW_FDB_INTERNAL_APIS_R26.6.0.0.sql` | @ana | 2min |
| 3 | Reverter DML | `@@BAN-17270/rollback-BAN-17270.sql` (DELETE por BAN-ID) | @ana | 3min |
| 4 | Reverter DDL / restaurar backup | `ALTER TABLE ... DROP COLUMN` + restore do `_BKP_BAN17270` | @dba | 5min |
| 5 | Recompilar inválidos | `BEGIN FSV_UTIL.recompila_invalidos; END;` | @dba | 2min |
| 6 | Validar | `02.validation.sql` + `ALL_OBJECTS` INVALID = 0 | @ana | 3min |
| 7 | Reabilitar jobs | `DBMS_SCHEDULER.enable('BW3.JOB_INT_ADDENDUM')` | @ana | 1min |

**Tempo total estimado**: 17 minutos
```

## Ruim: plano vago sem passos
```
Se der problema, fazemos rollback.
```

## Ruim: rollback PL/SQL sem reverso testado
```sql
-- "Se precisar, é só rodar o DELETE invertido na produção."
DELETE FROM BW3.SYS_CONFIGURATION WHERE CONFIG_SECTION = 'Visa';
-- Sem filtro por BAN-ID, sem backup prévio, sem teste em SIT:
-- apaga configurações pré-existentes que não faziam parte da mudança.
```

# Escalation

- Rollback não resolve o problema → escalar para SEV1 e acionar incident triage
- Rollback de banco falhou → acionar DBA e restaurar backup
- Rollback impacta integrações com parceiros → notificar parceiros e gestão de API
- Objetos permanecem inválidos após `FSV_UTIL.recompila_invalidos` → escalar ao DBA e não liberar o ambiente

# Referências

- `.github/instructions/quality-gates.md`
- `.github/instructions/observability.md`
- `.github/instructions/openshift.instructions.md`
- `.github/instructions/plsql.instructions.md`
- `.github/skills/release-readiness/SKILL.md`
- `.github/skills/plsql-plan-standards/SKILL.md`
