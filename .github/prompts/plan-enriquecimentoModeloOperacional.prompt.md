# Plano: Enriquecimento do Modelo Operacional AI-SDLC Governance

O repositório está hoje ~35% completo: tem boa estrutura organizacional mas os conteúdos são esqueletos genéricos. O plano transforma isso em um padrão operacional completo com metas numéricas, enforcement automatizado, suporte multi-stack (Java, Node.js, Python), e conteúdo acionável. Todo conteúdo em português.

---

## Fase 1: Fundação — Standards & Guardrails *(prioridade máxima)*

1. **Criar** `.github/instructions/quality-gates.md` — Metas numéricas obrigatórias: cobertura ≥ 90%, Fortify 0 critical/high/medium, OpenAPI obrigatório, complexidade ciclomática ≤ 10, code review mínimo 1 approval
2. **Criar** `.github/instructions/guardrails.md` — Regras invioláveis por categoria (segurança, qualidade, operabilidade), cada uma com descrição, justificativa, enforcement (hook/CI/manual) e política de exceção
3. **Enriquecer** `.github/instructions/testing-strategy.md` — Meta 90%, pirâmide de testes (70/20/10), regras por stack (JUnit5/Jest/pytest), exceções documentadas
4. **Enriquecer** `.github/instructions/secure-coding.md` — Mapeamento OWASP Top 10, meta zero vulns Fortify, SLAs de remediação (crítica=24h, alta=72h, média=1 semana), criptografia/TLS
5. **Enriquecer** `.github/instructions/api-standards.md` — OpenAPI 3.0+ obrigatório, códigos HTTP padronizados, estrutura de erro padrão (code/message/details/traceId), versionamento por path, rate limiting, paginação
6. **Enriquecer** `.github/instructions/branching-pr-policy.md` — Naming convention (feature/, bugfix/, hotfix/), template de PR, quality gates para merge
7. **Criar** `.github/instructions/code-review-standards.md` — Checklist por dimensão (design, segurança, testes, performance), severidade de comentários (blocking/suggestion/nit), SLA de review (4h normal, 1h hotfix)
8. **Criar** `.github/instructions/documentation-standards.md` — Padrão README (seções obrigatórias), ADR obrigatório, runbook obrigatório, changelog semântico, OpenAPI como doc viva
9. **Enriquecer** `.github/instructions/observability.md` — SLO/SLI obrigatórios, log JSON com campos obrigatórios, métricas RED, alertas com runbook reference

---

## Fase 2: Instructions — De Templates para Guias Acionáveis *(paralela com Fase 1)*

10. **Enriquecer 8 instructions existentes** — Cada uma com 10-15 regras específicas ao invés das 4 genéricas atuais:
    - `java.instructions.md`, `springboot.instructions.md`, `quarkus.instructions.md`, `testing.instructions.md`, `gitlab-ci.instructions.md`, `openshift.instructions.md`, `aws.instructions.md`, `pci-data-handling.instructions.md`
11. **Criar 6 novas instructions** para multi-stack e novos domínios:
    - `nodejs.instructions.md`, `python.instructions.md`, `openapi.instructions.md`, `docker.instructions.md`, `code-review.instructions.md`, `fortify.instructions.md`

---

## Fase 3: Skills — Enriquecimento Profundo *(depende de 3.1 para template)*

12. **Definir novo padrão de SKILL.md** — Frontmatter expandido (name, description, category, severity, appliesTo, version), instruções detalhadas (5-10 passos específicos), checklist mínimo 5 items, exemplos concretos (bom vs ruim), referências a standards, escalation criteria
13. **Enriquecer 30 skills existentes** seguindo o novo padrão — todos os 6 de build, 5 de design, 4 de discovery, 5 de release-ops, 5 de security, 5 de test
14. **Criar 6 skills novos** para cobrir gaps:
    - `.github/skills/nodejs-service-.github/instructions/SKILL.md`
    - `.github/skills/python-service-.github/instructions/SKILL.md`
    - `.github/skills/docker-best-practices/SKILL.md`
    - `.github/skills/openapi-design/SKILL.md`
    - `.github/skills/fortify-remediation/SKILL.md`
    - `.github/skills/coverage-enforcement/SKILL.md`

---

## Fase 4: Hooks — Enforcement Automatizado *(paralela após Fase 1)*

15. **Enriquecer** `ci-hooks/pre-pr-check.sh` — Adicionar lint, execução de testes, verificação de cobertura ≥ 90%, check de findings Fortify
16. **Enriquecer** `ci-hooks/release-readiness-check.sh` — Adicionar check de spec OpenAPI, ADR, runbook, relatório de cobertura
17. **Criar 6 novos hooks**: `coverage-gate.sh`, `fortify-gate.sh`, `openapi-validate.sh`, `secret-scan.sh`, `lint-check.sh`, `pr-description-check.sh`
18. **Atualizar** `ci-hooks/readme.md` — Documentação completa com tabela de hooks por momento (pre-commit, pre-PR, merge-gate, release-gate)

---

## Fase 5: Agents — Comportamento Detalhado *(paralela com Fase 4)*

19. **Enriquecer 5 agents** — Para cada um: description expandida, lista de skills que invoca, decision tree, quando escala, exemplos de output esperado
    - `architect.agent.md` → skills: adr-generator, resilience-pattern-checker, api-contract-review
    - `reviewer.agent.md` → referência a code-review-standards, severidade de comments
    - `tester.agent.md` → meta 90%, skills de test
    - `security.agent.md` → todas skills de security, severity classification
    - `release-manager.agent.md` → quality gates, go/no-go criteria

---

## Fase 6: Métricas & Governance *(paralela com Fases 4-5)*

20. **Enriquecer** `governance/adoption-metrics.md` — Metas numéricas, frequência de medição, tooling (JaCoCo, Istanbul, coverage.py, Fortify, SonarQube)
21. **Enriquecer** `governance/review-checklist.md` — Scoring 0-5, pass/fail thresholds, SLAs
22. **Enriquecer** `governance/security-approval.md` — Sign-off requirements, escalation, audit trail
23. **Criar** `governance/exception-process.md` — Processo de waiver de guardrails

---

## Fase 7: Catálogo & Documentação Central *(última, após todas as demais)*

24. **Atualizar** `CATALOG.md` — Adicionar todos os novos assets, coluna de maturidade
25. **Atualizar** `README.md` — Quick-start atualizado, tabela de quality gates, diagrama do fluxo operacional
26. **Atualizar** `CHANGELOG.md` — Release notes v0.3.0
27. **Atualizar** `VERSION` — Bump para 0.3.0

---

## Arquivos relevantes

**~30 arquivos a modificar** (standards, instructions, skills, agents, hooks, governance, root docs)
**~23 arquivos novos** (4 standards, 6 instructions, 6 skills, 6 hooks, 1 governance)

## Verificação

1. Executar `scripts/validate-skills.sh` — todos os novos skills com SKILL.md
2. Verificar que todo skill novo está listado no CATALOG.md
3. Verificar cross-references: quality-gates.md referenciado por hooks, skills e agents
4. Executar cada hook em bash para validar sintaxe (`bash -n ci-hooks/*.sh`)
5. Confirmar que cada guardrail tem enforcement documentado
6. Grep "90%" nos 5 arquivos esperados (quality-gates, testing-strategy, quality-gate-readiness/SKILL, coverage-enforcement/SKILL, coverage-gate.sh)
7. Grep "zero críticas" nos 4 arquivos esperados (quality-gates, secure-coding, fortify-remediation/SKILL, fortify-gate.sh)
8. Confirmar Node.js e Python em instructions, skills e testing-strategy
9. Confirmar OpenAPI em api-standards, openapi.instructions, openapi-design/SKILL, openapi-validate.sh
10. Confirmar todo conteúdo em português

## Decisões

- **Escopo**: Apenas enriquecimento do repositório de governança (sem templates de projeto reais com pom.xml, Dockerfile etc.)
- **Stack**: Multi-stack — Java/Spring Boot, Java/Quarkus, Node.js/TypeScript, Python
- **Fortify**: Já integrado no pipeline; skill focado em remediação e interpretação
- **Idioma**: Todo conteúdo em português
- **Metas**: 90% cobertura unitária, zero vulns Fortify C/H/M
- **Templates/Examples**: Mantidos como shells (fora do escopo)

## Considerações

1. **Paralelismo**: Fases 1-2 em paralelo. Fase 3 depende do template de skill (step 12). Fases 4-6 em paralelo após Fase 1. Fase 7 por último.
2. **Volume**: ~60 arquivos modificados + ~23 novos. Recomendo implementar fase por fase para review incremental.
3. **Versionamento**: Toda mudança entra como v0.3.0.
