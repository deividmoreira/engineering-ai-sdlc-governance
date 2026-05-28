---
name: gitlab-pipeline-patterns
description: Padronizar pipelines GitLab para build, scan e testes.
category: build
appliesTo: [Java, Node.js, Python]
version: 1.0.0
---

# Objetivo

Padronizar pipelines GitLab CI/CD garantindo quality gates, scans de segurança e evidência de testes.

# Quando usar

- Ao criar ou revisar `.gitlab-ci.yml`
- Ao adicionar novos stages ou jobs ao pipeline
- Ao configurar quality gates, scans ou deploys
- Ao revisar componentes reutilizáveis de pipeline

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

# Escalation

- Pipeline sem stage de security: BLOCKING — adicionar Fortify scan
- Pipeline com deploy automático para produção sem approval: BLOCKING
- Pipeline sem coverage gate: escalar para Engineering Enablement

# Referências

- `.github/instructions/gitlab-ci.instructions.md`
- `.github/instructions/quality-gates.md` — gates por estágio
- `.github/instructions/guardrails.md` — regras de segurança e qualidade
