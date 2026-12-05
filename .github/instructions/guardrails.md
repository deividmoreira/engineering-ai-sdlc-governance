# Guardrails

Regras invioláveis do modelo operacional. Cada guardrail possui descrição, justificativa, mecanismo de enforcement e política de exceção.

## Segurança

### GR-SEC-01: Nenhum secret hardcoded em código ou configuração

- **Descrição**: Senhas, tokens, chaves de API, certificados e credenciais nunca devem estar em código-fonte, arquivos de configuração commitados ou variáveis expostas em logs
- **Justificativa**: Exposição de secrets é a causa raiz de incidentes de segurança mais frequentes e evitáveis
- **Enforcement**: Hook `validate-no-secrets.sh` (pre-commit/pre-PR) + Fortify SAST
- **Exceção**: Não permitida

### GR-SEC-02: Zero vulnerabilidades Fortify críticas, altas e médias

- **Descrição**: Nenhum finding Fortify de severidade crítica, alta ou média pode existir em código promovido a produção
- **Justificativa**: Vulnerabilidades conhecidas são risco operacional e regulatório imediato
- **Enforcement**: Hook `fortify-gate.sh` + CI pipeline (bloqueante)
- **Exceção**: Somente via `governance/exception-process.md` com aprovação DevSecOps, validade máxima 30 dias, plano de remediação documentado

### GR-SEC-03: Sem dados sensíveis em logs ou mensagens de erro

- **Descrição**: Logs, stack traces e mensagens de erro não devem conter PII, PCI, tokens, senhas ou dados regulados
- **Justificativa**: Logs são frequentemente acessados por equipes amplas e sistemas de agregação sem controle de acesso granular
- **Enforcement**: Skill `logging-sensitive-data-check` + code review + Fortify
- **Exceção**: Não permitida

### GR-SEC-04: Autenticação e autorização explícitas

- **Descrição**: Todo endpoint de API deve ter autenticação e autorização declaradas explicitamente. Endpoints públicos devem ser marcados intencionalmente
- **Justificativa**: Endpoints sem auth são a superfície de ataque mais explorada (OWASP A01:2021)
- **Enforcement**: Skill `api-authz-review` + code review
- **Exceção**: Somente endpoints de health check e readiness probe

### GR-SEC-05: Dependências verificadas contra CVEs

- **Descrição**: Todas as dependências devem ser verificadas contra bases de CVE conhecidas antes de promoção
- **Justificativa**: Supply chain attacks representam risco crescente (Log4Shell, Spring4Shell)
- **Enforcement**: Fortify SCA + `dependency-risk-review` skill
- **Exceção**: Somente via `governance/exception-process.md`

### GR-SEC-06: SBOM obrigatório antes de release

- **Descrição**: Todo serviço deve gerar e publicar um SBOM (Software Bill of Materials) em formato CycloneDX antes de toda release para produção
- **Justificativa**: SBOM é o pré-requisito para rastreabilidade de supply chain — sem ele não é possível responder rapidamente a vulnerabilidades em dependências (como Log4Shell)
- **Enforcement**: Hook `sbom-check.sh` (bloqueante) + CI pipeline
- **Exceção**: Scripts utilitários sem dependências externas. Requer registro via `governance/exception-process.md`

### GR-SEC-07: Licenças de dependências verificadas

- **Descrição**: Nenhuma dependência com licença GPL, AGPL ou sem licença pode ser incluída em software corporativo sem aprovação jurídica explícita
- **Justificativa**: Licenças copyleft podem contaminar código proprietário e gerar risco legal e regulatório
- **Enforcement**: Hook `dependency-license-check.sh` (alerta) + `.github/instructions/supply-chain-security.md` tabela de licenças
- **Exceção**: Aprovação jurídica documentada via `governance/exception-process.md`

## Qualidade

### GR-QUA-01: Cobertura de testes ≥ 90%

- **Descrição**: Todo serviço deve manter cobertura de testes total ≥ 90%, com distribuição mínima de 70% unitários, 20% integração, 10% e2e/contrato
- **Justificativa**: Cobertura alta é pré-requisito para entrega contínua segura e detecção precoce de regressões
- **Enforcement**: Hook `coverage-gate.sh` + SonarQube quality gate (bloqueante)
- **Exceção**: Somente via `governance/exception-process.md`, validade 30 dias, plano de aumento documentado

### GR-QUA-02: Toda mudança acompanhada de testes

- **Descrição**: Código novo ou alterado deve incluir testes automatizados que cubram a lógica modificada
- **Justificativa**: Mudança sem teste é dívida técnica imediata e risco de regressão
- **Enforcement**: Code review + delta coverage ≥ 90% no SonarQube
- **Exceção**: DTOs puros, configuração, código gerado

### GR-QUA-03: Complexidade ciclomática ≤ 10

- **Descrição**: Nenhum método deve exceder complexidade ciclomática de 10
- **Justificativa**: Métodos complexos são mais difíceis de testar, manter e revisar
- **Enforcement**: SonarQube (bloqueante)
- **Exceção**: Somente via `governance/exception-process.md` com justificativa técnica

### GR-QUA-04: Code review obrigatório

- **Descrição**: Toda mudança deve passar por code review antes de merge. Mudanças críticas exigem 2 aprovações
- **Justificativa**: Revisão por pares é a última linha de defesa contra defeitos e vulnerabilidades
- **Enforcement**: GitLab merge rules (bloqueante)
- **Exceção**: Não permitida (hotfixes seguem o SLA de 1 hora, não pula review)

### GR-QUA-05: Duplicação de código ≤ 3%

- **Descrição**: O percentual de código duplicado não deve exceder 3% do projeto
- **Justificativa**: Duplicação propaga bugs e dificulta manutenção
- **Enforcement**: SonarQube (bloqueante)
- **Exceção**: Somente via `governance/exception-process.md`

## Operabilidade

### GR-OPS-01: Documentação OpenAPI obrigatória para APIs REST

- **Descrição**: Toda API REST deve ter spec OpenAPI 3.0+ atualizada, refletindo 100% dos endpoints
- **Justificativa**: Contratos documentados são pré-requisito para interoperabilidade, testes de contrato e onboarding
- **Enforcement**: Hook `openapi-validate.sh` (bloqueante)
- **Exceção**: APIs internas de health/metrics (endpoints operacionais)

### GR-OPS-02: Observabilidade mínima obrigatória

- **Descrição**: Todo serviço deve ter logs estruturados (JSON), métricas RED (Rate, Error, Duration), health check e trace correlation
- **Justificativa**: Sistemas sem observabilidade são inoperáveis em incidentes
- **Enforcement**: Skill `release-readiness` + code review
- **Exceção**: Não permitida

### GR-OPS-03: Runbook obrigatório para serviços em produção

- **Descrição**: Todo serviço em produção deve ter runbook documentado em `docs/runbooks/`
- **Justificativa**: SRE e plantão precisam de guia operacional para responder a incidentes
- **Enforcement**: Hook `release-readiness-check.sh` (alerta)
- **Exceção**: Serviços em fase piloto (máximo 60 dias)

### GR-OPS-04: Rollback plan documentado para toda release

- **Descrição**: Toda release deve documentar critérios de rollback e passos de reversão
- **Justificativa**: Releases sem plano de rollback ampliam o blast radius de incidentes
- **Enforcement**: Skill `release-readiness` + checklist de release
- **Exceção**: Não permitida

### GR-OPS-05: README padronizado

- **Descrição**: Todo repositório deve ter README com seções obrigatórias: propósito, setup local, endpoints (se API), variáveis de ambiente, observabilidade, runbook reference
- **Justificativa**: README é o ponto de entrada para onboarding e operação
- **Enforcement**: Hook `release-readiness-check.sh` (bloqueante para README ausente)
- **Exceção**: Não permitida

### GR-OPS-06: SLO obrigatório para serviços em produção

- **Descrição**: Todo serviço em produção deve ter SLOs definidos em `docs/slo.md` com SLIs, metas, error budget policy e alertas de burn rate configurados
- **Justificativa**: Sem SLOs, não há acordo sobre o que "funcionando" significa, impossibilitando decisões baseadas em dados sobre confiabilidade e feature velocity
- **Enforcement**: Hook `slo-definition-check.sh` (alerta antes de release) + code review de `docs/slo.md`
- **Exceção**: Serviços em fase piloto (máximo 60 dias) ou internal tools sem SLA de produto

### GR-OPS-07: Logging padronizado Splunk/Dynatrace

- **Descrição**: Todo serviço deve usar structured logging JSON single-line com campos compatíveis Splunk CIM (timestamp ISO 8601 UTC, level, service, environment, traceId, event.category) e Dynatrace context propagation (dt.trace_id, dt.span_id via OneAgent). Frontend deve integrar Dynatrace RUM para monitoramento client-side
- **Justificativa**: Logs não padronizados impossibilitam correlação entre Splunk (busca/alerta) e Dynatrace (tracing/APM), aumentam MTTR em incidentes e inviabilizam dashboards cross-service
- **Enforcement**: Hook `logging-standards-check.sh` (CI pipeline — bloqueante) + workspace hook `logging-guard.json` + code review
- **Exceção**: CLIs, scripts utilitários e batch jobs sem deploy em produção. Requer registro via `governance/exception-process.md`

## Frontend / Design System

### GR-FDS-01: Design tokens obrigatórios — sem valores hardcoded

- **Descrição**: Nenhum valor de cor, espaçamento, tipografia ou border-radius deve ser hardcoded no código. Todos os valores visuais devem vir de design tokens (CSS custom properties, constantes Tailwind ou constantes Dart)
- **Justificativa**: Tokens são a única fonte de verdade para consistência visual e suportam temas, dark mode e white-label
- **Enforcement**: Hook `design-token-check.sh` (pre-commit + CI pipeline — bloqueante) + code review
- **Exceção**: Valores de terceiros que não suportam variáveis (ex: SVG inline em bibliotecas externas). Requer registro via `governance/exception-process.md`

### GR-FDS-02: Acessibilidade WCAG 2.1 AA obrigatória

- **Descrição**: Todo componente e página deve cumprir WCAG 2.1 nível AA — contraste mínimo 4.5:1 (texto normal), 3:1 (texto grande), touch targets ≥ 44×44px, navegação por teclado funcional, ARIA correto
- **Justificativa**: Acessibilidade é requisito legal (LGPD Art. 46, ADA) e de inclusão. Falhas geram risco regulatório e de reputação
- **Enforcement**: Hook `accessibility-check.sh` (axe-core) + skill `accessibility-testing` + code review
- **Exceção**: Não permitida

### GR-FDS-03: Storybook obrigatório para componentes de UI

- **Descrição**: Todo componente do design system e componente reutilizável de produto deve ter stories no Storybook (React/Angular) ou golden tests (Flutter), com mínimo 3 stories (default, variantes, edge cases) e tag `autodocs`
- **Justificativa**: Storybook é a documentação viva do design system e habilita testes visuais, revisão de a11y e onboarding
- **Enforcement**: Hook `storybook-check.sh` (bloqueante) + code review
- **Exceção**: Componentes internos de layout sem variantes (1 story aceito). Registro via `governance/exception-process.md`

### GR-FDS-04: Paridade cross-framework obrigatória

- **Descrição**: Componentes do design system implementados em mais de um framework (React, Angular, Flutter) devem manter paridade visual e funcional — mesmas variantes, mesmos tokens, mesma API (adaptada ao idioma do framework)
- **Justificativa**: Paridade garante experiência consistente para usuários finais independente da plataforma
- **Enforcement**: Skill `component-api-review` + skill `visual-regression-testing` (Chromatic + golden tests) + code review
- **Exceção**: Funcionalidades nativas de plataforma sem equivalente (ex: `Cupertino` widgets sem equivalente web). Requer ADR documentando a diferença

### GR-FDS-05: Budget de performance frontend obrigatório

- **Descrição**: Aplicações frontend devem respeitar budgets: bundle principal ≤ 200 KB (gzip), LCP ≤ 2.5s, FID ≤ 100ms, CLS ≤ 0.1, Lighthouse ≥ 90 em performance, acessibilidade e best practices
- **Justificativa**: Performance é UX — aplicações lentas causam abandono, afetam conversão e prejudicam SEO
- **Enforcement**: Hook `frontend-performance-check.sh` (bloqueante para bundle size) + Lighthouse CI
- **Exceção**: Aplicações com dependências pesadas legadas — plano de redução obrigatório via `governance/exception-process.md`, validade 60 dias

## Inteligência Artificial

### GR-AI-01: Nenhum PR gerado exclusivamente por IA sem revisão humana

- **Descrição**: Nenhum código gerado integralmente por ferramenta de IA pode ser mergeado sem revisão humana explícita. O developer é o responsável pelo código, independente da origem
- **Justificativa**: Complacência com saída de IA é um risco comprovado — código gerado por AI pode conter vulnerabilidades sutis, lógica incorreta ou dívida técnica não detectável automaticamente
- **Enforcement**: Code review obrigatório (Git branch protection) + checklist de revisão de código com IA em `.github/instructions/ai-usage-policy.md`
- **Exceção**: Não permitida

### GR-AI-02: Dados PCI, PII e sensíveis proibidos em prompts de AI

- **Descrição**: Nenhum dado real regulado (PCI DSS in-scope, PII, credenciais, secrets, tokens, dados de clientes) pode ser incluído em prompts enviados a ferramentas de IA
- **Justificativa**: Prompts são enviados para servidores externos e podem ser usados para treinamento. Violações podem gerar infrações LGPD, PCI DSS e contratual
- **Enforcement**: Treinamento obrigatório + hook `ai-tool-check.sh` (configuração de exclusão de arquivos sensíveis) + auditoria semestral
- **Exceção**: Não permitida

### GR-AI-03: Somente ferramentas de IA do catálogo corporativo aprovado

- **Descrição**: Apenas ferramentas listadas em `governance/ai-governance.md` (catálogo aprovado) podem ser usadas em ambiente corporativo. GitHub Copilot, Copilot Chat e Copilot Agents são os únicos aprovados atualmente
- **Justificativa**: Ferramentas não aprovadas não passaram por avaliação de segurança, data residency ou compliance corporativo
- **Enforcement**: Hook `ai-tool-check.sh` (pre-PR, verifica extensões e dependências) + onboarding + auditoria
- **Exceção**: Trial temporário (máximo 30 dias) mediante abertura de issue de governança e aprovação de Engineering Enablement + DevSecOps

### GR-AI-04: Código gerado por IA sujeito a todos os guardrails existentes

- **Descrição**: Código gerado ou auxiliado por ferramentas de IA está sujeito aos mesmos guardrails de segurança, qualidade, operabilidade e design system que qualquer outro código. A origem do código não altera os requisitos
- **Justificativa**: Nenhum pipeline de qualidade pode ter exceção por "veio de IA" — a responsabilidade técnica permanece do developer
- **Enforcement**: CI pipeline (todos os checks existentes aplicam-se) + code review
- **Exceção**: Não permitida

## Resumo de enforcement

| Guardrail | Hook/CI | Code review | Manual |
|-----------|---------|-------------|--------|
| GR-SEC-01 | `validate-no-secrets.sh` | ✓ | — |
| GR-SEC-02 | `fortify-gate.sh` | — | — |
| GR-SEC-03 | Fortify | ✓ | — |
| GR-SEC-04 | — | ✓ | — |
| GR-SEC-05 | Fortify SCA | — | — |
| GR-SEC-06 | `sbom-check.sh` | — | — |
| GR-SEC-07 | `dependency-license-check.sh` | ✓ | ✓ |
| GR-QUA-01 | `coverage-gate.sh` + SonarQube | — | — |
| GR-QUA-02 | SonarQube delta | ✓ | — |
| GR-QUA-03 | SonarQube | — | — |
| GR-QUA-04 | GitLab merge rules | ✓ | — |
| GR-QUA-05 | SonarQube | — | — |
| GR-OPS-01 | `openapi-validate.sh` | ✓ | — |
| GR-OPS-02 | — | ✓ | — |
| GR-OPS-03 | `release-readiness-check.sh` | — | — |
| GR-OPS-04 | — | — | ✓ |
| GR-OPS-05 | `release-readiness-check.sh` | — | — |
| GR-OPS-06 | `slo-definition-check.sh` | ✓ | — |
| GR-FDS-01 | `design-token-check.sh` (pre-commit + CI) | ✓ | — |
| GR-FDS-02 | `accessibility-check.sh` | ✓ | — |
| GR-FDS-03 | `storybook-check.sh` | ✓ | — |
| GR-FDS-04 | — | ✓ | — |
| GR-FDS-05 | `frontend-performance-check.sh` | — | — |
| GR-AI-01 | — | ✓ | — |
| GR-AI-02 | — | ✓ | ✓ |
| GR-AI-03 | `ai-tool-check.sh` | ✓ | — |
| GR-AI-04 | CI pipeline | ✓ | — |

## Referências

- `.github/instructions/quality-gates.md` — metas numéricas detalhadas
- `governance/exception-process.md` — processo de exceção para guardrails com exceção permitida
- `.github/instructions/secure-coding.md` — práticas detalhadas de segurança
- `.github/instructions/testing-strategy.md` — estratégia de testes
