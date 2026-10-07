---
name: quality-gate-readiness
description: Verificar prontidão de código para quality gates.
category: test
appliesTo: [Java, Node.js, Python, SQL, PL/SQL, Oracle]
version: 1.1.0
---

# Objetivo

Verificar que o código atende todos os thresholds de quality gates obrigatórios antes de abrir PR ou promover build, garantindo que nenhuma mudança entre no pipeline sem cumprir os critérios mínimos de qualidade.

# Quando usar

- Antes de abrir pull request para merge
- Antes de promover build para próximo ambiente
- Ao validar readiness após ciclo de correções
- Ao revisar PR que falhou no quality gate
- Em auditoria de qualidade do projeto
- Antes de submeter scripts `scripts/BAN-XXXXX/` ou objetos `src/` (PL/SQL) para release

# Instruções

1. Verifique **cobertura de testes unitários**: ≥ 90% (JaCoCo, Istanbul, coverage.py, utPLSQL)
2. Valide **Fortify/SAST**: zero vulnerabilidades críticas (C), altas (H) e médias (M)
3. Confirme **SonarQube** aprovado:
   - Quality Gate: passed
   - Bugs: 0 novos
   - Code smells: sem novos críticos
4. Verifique **complexidade ciclomática**: ≤ 10 por método/procedure/function
5. Confirme **duplicação de código**: ≤ 3%
6. Valide que **todos os testes passam**: unitários + integração + contrato
7. Verifique **lint/checkstyle** sem violações blocking
8. Confirme que **nenhum teste está desabilitado** (@Disabled, .skip) sem justificativa
9. Valide pre-merge checklist:
   - [ ] Branch atualizada com main
   - [ ] Conflitos resolvidos
   - [ ] CI pipeline verde
   - [ ] Code review aprovado (mínimo 1 aprovação)
10. Registre evidencias no PR description

# Gates adicionais — SQL / PL-SQL / Oracle

Aplicar **além** dos gates gerais quando a mudança tocar `**/*.sql`, `**/*.pks`, `**/*.pkb`:

1. **Compilação limpa**: nenhum objeto inválido após deploy — validar `USER_OBJECTS`/`ALL_OBJECTS` com `STATUS = 'INVALID'` e revisar `USER_ERRORS`
2. **SQL injection**: nenhuma concatenação de input em `EXECUTE IMMEDIATE`/`DBMS_SQL` — obrigatório `USING` com bind variables ou `DBMS_ASSERT`
3. **Plano de execução**: sem `TABLE ACCESS FULL` inesperado em tabelas grandes; índices existentes e utilizados (ver skill `plsql-performance`)
4. **Idempotência do script**: `scripts/BAN-XXXXX/` reexecutável sem erro (`MERGE`, checagem prévia em `USER_TAB_COLUMNS`/`USER_INDEXES`, `WHEN NOT EXISTS`)
6. **Transação e rolback**: `COMMIT`l/`ROLLBACK` explícitos; reverso documentado (inline ou script ad-hoc)
7. **Liquibase**: objetos permanentes em `src/` com cabeçalho `--liquibase formatted sql` + `--changeset` válido e `runOnChange:true`
8. **Orquestração**: `00.setup.sql` presente com `ALTER SESSION`, `spool <BAN-ID>.log` e chamadas `@@`
9. **Validação pós-execução**: `XX.validation.sql` com queries que comprovam o resultado esperado
10. **Evidência de execução em SIT**: log do spool anexado ao PR, sem `ORA-` não tratados
11. **Versionamento**: header de histórico (`RELEASE/HOTFIX AUTHOR DESCRIPTION`) atualizado nos arquivos `src/` alterados
12. **Dados sensíveis**: sem PAN/PII em literais, comentários ou `DBMS_OUTPUT` (ver skill `logging-sensitive-data-check`)

# Checklist de verificação

- [ ] Cobertura de testes ≥ 90%
- [ ] Fortify: 0 críticas, 0 altas, 0 médias
- [ ] SonarQube: Quality Gate passed
- [ ] Complexidade ciclomática ≤ 10
- [ ] Duplicação ≤ 3%
- [ ] Todos os testes passando
- [ ] Lint/checkstyle sem violações
- [ ] Nenhum teste desabilitado sem justificativa
- [ ] Branch atualizada com main
- [ ] Code review aprovado

## Checklist adicional SQL / PL-SQL / Oracle

- [ ] Zero objetos com `STATUS = 'INVALID'` após deploy
- [ ] Zero warnings severos com `PLSQL_WARNINGS = 'ENABLE:ALL'`
- [ ] SQL dinâmico usa bind variables ou `DBMS_ASSERT`
- [ ] Plano de execução revisado (sem FTS inesperado)
- [ ] `COMMIT`/`ROLLBACK` explícitos e reverso documentado
- [ ] `00.setup.sql` com `ALTER SESSION` + `spool`
- [ ] `XX.validation.sql` presente e executado
- [ ] Header de versionamento atualizado
- [ ] Sem PAN/PII em literais, comentários ou `DBMS_OUTPUT`

# Ferramentas por stack

| Stack | Cobertura | Lint / SAST | Evidência |
|-------|-----------|-------------|-----------|
| Java | JaCoCo | SonarQube + Fortify | XML report |
| Node.js | Istanbul/nyc | ESLint + SonarQube + Fortify | lcov |
| Python | coverage.py | Ruff/Flake8 + SonarQube + Fortify | XML report |
| SQL / PL-SQL / Oracle | utPLSQL (`ut_coverage_reporter`) | SonarQube PL/SQL rules + Fortify SQL | Spool log + `USER_ERRORS` + EXPLAIN PLAN |

# Exemplos

## Bom: quality gate report com todos os thresholds
```markdown
## Quality Gate Report — payment-service PR #234

| Métrica | Threshold | Atual | Status |
|---------|-----------|-------|--------|
| Cobertura | ≥ 90% | 93.2% | ✅ |
| Fortify C/H/M | 0 | 0/0/0 | ✅ |
| SonarQube | Passed | Passed | ✅ |
| Complexidade | ≤ 10 | max 7 | ✅ |
| Duplicação | ≤ 3% | 1.8% | ✅ |
| Testes | All pass | 142/142 | ✅ |
| Lint | 0 errors | 0 | ✅ |

**Resultado: APPROVED ✔️**
```

## Bom: quality gate report PL/SQL (BAN-XXXXX)
```markdown
## Quality Gate Report — bankworks-core BAN-17270

| Métrica | Threshold | Atual | Status |
|---------|-----------|-------|--------|
| Objetos inválidos | 0 | 0 | ✅ |
| PLSQL_WARNINGS severos | 0 | 0 | ✅ |
| SQL dinâmico com bind | 100% | 100% | ✅ |
| Full table scan inesperado | 0 | 0 | ✅ |
| Script idempotente | Sim | Sim (MERGE) | ✅ |
| utPLSQL | All pass | 18/18 | ✅ |
| Spool SIT sem ORA- | 0 | 0 | ✅ |
| Rollback documentado | Sim | rollback-17270.sql | ✅ |

**Resultado: APPROVED ✔️**
```

## Ruim: PR sem métricas e com testes desabilitados
```
PR description: "Fix bug"
Cobertura: não verificada
3 testes @Disabled "TODO: fix later"
```

## Ruim: script PL/SQL sem evidência
```sql
-- Sem 00.setup.sql, sem spool, sem validação
EXECUTE IMMEDIATE 'UPDATE cards SET status = ''' || p_status || '''';
COMMIT;
```
Problemas: SQL injection, não idempotente, sem log, sem rollback.

# Escalation

- Cobertura < 90% → [BLOCKING] não aprovar, devolver para dev
- Fortify com findings médios+ → [BLOCKING] não aprovar, escalar para security
- Testes desabilitados sem justificativa → [BLOCKING] exigir habilitação ou justificativa formal
- Objeto PL/SQL inválido após deploy → [BLOCKING] não promover release
- SQL dinâmico com concatenação de input → [BLOCKING] escalar para security
- Script `scripts/BAN-XXXXX/` sem evidência de execução em SIT → [BLOCKING] devolver para dev

# Referências

- `.github/instructions/quality-gates.md`
- `.github/instructions/testing-strategy.md`
- `.github/instructions/testing.instructions.md`
- `.github/instructions/plsql.instructions.md`
- `.github/skills/plsql-performance/SKILL.md`

