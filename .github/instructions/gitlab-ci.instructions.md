# GitLab CI Instructions

Use estas instruções quando a mudança tocar pipelines GitLab CI/CD.

## Objetivo

Padronizar decisões e respostas do agente para configuração de pipelines `.gitlab-ci.yml`.

## Diretrizes

### Estrutura de stages padrão
```yaml
stages:
  - build
  - lint
  - test
  - security
  - quality
  - deploy-staging
  - deploy-prod
```

### Build
- Usar imagens Docker oficiais e versionadas (nunca `latest`)
- Cache de dependências: `.m2/repository` (Maven), `node_modules` (Node.js), `.cache/pip` (Python)
- Artifacts: JARs, binários, relatórios de testes com expiração definida
- Multi-stage builds para otimizar tamanho de imagem

### Lint
- Java: Checkstyle ou SpotBugs
- Node.js: ESLint + Prettier
- Python: Ruff + Black
- Lint deve bloquear o pipeline se houver violações

### Testes e cobertura
- Executar testes unitários e de integração em stages separadas
- Publicar relatório JUnit XML como artifact (`junit: report.xml`)
- Cobertura: publicar relatório e configurar regex para extração no GitLab
- Gate de cobertura ≥ 90% (ref: `.github/instructions/quality-gates.md`)

### Segurança — Fortify
- Fortify SAST e SCA em toda PR e pipeline de release
- Gate: 0 findings de severidade crítica, alta e média
- Relatório publicado como artifact para rastreabilidade
- Scan de secrets no código (hook `validate-no-secrets.sh`)

### Qualidade — SonarQube
- Análise de qualidade após testes (precisa de relatório de cobertura)
- Quality gate: passed (complexidade, duplicação, bugs, vulnerabilidades)
- Branch analysis habilitado para PRs

### Deploy
- Deploy para staging automático após quality gates
- Deploy para produção manual (require approval) ou via release tag
- Smoke tests obrigatórios após deploy em staging
- Rollback automatizado se smoke tests falharem

### Segurança do pipeline
- Nunca expor variáveis de secret em logs (`masked: true`, `protected: true`)
- Usar variables do GitLab CI para secrets — nunca hardcoded no YAML
- Restringir runners por tag para ambientes sensíveis
- Revisar permissões de CI/CD variables por ambiente

### Práticas
- DRY: usar `extends`, `!reference`, `include` para reutilizar jobs
- `rules` ao invés de `only/except` (deprecated)
- Timeout explícito por job: `timeout: 10m` (evitar jobs pendurados)
- `retry: 2` apenas para jobs com falhas transitórias (rede, registry)
- Tags de runner específicas para jobs pesados (build nativo, Fortify)

## Standards aplicáveis
- `.github/instructions/quality-gates.md` — gates por estágio do pipeline
- `.github/instructions/guardrails.md` — regras de segurança e qualidade
- `.github/instructions/testing-strategy.md` — estratégia de testes
