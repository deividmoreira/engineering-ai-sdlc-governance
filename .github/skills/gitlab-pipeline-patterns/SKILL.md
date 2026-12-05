---
name: gitlab-pipeline-patterns
description: Padronizar pipelines GitLab para build, scan e testes.
category: build
appliesTo: [Java, Node.js, Python, SQL, PL/SQL, Oracle]
version: 1.1.0
---

# Objetivo

Padronizar pipelines GitLab CI/CD garantindo quality gates, scans de segurança e evidência de testes.

# Quando usar

- Ao criar ou revisar `.gitlab-ci.yml`
- Ao adicionar novos stages ou jobs ao pipeline
- Ao configurar quality gates, scans ou deploys
- Ao revisar componentes reutilizáveis de pipeline
- Ao alterar pipelines de banco de dados Oracle (Liquibase, scripts `scripts/BAN-XXXX/`, objetos em `src/`)

# Instruções

1. Verifique a estrutura de stages: `build → lint → test → security → quality → deploy-staging → deploy-prod`
2. Confirme que imagens Docker são versionadas (nunca `latest`)
3. Valide cache de dependências configurado (.m2, node_modules, .cache/pip)
4. Verifique gates bloqueantes: cobertura ≥ 90%, Fortify 0 C/H/M, SonarQube passed
5. Confirme que relatórios de testes são publicados como artifacts (JUnit XML)
6. Verifique scan Fortify (SAST + SCA) em toda PR
7. Confirme que secrets usam CI/CD variables masked e protected
8. Valide que deploy para produção requer aprovação manual ou release tag
9. Verifique retry/timeout configurados adequadamente
10. Confirme uso de `rules` (não `only/except`)
11. Para stacks SQL/PL-SQL/Oracle, aplique adicionalmente a seção "Pipelines Oracle / PL-SQL" abaixo

# Pipelines Oracle / PL-SQL

Pipelines de banco não compilam artefatos nem rodam testes de aplicação — os gates equivalentes são **validação sintática, revisão de DDL/DML e rollback**.

1. Reutilize o template corporativo via `include` (`fiserv-templates-backend/pl-sql`, arquivo `plsql.yml`) com `ref` fixado — nunca duplique jobs localmente
2. Fixe `ref` em tag/commit; `ref: main` só é aceitável se o template for versionado e auditado
3. Valide o changelog Liquibase com `liquibase validate` e `liquibase update-sql` (dry-run) antes de qualquer `update`
4. Publique o SQL gerado pelo dry-run como artifact — é a evidência de revisão do que será aplicado
5. Ative `spool` nos scripts e publique o `.log` como artifact para rastreabilidade da execução
6. Verifique que objetos inválidos são recompilados (`FSV_UTIL.recompila_invalidos` via `liquibase/recompile/recompile.xml`) e que o job falha se restarem objetos inválidos
7. Scripts de `scripts/BAN-XXXX/` não entram no changelog — o job que os aplica deve ser explícito, idempotente e manual em produção
8. Fortify SCA/SAST cobre PL/SQL: gate de SQL injection (concatenação dinâmica sem `bind variable`) é bloqueante

## Checklist específico Oracle / PL-SQL

- [ ] Ordem de ambientes SIT → UAT → MAIN, com produção `when: manual`
- [ ] Log de `spool` publicado como artifact
- [ ] Job de recompilação falha se houver objetos inválidos remanescentes
- [ ] Rollback declarado (changeset `rollback` ou script reverso versionado)
- [ ] Scripts `scripts/BAN-XXXX/` aplicados por job explícito e manual em produção

# Checklist de verificação

- [ ] Stages seguem a ordem padrão (build → lint → test → security → quality → deploy)
- [ ] Imagens Docker com tag versionada (não `latest`)
- [ ] Cache de dependências habilitado
- [ ] Testes executados com relatório JUnit XML como artifact
- [ ] Cobertura extraída e configurada no GitLab (regex)
- [ ] Fortify SAST + SCA habilitado e bloqueante
- [ ] SonarQube analysis com quality gate
- [ ] Secrets via CI/CD variables (masked, protected) — nunca no YAML
- [ ] Deploy produção com aprovação manual
- [ ] Timeout explícito por job
- [ ] DRY: reutilizar via `extends`, `!reference`, `include`

# Exemplos

## Bom: pipeline com todos os gates
```yaml
stages:
  - build
  - lint
  - test
  - security
  - quality
  - deploy

test:
  stage: test
  script:
    - ./mvnw verify
  artifacts:
    reports:
      junit: target/surefire-reports/*.xml
    paths:
      - target/site/jacoco/
  coverage: '/Total.*?([0-9]{1,3})%/'
  rules:
    - if: $CI_PIPELINE_SOURCE == "merge_request_event"
```

## Ruim: pipeline sem gates
```yaml
stages:
  - build
  - deploy

build:
  script: mvn package -DskipTests  # Pula testes!

deploy:
  script: kubectl apply -f deploy.yml  # Deploy direto sem quality gate!
```

## Bom: pipeline Oracle / PL-SQL com dry-run e aprovação manual
```yaml
include:
  - project: 'latam/latam/devsecops-latam-gitlab-ci/fiserv-templates-backend/pl-sql'
    ref: v1.4.0            # ref versionada, não `main`
    file: 'plsql.yml'

stages:
  - validate
  - security
  - deploy-sit
  - deploy-prod

liquibase:validate:
  stage: validate
  script:
    - liquibase --changeLogFile=liquibase/changelog-master.xml validate
    - liquibase --changeLogFile=liquibase/changelog-master.xml update-sql > dry-run.sql
  artifacts:
    paths:
      - dry-run.sql        # evidência do que será aplicado
    expire_in: 30 days
  timeout: 10m
  rules:
    - if: $CI_PIPELINE_SOURCE == "merge_request_event"

liquibase:update:prod:
  stage: deploy-prod
  script:
    - liquibase --changeLogFile=liquibase/changelog-master.xml update
  environment: production
  when: manual                # produção nunca automática
  rules:
    - if: $CI_COMMIT_TAG
```

## Ruim: pipeline Oracle sem dry-run nem rollback
```yaml
deploy:
  script:
    - sqlplus BW3/$DB_PASSWORD@PRD @scripts/BAN-17270/00.setup.sql  # senha em linha de comando (vaza em ps/log)
    - liquibase update                                              # sem validate/dry-run, direto em produção
```

# Escalation

- Pipeline sem stage de security: BLOCKING — adicionar Fortify scan
- Pipeline com deploy automático para produção sem approval: BLOCKING
- Pipeline sem coverage gate: escalar para Engineering Enablement
- Mudança de schema sem rollback declarado (changeset ou script reverso): BLOCKING
- Credencial Oracle ou wallet versionada no repositório / exposta em linha de comando: BLOCKING — escalar para `fiserv-security`
- Alteração no template corporativo PL/SQL compartilhado: escalar para DBA + Engineering Enablement

# Referências

- `.github/instructions/gitlab-ci.instructions.md`
- `.github/instructions/quality-gates.md` — gates por estágio
- `.github/instructions/guardrails.md` — regras de segurança e qualidade
- `.github/instructions/plsql.instructions.md` — padrões Oracle PL/SQL
- `.github/skills/plsql-performance/SKILL.md` — análise de performance de scripts
- `liquibase/changelog-master.xml` — changelog aplicado pelo pipeline
- `.gitlab-ci.yml` — include do template corporativo PL/SQL deste repositório
