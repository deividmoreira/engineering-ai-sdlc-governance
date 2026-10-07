---
name: release-readiness
description: Verificar prontidão de mudança para publicação segura.
category: release-ops
appliesTo: [Java, Node.js, Python, SQL, PLSQL, Oracle]
version: 1.1.0
---

# Objetivo

Verificar que todos os critérios de qualidade, segurança e operação estão satisfeitos antes de promover uma mudança para produção, fornecendo uma decisão go/no-go baseada em evidências.

# Quando usar

- Antes de promover build para homologação final ou produção
- Ao preparar release candidate para validação
- Ao executar cerimônia de go/no-go com stakeholders
- Após hotfix que precisa de validação acelerada
- Ao promover artefatos PL/SQL: packages em `src/`, scripts `scripts/BAN-XXXX/` e changesets Liquibase
- Ao verificar readiness de release agendada
 e artefatos de `deploy/RXXXX/`


# Instruções

1. Verifique **testes**: todos os testes unitários, integração e contrato passando no CI
2. Confirme **cobertura de testes**: ≥ 90% conforme quality gate
3. Valide **Fortify/SAST**: zero vulnerabilidades críticas, altas e médias
4. Verifique **especificação OpenAPI** atualizada (se API foi alterada)
5. Confirme **changelog** atualizado com descrição das mudanças
6. Valide presença de **runbook** para o serviço (como operar, diagnosticar, reiniciar)
7. Confirme **plano de rollback** documentado e testado
8. Verifique que **monitoração e alertas** estão configurados para as mudanças
9. Confirme que **dependências** estão atualizadas e sem CVEs críticas
10. Aplique critérios de **go/no-go**:
    - **GO**: todos os checks acima aprovados
    - **NO-GO**: qualquer check BLOCKING falhou → não promover

## Específico para SQL/PL/SQL/Oracle (bankworks-core)

Quando a release contiver artefatos de banco, adapte os critérios acima:

- **Testes**: substituem-se por evidência de execução bem-sucedida em SIT/homologação — log de `spool` do `00.setup.sql` sem `ORA-`, e script `XX.validation.sql` com contagens antes/depois conferidas
- **SAST/Fortify**: revisar SQL dinâmico (`EXECUTE IMMEDIATE` sem bind variable), grants concedidos e ausência de dados PCI/PII em tabelas de log
- **Ordem de execução**: DDL antes de DML; dependências entre schemas (BW3, CBR, CHT) explícitas; scripts de `scripts/BAN-XXXX/` **não** entram no Liquibase e precisam de execução manual agendada e sequenciada
- **Compilação**: zero objetos inválidos após deploy — confirmar `FSV_UTIL.recompila_invalidos` (`liquibase/recompile/recompile.xml`) e consultar `ALL_OBJECTS` por `status = 'INVALID'`
- **Rollback**: script reverso disponível (inline ou `rollback-BAN-XXXXX.sql`); para DDL destrutivo, backup/export da tabela antes da execução; versão anterior do package guardada para reinstalação
- **Documentação**: header de versioning atualizado no fonte do package, `docs/packages/<PACKAGE>.md` e `docs/index.md` atualizados, artefatos e `context/README.md`

# Checklist de verificação

- [ ] Testes passando (unit + integração + contrato)
- [ ] Cobertura ≥ 90%
- [ ] Fortify: 0 críticas, 0 altas, 0 médias
- [ ] OpenAPI atualizada (se API alterada)
- [ ] Changelog atualizado
- [ ] Runbook presente e atualizado
- [ ] Plano de rollback documentado
- [ ] Monitoração e alertas configurados
- [ ] Sem CVEs críticas em dependências
- [ ] Aprovações de code review obtidas
- [ ] (PL/SQL) Execução em SIT/homologação com log `spool` sem `ORA-`
- [ ] (PL/SQL) Script de validação executado com contagens antes/depois conferidas
- [ ] (PL/SQL) Zero objetos inválidos após recompilação
- [ ] (PL/SQL) Ordem de execução DDL → DML documentada, incluindo dependências entre schemas
- [ ] (PL/SQL) Script idempotente (reexecução não duplica dados)
- [ ] (PL/SQL) Rollback disponível + backup prévio em DDL destrutivo
- [ ] (PL/SQL) Janela de execução, tempo estimado e impacto em jobs concorrentes avaliados
- [ ] (PL/SQL) Header de versioning, `docs/packages/` atualizados

# Exemplos

## Bom: release readiness com evidências
```markdown
## Release Readiness — payment-service v2.5.0

| Critério | Status | Evidência |
|----------|--------|-----------|
| Testes | ✅ GO | CI pipeline #1234 — 142 passed, 0 failed |
| Coverage | ✅ GO | 93.2% (JaCoCo report) |
| Fortify | ✅ GO | 0 C/H/M (scan #567) |
| OpenAPI | ✅ GO | Spec atualizada, validada |
| Changelog | ✅ GO | v2.5.0 documentada |
| Runbook | ✅ GO | docs/runbook.md rev. 15/03 |
| Rollback | ✅ GO | Rollback via feature flag FF-PAY-LIMIT |
| Monitoração | ✅ GO | Alertas Grafana configurados |

**Decisão: GO ✔️**
```

## Bom: release readiness PL/SQL com evidências
```markdown
## Release Readiness — bankworks-core R26.7.0.0 (BAN-17270)

| Critério | Status | Evidência |
|----------|--------|-----------|
| Execução SIT | ✅ GO | BAN-17270.log — 0 ocorrências de `ORA-` |
| Validação de dados | ✅ GO | 02.validation.sql — 1.482 linhas antes / 1.482 depois, 2 cenários OK |
| Objetos inválidos | ✅ GO | `ALL_OBJECTS` status INVALID = 0 após `FSV_UTIL.recompila_invalidos` |
| Ordem de execução | ✅ GO | 00.setup.sql orquestra DDL (CBR) → DML (CHT) |
| Rollback | ✅ GO | rollback-BAN-17270.sql + export prévio de BW3.INT_ADDENDUM |
| Documentação | ✅ GO | docs/packages/BW_FDB_INTERNAL_APIS.md |

**Decisão: GO ✔️**
```

## Ruim: release sem validação
```
Vamos subir para produção, já testamos em dev.
```

## Ruim: release PL/SQL sem evidência
```
O script já rodou na minha máquina contra o SIT, pode subir.
Se der problema a gente corrige direto em produção.
```

# Escalation

- Cobertura abaixo de 90% → NO-GO, devolver para time de dev
- Fortify com findings médios+ → NO-GO, escalar para security champion
- Sem plano de rollback → NO-GO, não promover sem plano documentado
- Hotfix urgente → release manager pode aprovar com waiver documentado
- Objetos PL/SQL inválidos após deploy → NO-GO, escalar para DBA (agente `fiserv-dba`)

# Referências

- `.github/instructions/quality-gates.md`
- `.github/instructions/testing-strategy.md`
- `.github/instructions/plsql.instructions.md`
- `.github/skills/plsql-performance/SKILL.md`
- `.github/skills/rollback-checklist/SKILL.md`
- `ci-hooks/release-readiness-check.sh`
