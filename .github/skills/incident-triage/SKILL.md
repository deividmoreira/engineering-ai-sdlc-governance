---
name: incident-triage
description: Auxiliar na triagem inicial de incidentes com foco em impacto e contenção.
category: release-ops
appliesTo: [Java, Node.js, Python, SQL, PLSQL, Oracle]
version: 1.1.0
---

# Objetivo

Auxiliar na triagem inicial de incidentes com foco em classificação de severidade, avaliação de impacto e ações de contenção imediata, garantindo resposta rápida e proporcional ao risco.

# Quando usar

- Ao receber alerta de degradação ou indisponibilidade de serviço
- Ao identificar comportamento anômalo em produção (erros, latência, perda de dados)
- Ao ser acionado por equipe de operações ou monitoração
- Ao avaliar se um problema relatado é incidente ou melhoria
- Após deploy que gerou comportamento inesperado
- Após execução de script de mudança `scripts/BAN-XXXX/` (DDL/DML) em Oracle
- Após publicação de packages/functions/procedures via Liquibase (`src/`, `liquibase/changelog-master.xml`)
- Ao detectar objetos inválidos, jobs travados, sessões bloqueadas ou processos SOA parados no BankWorks

# Instruções

1. Classifique a **severidade** usando a matriz:
   - **SEV1 (Crítico)**: Serviço indisponível ou perda de dados em produção. SLA resposta: 15 min.
   - **SEV2 (Alto)**: Funcionalidade crítica degradada, impacto em receita ou usuários. SLA resposta: 30 min.
   - **SEV3 (Médio)**: Funcionalidade secundária impactada, workaround disponível. SLA resposta: 2h.
   - **SEV4 (Baixo)**: Problema cosmero, sem impacto funcional. SLA resposta: 24h.
2. Responda as perguntas de **avaliação inicial**:
   - **Quem** está sendo impactado? (todos, segmento, interno)
   - **O quê** está falhando? (endpoint, serviço, banco, infraestrutura)
   - **Quando** começou? (hora exata, correlação com deploy)
   - **Onde** está o problema? (região, cluster, pod)
   - **Qual o impacto** em receita, usuários, dados?
3. Execute ações de **contenção imediata**:
   - Rollback de deploy recente (se correlacionado)
   - Escalar pods/recursos se problema de capacidade
   - Ativar fallback ou feature flag para desabilitar funcionalidade
   - Drenar tráfego de instância problemática
4. Comunique os stakeholders usando template padronizado
5. Documente timeline de eventos desde a detecção
6. Identifique **hipóteses** para causa raiz (máximo 3)
7. Atribua **dono do incidente** e responsável por cada hipótese
8. Programe **atualizações periódicas** (SEV1: a cada 15min, SEV2: a cada 30min)

## Específico para SQL/PL-SQL/Oracle (bankworks-core)

Quando o incidente envolver banco de dados, adapte os passos acima:

- **Severidade**: perda de dados em produção, batch de clearing/settlement não processado ou package crítico inválido → SEV1; job atrasado com reprocessamento possível → SEV2
- **Correlação com mudança**: verificar `scripts/BAN-XXXX/` executados na janela (log do `spool`), changesets aplicados (`DATABASECHANGELOG`) e `LAST_DDL_TIME` em `ALL_OBJECTS`
- **Diagnóstico inicial** (somente leitura, sem alterar estado antes da decisão):
  - Objetos inválidos: `ALL_OBJECTS` com `status = 'INVALID'`
  - Sessões bloqueadas/locks: `V$SESSION` (`blocking_session`), `DBA_BLOCKERS`
  - SQL custoso e planos: `V$SQL`, `V$SQL_PLAN`, `V$SESSION_LONGOPS`
  - Jobs e filas: `DBA_SCHEDULER_JOB_RUN_DETAILS`, tabelas de log do processo SOA
  - Espaço e recursos: tablespaces, `ORA-01653`/`ORA-01555`/`ORA-04031` no alert log
- **Contenção imediata** (preferir a menos destrutiva):
  - Montar um plano para desabilitar job/processo SOA impactado (`DBMS_SCHEDULER.disable`) para estancar propagação
  - Atualizar o plano informando a necessidade de recompilar inválidos com `FSV_UTIL.recompila_invalidos`
  - Registrar no plano a reinstalação da versão anterior do package (`CREATE OR REPLACE` do fonte da release anterior)
- **Regra de contenção**: nenhuma correção de dados direto em produção ou UAT sem DBA, sem `SELECT` prévio do escopo afetado e sem backup (`CREATE TABLE ..._BKP_BANXXXXX AS SELECT`)
- **Impacto**: quantificar em linhas/transações afetadas e janela temporal (`WHERE` por data/BAN-ID), não apenas em usuários
- **Comunicação**: nunca incluir PAN, dados de portador ou trechos de payload sensível no canal do incidente — referenciar apenas identificadores internos

# Checklist de verificação

- [ ] Severidade classificada (SEV1-SEV4)
- [ ] Impacto avaliado (usuários, receita, dados)
- [ ] Correlação com deploy recente verificada
- [ ] Ação de contenção executada ou descartada
- [ ] Stakeholders comunicados
- [ ] Timeline documentada
- [ ] Hipóteses de causa raiz listadas
- [ ] Dono do incidente atribuído
- [ ] Canal de comunicação definido
- [ ] Frequência de atualização estabelecida
- [ ] (PL/SQL) Scripts `scripts/BAN-XXXX/` e changesets Liquibase da janela verificados
- [ ] (PL/SQL) Objetos inválidos consultados em `ALL_OBJECTS`
- [ ] (PL/SQL) Locks e sessões bloqueadoras verificados (`V$SESSION`, `DBA_BLOCKERS`)
- [ ] (PL/SQL) Jobs e processos SOA dependentes checados
- [ ] (PL/SQL) Escopo de dados afetados quantificado antes de qualquer correção
- [ ] (PL/SQL) Backup/export criado antes de DML corretivo em produção
- [ ] (PL/SQL) DBA acionado para qualquer ação destrutiva (kill session, DDL, restore)
- [ ] (PL/SQL) Comunicação sem dados sensíveis (PAN/PII)

# Exemplos

## Bom: triagem estruturada de SEV1
```markdown
## Incidente: API de Pagamentos retornando 503

**Severidade**: SEV1
**Início**: 2025-03-15 14:32 UTC
**Impacto**: 100% dos usuários, pagamentos não processados
**Correlação**: Deploy v2.4.1 às 14:20 UTC

**Contenção**: Rollback para v2.4.0 executado às 14:38 UTC
**Status**: Serviço restaurado às 14:40 UTC

**Hipóteses**:
1. Query N+1 introduzida em v2.4.1 sobrecarregou o banco
2. Novo endpoint sem timeout saturou pool de conexões
```

## Bom: triagem de incidente PL/SQL (bankworks-core)
```markdown
## Incidente: processo de clearing parado — BW_FDB_INTERNAL_APIS inválido

**Severidade**: SEV1
**Início**: 2026-03-15 02:10 BRT (job JOB_INT_ADDENDUM falhou na 1ª execução)
**Impacto**: 0 arquivos de clearing processados; ~18.400 transações pendentes na janela
**Correlação**: changeset R26.7.0.0 aplicado às 01:52 (package_body BW_FDB_INTERNAL_APIS)

**Diagnóstico**:
- `ALL_OBJECTS`: 3 objetos INVALID (1 package body, 2 dependentes)
- Log do job: ORA-04068 (package state discarded)

**Contenção**:
- 02:18 — `DBMS_SCHEDULER.disable('BW3.JOB_INT_ADDENDUM')`
- 02:22 — `FSV_UTIL.recompila_invalidos` → 3 objetos ainda inválidos
- 02:31 — reinstalado package body da release R26.6.0.0 → 0 inválidos
- 02:36 — job reabilitado; reprocessamento da janela iniciado

**Hipóteses**:
1. Package body R26.7.0.0 referencia coluna criada por DDL não aplicado no ambiente
2. Ordem do changelog publicou body antes do spec dependente
```

## Ruim: triagem sem estrutura
```
API parou de funcionar. Reiniciamos os pods.
```

## Ruim: contenção destrutiva sem diagnóstico
```sql
-- "Os dados estavam errados, corrigi direto na produção."
UPDATE BW3.INT_ADDENDUM SET status = 'OK' WHERE status = 'ERR';
COMMIT;
-- Sem SELECT prévio do escopo, sem backup, sem filtro por janela/BAN-ID,
-- sem DBA: destrói a evidência da causa raiz e amplia o incidente.
```

# Escalation

- SEV1 → notificar imediatamente: tech lead, gerente de engenharia, gestão
- SEV2 → notificar: tech lead e time de platão
- Incidente com perda de dados → escalar para DPO e time de segurança
- Incidente em sistema PCI → seguir protocolo de resposta a incidente PCI
- Objetos permanecem inválidos após `FSV_UTIL.recompila_invalidos` → acionar DBA e avaliar rollback da release
- Necessidade de DML corretivo, kill de sessão, DDL emergencial ou restore (flashback/backup) em produção → acionar DBA antes de executar
- Corrupção ou divergência em dados de clearing/settlement → acionar DBA, área de negócio e gestão

# Referências

- `.github/instructions/observability.md`
- `.github/instructions/guardrails.md`
- `.github/instructions/plsql.instructions.md`
- `.github/skills/rollback-checklist/SKILL.md`
- `.github/skills/plsql-performance/SKILL.md`
- `.github/skills/postmortem-generator/SKILL.md`
