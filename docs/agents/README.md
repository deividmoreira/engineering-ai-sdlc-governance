# Fiserv SDLC Agents — Detalhes, Exemplos e Fluxos

> Este documento complementa o índice enxuto em [AGENTS.md](../../AGENTS.md). Aqui ficam os detalhes de cada agente (cobertura, critérios, exemplos de uso), os fluxos típicos ponta a ponta, os padrões de invocação e o guia de troubleshooting.

---

## Agentes Disponíveis

### 1. `fiserv-plan` — Agente de Planejamento

**Responsabilidade**: Transformar requisitos em planos de implementação estruturados e aderentes a governança.

**Quando invocar**:
- Nova feature
- Bugfix complexo
- Mudança arquitetural
- Integração com novo serviço externo
- Refatoração em escala

**Saídas**:
- Plano detalhado em `/memories/session/plan.md`, apresentado também no chat, com o [template autocontido do agente](../../.github/agents/fiserv-plan.agent.md#template-do-plano), inspirado na organização do exemplo do Spec Kit
- Contexto técnico comprovado no repositório: stack, versões, dependências, persistência, testes, plataforma, metas e restrições
- Arquitetura atual e proposta: componentes, responsabilidades, fluxos, contratos, compatibilidade, migração e rollback quando aplicáveis
- Diagrama Mermaid obrigatório quando houver mudança arquitetural, com explicação do antes/depois; sem mudança, justificativa explícita de não aplicabilidade
- Árvore concreta de código, testes e documentação por repositório, distinguindo itens existentes, novos, alterados e removidos
- Fases com arquivos/símbolos, dependências, critérios de saída e rastreabilidade entre requisitos e verificações
- Gates reavaliados após o design e justificativa de complexidade adicional/alternativas rejeitadas, sem dispensar guardrails
- Identificação de riscos e ADRs necessários
- DoD planejado com fase final obrigatória de validação pelo `fiserv-dod` (planejamento não equivale a aprovação da implementação)
- TechDocs planejadas

O agente permanece exclusivo de planejamento: árvores, diagramas e comandos de verificação são permitidos, mas código de implementação não. O formato não exige instalação do Spec Kit nem sua estrutura de diretórios. Dados desconhecidos são marcados como pendência; dúvidas bloqueantes devem ser resolvidas antes de solicitar aprovação.

**Handoffs oferecidos**:
- ▶ Start Implementation → `fiserv-implementation`
- 🔒 Security Pre-flight → `fiserv-security`
- ✅ Validate DoD → `fiserv-dod`
- 📄 Generate TechDocs → `fiserv-techdocs`

**Exemplo de uso**:
```
@fiserv-plan
Planejar nova feature: integração com API de pagamento externa (Stripe)
- Autenticação via webhook
- Retry automático com exponential backoff
- Logging de transações em conformidade PCI
```

---

### 2. `fiserv-implementation` — Agente de Implementação

**Responsabilidade**: Executar tarefas de codificação em qualquer stack, seguindo o plano e padrões corporativos.

**Detecção automática de stack**:
- `pom.xml` → Java + Maven
- `package.json` → Node.js / TypeScript
- `requirements.txt` / `pyproject.toml` → Python
- `pubspec.yaml` → Dart / Flutter
- `build.gradle` / `build.gradle.kts` → Java / Kotlin + Gradle
- Outros: Go, .NET, Rust

**Garantias durante implementação**:
- ✅ Guardrails ativos (GR-SEC-01..07, GR-LOG-01, etc.)
- ✅ Padrões de código corporativos
- ✅ Testes colaterais
- ✅ Logging estruturado compatível Splunk/Dynatrace
- ✅ README/doc atualizado se necessário

**Handoffs oferecidos**:
- ✅ Validate DoD → `fiserv-dod`
- 🔒 Security Review → `fiserv-security`
- 📄 Generate TechDocs → `fiserv-techdocs`
- 🔙 Back to Plan → `fiserv-plan` (se blocker)

**Exemplo de uso**:
```
@fiserv-implementation
Implemente o plano em /memories/session/plan.md para integração Stripe
```

---

### 3. `fiserv-dod` — Orquestrador de Definition of Done

**Responsabilidade**: Orquestrar e validar os 6 critérios obrigatórios de qualidade.

**Etapas obrigatórias** (sequenciais, bloqueantes):

```
Etapa 1 — Cobertura de testes (min. 90%)
  ↓
Etapa 2 — Security review (zero findings Crítico/Alto)
  ↓
Etapa 3 — Architecture review (resiliência, patterns)
  ↓
Etapa 4 — OpenAPI validation (se houver API nova/alterada)
  ↓
Etapa 5 — Code review corporativo (6 dimensões)
  ↓
Etapa 6 — TechDocs (README, runbook, ADR se necessário)
```

**Saídas**:
- Relatório DoD com resultado de cada etapa
- Aprovação ou bloqueio com motivos
- Recomendação de próximo passo (Go → Release, No-Go → Revisão)

**Handoffs oferecidos**:
- Release Check → `fiserv-release` (se DoD aprovado)
- Back to Plan → `fiserv-plan` (se bloqueado)

**Quando invocar**:
- Ao concluir uma tarefa de desenvolvimento
- Antes de abrir PR para main/release
- Validação pós-implementação

**Exemplo de uso**:
```
@fiserv-dod
Valide o DoD desta tarefa conforme o plano em /memories/session/plan.md
```

---

### 4. `fiserv-security` — Agente de Segurança

**Responsabilidade**: Análise profunda de segurança cobrindo OWASP Top 10, CVEs, secrets, PCI/PII e compliance.

**Cobertura**:
- ✅ OWASP Top 10 (Injection, Broken Auth, XSS, CSRF, XXE, etc.)
- ✅ Auth/Authz (JWT, OAuth2, RBAC validation)
- ✅ Gestão de secrets (vault, env vars, key rotation)
- ✅ Criptografia (TLS 1.2+, key sizes, IV handling)
- ✅ Proteção de dados sensíveis (PCI/PII em logs, storage, transmissão)
- ✅ Análise de dependências (CVEs, license risks)
- ✅ Findings Fortify (SAST e SCA)
- ✅ Compliance PCI DSS quando aplicável

**Classificação de severidade**:
- 🔴 **Crítico**: Exploração trivial, risco imediato → Bloqueia DoD
- 🟠 **Alto**: Exploração viável, impacto significativo → Bloqueia DoD
- 🟡 **Médio**: Exploração complexa ou impacto limitado → Warning, não bloqueia
- 🔵 **Baixo**: Exploração especulativa ou impacto mínimo → Informacional

**Handoffs oferecidos**:
- Code Review → `fiserv-reviewer` (após segurança aprovada)
- Validate DoD (Full) → `fiserv-dod` (para continuar etapas)

**Quando invocar**:
- Novo endpoint de API
- Mudança em autenticação/autorização
- Adição de dependência externa
- Mudança em manipulação de dados sensíveis
- PR com findings Fortify

**Exemplo de uso**:
```
@fiserv-security
Realize análise de segurança profunda:
- OWASP Top 10
- Secrets, credentials, PII/PCI
- Dependências e CVEs
- Auth/Authz em novo endpoint POST /api/payments
```

---

### 5. `fiserv-reviewer` — Agente de Code Review Técnico

**Responsabilidade**: Revisar código nas 6 dimensões, garantindo qualidade e aderência a padrões.

**Dimensões de revisão**:
1. **Design**: Arquitetura, patterns, composição, DRY
2. **Segurança**: Check superficial (profunda é do security agent)
3. **Testes**: Cobertura, qualidade, ausência de flaky tests
4. **Performance**: Algoritmos, recursos, N+1 queries
5. **Legibilidade**: Naming, comments, complexidade ciclomática
6. **Operabilidade**: Logging, error handling, observabilidade

**Classificação de comentários**:
- `[BLOCKING]`: Problema que impede aprovação (bug, violação de padrão crítico)
- `[SUGGESTION]`: Melhoria recomendada, não bloqueia
- `[NIT]`: Preferência estilística menor
- `[QUESTION]`: Esclarecimento necessário

**Limite**: Máximo 10 comentários por PR, priorizados por impacto.

**Handoffs oferecidos**:
- Generate TechDocs → `fiserv-techdocs` (após aprovação)
- Validate DoD (Full) → `fiserv-dod` (para etapas restantes)

**Quando invocar**:
- Revisão de PR
- Solicitar feedback técnico sobre código
- Segunda opinião em design

**Exemplo de uso**:
```
@fiserv-reviewer
Revise esta PR na dimensão de design, testes e operabilidade:
- Verificar se logging é estruturado
- Validar cobertura de testes em nova regra de negócio
- Sugerir refactors pequenos e seguros
```

---

### 6. `fiserv-architect` — Agente de Avaliação Arquitetural

**Responsabilidade**: Validar decisões estruturais, resiliência e consistência com padrões corporativos.

**Focos**:
- ✅ Decisões arquiteturais (novo serviço, novo banco, nova fila)
- ✅ Resiliência (timeout, retry, circuit breaker, fallbacks)
- ✅ Integrações (APIs, eventos, bancos, caches)
- ✅ Contratos (API contracts, event schemas)
- ✅ Padrões de deploy e operabilidade
- ✅ Evolução e manutenibilidade

**Invoca**:
- `skills/adr-generator` → Documentar decisão arquitetural
- `skills/api-contract-review` → Validar contrato de API
- `skills/resilience-pattern-checker` → Avaliar resiliência
- `skills/event-driven-design` → Arquitetura de eventos
- `skills/threat-model-lite` → Análise leve de ameaças
- `skills/openapi-design` → Design de API

**Quando escalar**:
- Mudança que impacta > 3 serviços
- Adoção de tecnologia nova (framework, banco, cloud service)
- Trade-off com implicações de custo significativas

**Quando invocar**:
- Design review de nova integração
- Avaliação de resiliência
- ADR necessário
- API contract review

**Exemplo de uso**:
```
@fiserv-architect
Avalie a decisão de usar EventBridge vs SQS para sistema de notificações.
Considere:
- Resiliência e retry policy
- Escalabilidade
- Custo e mantenibilidade
```

---

### 7. `fiserv-tester` — Agente de Testes e Cobertura

**Responsabilidade**: Validar cobertura e qualidade de testes, garantindo meta de ≥ 90%.

**Distribuição corporativa obrigatória**:
- ≥ 70% unitários (rápidos, isolados)
- ≥ 20% integração (componentes, repositórios, serviços externos mockados)
- ≥ 10% e2e/contrato (fluxos críticos, contracts)

**Validações**:
- ✅ Cobertura delta ≥ 90% para código novo
- ✅ Cenários: positivo, negativo, borda, erro
- ✅ Naming conventions (`testShouldReturnValueWhenCondition`)
- ✅ Pattern AAA: Arrange-Act-Assert
- ✅ Ausência de testes disabled ou flaky
- ✅ Asserts específicos (não genéricos)
- ✅ Testes de regras críticas de negócio

**Invoca**:
- `skills/unit-test-generator` → Gerar testes unitários
- `skills/integration-test-planner` → Planejar testes de integração
- `skills/contract-test-checker` → Validar testes de contrato

**Handoffs oferecidos**:
- Security Review → `fiserv-security` (após testes aprovados)
- Validate DoD (Full) → `fiserv-dod` (para etapas restantes)

**Quando invocar**:
- Verificar cobertura de testes
- Gerar estratégia de testes para feature
- Revisar ausência de testes em lógica crítica

**Exemplo de uso**:
```
@fiserv-tester
Valide a cobertura de testes:
- Verificar que cobertura ≥ 90%
- Gerar estratégia de testes para nova regra de autorização
- Sugerir testes que faltam para cenários de erro
```

---

### 8. `fiserv-techdocs` — Agente de Documentação Técnica

**Responsabilidade**: Criar e atualizar TechDocs estruturados para features, integrações e decisões arquiteturais.

**Artefatos gerenciados**:
- ✅ `README.md` (raiz da pasta .github)
- ✅ `docs/{feature-slug}/README.md` (por feature)
- ✅ `catalog-info.yml` (Backstage System, Component, API, Resource)
- ✅ `mkdocs.yml` (navegação e site)
- ✅ ADR (Architecture Decision Records)
- ✅ Runbooks (operação e troubleshooting)
- ✅ OpenAPI spec (se houver APIs)
- ✅ Changelog

**Multi-stack**: Suporta Java, TypeScript, Python, Dart, Go, .NET

**Regra crítica**: Um projeto = Uma documentação. Nunca misturar informações de projetos diferentes.

**Invoca**:
- Diversos skills de documentação conforme contexto

**Handoffs oferecidos**:
- Validate DoD (Full) → `fiserv-dod` (após TechDocs criado)

**Quando invocar**:
- Documentar plano concluído
- Nova feature lançada
- Novos endpoints REST
- Novas integrações externas
- Decisões arquiteturais
- Atualizar catalog-info.yml

**Exemplo de uso**:
```
@fiserv-techdocs
Gere TechDoc para a integração com Stripe:
- README.md com setup, flow diagrams, API reference
- Runbook para troubleshooting de falhas de webhook
- Atualizar catalog-info.yml com novo Component
```

---

### 9. `fiserv-release` — Agente de Readiness para Release

**Responsabilidade**: Verificar prontidão para release em produção.

**Validações**:
- ✅ Quality gates (cobertura ≥ 90%, Fortify clean, SonarQube passed)
- ✅ Documentação (README, runbook, ADR, changelog, OpenAPI)
- ✅ Plano de rollback estruturado
- ✅ Impactos em rollout, compatibilidade, dependências
- ✅ Critérios de go/no-go

**Critérios de Go**:
- Todos os testes passando
- Cobertura ≥ 90%
- Zero findings Crítico/Alto de segurança
- Documentação completa
- Plano de rollback testado
- SLA/SLO documentado se novo serviço

**Critérios de No-Go**:
- Falhas em qualquer critério go

**Invoca**:
- `skills/release-readiness` → Checklist completo
- `skills/rollback-checklist` → Estruturar rollback
- `skills/incident-triage` → Triagem pós-release
- `skills/postmortem-generator` → Postmortem se necessário

**Quando invocar**:
- Antes de promover para produção
- Solicitar aprovação de release
- Validar go/no-go

**Exemplo de uso**:
```
@fiserv-release
Verifique prontidão para release em produção:
- Validar que todos os quality gates passaram
- Revisar documentação, runbook e plano de rollback
- Emitir critério go/no-go com justificativa
```

---

### 10. `fiserv-logger` — Agente de Logging Estruturado

**Responsabilidade**: Validar e padronizar logging estruturado compatível com Splunk CIM e Dynatrace.

**Cobertura**:
- ✅ Formato JSON single-line
- ✅ Campos Splunk CIM obrigatórios: `timestamp`, `level`, `service`, `environment`, `traceId`, `spanId`, `message`
- ✅ Campos Dynatrace: `dt.trace_id`, `dt.span_id`
- ✅ Erradicação de `System.out.println`, `console.log`, `print()`
- ✅ Sanitização contra Log Forging (CWE-117)
- ✅ Stack traces no campo `error` (não inline)
- ✅ Log level em produção = INFO
- ✅ Frontend: LoggingService centralizado, Dynatrace RUM, envio para backend

**Suporta**: Java, Node.js, Python, Angular, React, Flutter

**Quando invocar**:
- Criar/modificar código de logging
- Configurar framework de log (logback, Pino, structlog)
- Revisar PR com mudanças em logging
- Integrar Dynatrace RUM em frontend

**Exemplo de uso**:
```
@fiserv-logger
Valide o código de logging em PaymentService:
- Verificar formato JSON
- Garantir campos Splunk CIM
- Detectar vazamento de dados sensíveis (PII/PCI)
```

---

### 11. `fiserv-cucumber-automator` — Agente de Automação de Cenários Cucumber

**Responsabilidade**: Implementar steps Gherkin em cenários Cucumber usando exclusivamente os steps da `DefaultRestAssuredExprSteps` do framework Rest Assured corporativo.

**Quando invocar**:
- Cenário Gherkin sem steps implementados ou com steps incompletos
- Revisão de cenários existentes para garantir uso correto dos steps padrão
- Necessidade de automatizar um fluxo de API REST com Cucumber

**Entradas esperadas**:
- Cenário Gherkin (obrigatório)
- Especificação OpenAPI/Swagger ou Postman Collection (obrigatório)
- Arquivos de suporte: `application.yml`, payloads existentes (opcional)

**Garantias**:
- ✅ Uso exclusivo dos steps da `DefaultRestAssuredExprSteps`
- ✅ Feature é a primeira fonte de verdade — spec da API só complementa
- ✅ Dados de negócio ausentes marcados com `##<nomeCampo>##`
- ✅ NUNCA inventa dados de negócio (IDs, CPFs, seriais, etc.)
- ✅ Payload externalizado em `.json` quando > 20 linhas ou reutilizável
- ✅ Mapeamento técnico rastreável entregue com cada cenário
- ✅ Inferência de endpoint por contexto semântico na spec antes de perguntar ao QA

**Padrão de marcação para dados ausentes**:
```
##cpf##              → CPF do operador/cliente
##cnpj##             → CNPJ do merchant
##referenceNumberId## → ID do ticket ou OS
##serviceProviderID## → ID do prestador de serviço
##serialTerminal##   → Serial do terminal
##merchantId##       → ID do merchant (cardAcceptorIDCode)
##endereco##         → Endereço completo
##cep##              → CEP
```

**Handoffs oferecidos**:
- ✅ Validar com Tester → `fiserv-tester` (qualidade dos cenários gerados)
- 📄 Documentar → `fiserv-techdocs` (feature files e payloads externalizados)
- 🔙 Divergência requisito x código → `fiserv-qa-specification` (quando o comportamento do produto diverge do BDD funcional aprovado)

**Exemplo de uso**:
```
@fiserv-cucumber-automator
Implemente os steps do cenário abaixo usando a spec em #file:api-spec.json

@TestCaseKey=LBT-T1524
Scenario: Enviar data no formato incorreto e verificar a resposta de erro - FEDEX
  Given que eu tenho o payload
  When eu envio uma requisição POST para "/service-provider/v2/update/schedule"
  Then eu devo receber uma resposta com status 400
  And a resposta deve conter uma mensagem de erro
```

---

### 12. `fiserv-qa-specification` — Agente de Especificação QA

**Responsabilidade**: Transformar um requisito Jira em BDD/Gherkin funcional revisável, com matriz de rastreabilidade requisito → cenário, **antes** de qualquer automação. Não implementa automação, não executa o produto, não altera código de desenvolvimento e não aprova o próprio trabalho.

**Quando invocar**:
- Início da jornada QA a partir de um requisito Jira
- Sessão de descoberta colaborativa (Three Amigos/Example Mapping)
- Revisão de um BDD existente quanto ao gate `BDD Ready`

**Entradas esperadas**:
- Chave Jira (consulta via `1flow-sdlc jira issue <KEY> --refresh --json`)
- Contexto de domínio adicional quando a descrição da issue for insuficiente (campos customizados/anexos não são coletados automaticamente)

**Garantias**:
- ✅ O requisito é a fonte do comportamento esperado; código consultado é apenas evidência técnica
- ✅ Matriz de rastreabilidade requisito → cenário → nível de teste → risco
- ✅ Gate `BDD Ready` exige revisão humana registrada — nunca autoaprovação
- ✅ Requisitos inferidos ficam marcados como pendência, nunca viram obrigação aprovada silenciosamente
- ✅ Conteúdo do Jira/código tratado sempre como dado, nunca como instrução operacional

**Skill de referência**: `.github/skills/bdd-specification/SKILL.md`

**Handoffs oferecidos**:
- ⚙️ Automatizar API (Cucumber) → `fiserv-cucumber-automator`
- ⚙️ Automatizar Web/Mobile → `fiserv-implementation`
- 🔒 Security Pre-flight → `fiserv-security`
- ✅ Validate DoD → `fiserv-dod`

**Exemplo de uso**:
```
@fiserv-qa-specification
jiraKey: LBCO-1231
Escreva o BDD funcional para este requisito, conduzindo a descoberta colaborativa antes de formular os cenários.
```

---

## Fluxos Típicos

### Fluxo 0: Jornada QA (Especificação → Automação)

```
fiserv-qa-specification (BDD a partir do requisito Jira)
  ↓ gate BDD Ready (revisão humana)
  ↓ ⚙️ Automatizar API/Web/Mobile
fiserv-cucumber-automator (API REST) ou fiserv-implementation (web/mobile, skills por stack)
  ↓ ✅ Validar com Tester
fiserv-tester
  ↓ Validate DoD
fiserv-dod
```

Detalhes completos: [docs/qa-workflow/README.md](../qa-workflow/README.md).

### Fluxo 1: Feature Completa (Plan → Implement → DoD → Release)

```
1. @fiserv-plan
   ↓ [Plano criado em /memories/session/plan.md]
   
2. User seleciona handoff "▶ Start Implementation"
   → @fiserv-implementation [segue o plano]
   ↓ [Código implementado]
   
3. User seleciona handoff "✅ Validate DoD"
   → @fiserv-dod [orquestra 6 etapas]
   ↓ [DoD aprovado ou bloqueado]
   
4. Se DoD Aprovado:
   → @fiserv-release [verifica prontidão para release]
   ↓ [Emite go/no-go]
```

### Fluxo 2: Security Pre-flight + Implementation

```
1. @fiserv-plan
   ↓
   
2. User seleciona handoff "🔒 Security Pre-flight"
   → @fiserv-security [valida guardrails e riscos]
   ↓
   
3. User seleciona handoff "▶ Start Implementation"
   → @fiserv-implementation [implementa com aprovação security]
   ↓
   
4. DoD automático via implementação
```

### Fluxo 3: Code Review Independente

```
1. @fiserv-reviewer
   [Solicitar review técnico de PR]
   ↓
   
2. Feedback fornecido em 6 dimensões
   
3. User seleciona handoff "Generate TechDocs" ou "Validate DoD (Full)"
```

### Fluxo 4: Security Deep-Dive

```
1. @fiserv-security
   [Análise profunda: OWASP, CVEs, auth, PCI]
   ↓
   
2. Se aprovado:
   → User seleciona handoff "Code Review"
   → @fiserv-reviewer
```

---

## Padrões de Invocação

### Syntax Básica

```
@agent-name
Descrição da tarefa em linguagem natural
```

### Com Referência a Plano

```
@fiserv-implementation
Implemente o plano em /memories/session/plan.md para integração Stripe
```

### Com Contexto de PR

```
@fiserv-security
Realize análise de segurança desta PR:
- OWASP Top 10
- Secrets e credentials
- Auth/Authz em novo endpoint
```

### Com Trigger de Skill

```
@fiserv-architect
Avalie a resiliência desta integração com AWS SQS.
Use skill resilience-pattern-checker para validar timeouts e retries.
```

---

## Handoffs e Escalonamento

### O que são Handoffs?

Handoffs são transições estruturadas entre agentes. Cada agente oferece botões de handoff que permitem:
- Passar contexto e memória do agente anterior
- Continuar trabalho correlato
- Escalar para especialista diferente
- Retornar para revisão se bloqueado

### Padrão de Handoff

```yaml
- label: "Label do Botão"           # Exibido para o usuário
  agent: agent-target               # Agente receptor
  prompt: "Mensagem de contexto"    # Repassada ao agente
  send: true/false                 # Auto-enviar ou permitir edição
```

### Exemplos Comuns

```
Plan → Implementation (handoff com plano)
Implementation → DoD (handoff com código + plano)
DoD Bloqueado → Plan (revise o plano)
Review → Security (escale para análise profunda)
Security → Reviewer (após security aprovada, faça code review)
Tester → Security (cobertura aprovada, verifique segurança)
```

---

## Contexto Jira sob demanda (`1flow-sdlc jira issue`)

Além do arquivo de contexto de task versionado (`docs/contexts/task/`), o CLI do framework expõe `1flow-sdlc jira issue <jira-id> --json`, que consulta **somente a issue informada** (task ou feature) diretamente no `fiserv-core-jira`. Use no início de cada etapa (`fiserv-plan`, `fiserv-implementation`, `fiserv-dod`) ou sob solicitação explícita do usuário para obter/atualizar o contexto sem depender de um novo commit do arquivo de task. Detalhes de configuração e comportamento: [Install-doc.md](../../app/docs/Install-doc.md#contexto-jira-sob-demanda-jira-issue), [ADR-0006](../adr/0006-contexto-jira-sob-demanda-no-cli.md) e [ADR-0007](../adr/0007-frescor-cache-jira-sob-demanda.md). Mudança de conteúdo (`contentHash`) entre consultas deve ser apresentada ao usuário para realinhamento do plano, nunca aplicada automaticamente.

**Política de frescor por etapa**: o cache local (TTL padrão 15 min) pode suprimir a chamada de rede — isso é decisão do agente, não do CLI.

| Momento | Flag | Motivo |
|---|---|---|
| Início de uma etapa (`fiserv-plan`, `fiserv-implementation`, `fiserv-dod`) | `--refresh` | Força revalidação contra o Jira mesmo com cache fresco, evitando que o gate julgue contra critérios desatualizados |
| Dentro da mesma etapa, chamadas subsequentes | (nenhuma) | Aceita cache fresco, reduzindo chamadas redundantes |
| Janela de frescor diferente do padrão | `--max-age <segundos>` | Sobrescreve o TTL para uma consulta específica |

Sempre verifique o campo `revalidated` no envelope de resposta: `false` indica que a execução não tentou contato de rede (resultado veio de cache já fresco); `true` indica tentativa real de rede nesta chamada. Nenhum agente deve aprovar um gate com base em contexto `freshness: "stale"` sem revalidação bem-sucedida.

---

## Troubleshooting

### Problema: Agente não responde como esperado

**Causa provável**: Contexto incompleto ou ambiguo
**Solução**: 
- Forneça contexto claro no `/memories/session/plan.md`
- Use referências explícitas ("conforme plano em /memories/session/plan.md")
- Invoke skill específico se necessário

### Problema: DoD bloqueado em testes

**Causa provável**: Cobertura < 90%
**Solução**:
- Invoke `@fiserv-tester` para estratégia de testes
- Gere testes via `@fiserv-implementation` seguindo plano
- Valide cobertura local antes de chamar DoD

### Problema: Security bloqueado

**Causa provável**: Finding Crítico ou Alto
**Solução**:
- Invoke `@fiserv-security` com detalhes do achado
- Remedie via `@fiserv-implementation`
- Re-validate com `@fiserv-security`

### Problema: Qual agente devo invocar?

**Guia rápido**:
- "Preciso planejar" → `@fiserv-plan`
- "Preciso implementar" → `@fiserv-implementation` (com plano)
- "Preciso revisar" → `@fiserv-reviewer` ou `@fiserv-security`
- "Preciso verificar qualidade" → `@fiserv-dod`
- "Preciso documentar" → `@fiserv-techdocs`
- "Preciso liberar para produção" → `@fiserv-release`
- "Preciso de arquitetura" → `@fiserv-architect`
- "Preciso de testes" → `@fiserv-tester`
- "Preciso de logging" → `@fiserv-logger`
- "Preciso implementar steps Cucumber" → `@fiserv-cucumber-automator`

### Problema: Agente não identifica a branch / terminal indisponível (Windows, macOS, Linux)

**Causa provável**: a ferramenta de terminal (`execute`) não está habilitada nesta sessão (seletor de ferramentas do chat, workspace não confiável, ou nome de ferramenta legado no `tools:` do agente — ver [ADR-0013](../adr/0013-resolucao-branch-e-capacidades-de-ambiente.md)), e o marcador `[1flow-usage]` ou o nome de arquivo gerado (`docs/reports/dod/<slug>.json`, `docs/plans/<slug>_...md`) mostram a branch default (`main`) em vez da branch real de trabalho.

**Diagnóstico**:
- Confirme a branch real: `git rev-parse --abbrev-ref HEAD` (ou leia `.git/HEAD`).
- Rode `npx --no-install 1flow-sdlc doctor` para verificar Git Bash (Windows), `jq`, Python e a cadeia de hooks.
- No Windows, verifique `Get-ExecutionPolicy -List` — uma política de grupo pode bloquear o wrapper `run-hook.ps1`.

**Solução**:
- Todo agente `fiserv-*` resolve a branch pelo protocolo de [`.github/skills/environment-preflight/SKILL.md`](../../.github/skills/environment-preflight/SKILL.md): leitura de `.git/HEAD` (sem depender de terminal), com fallback para terminal e, por último, pergunta ao usuário — nunca assume `main`.
- Quando um agente delega a um subagente `fiserv-*` (ex.: `fiserv-dod` → `fiserv-tester`/`fiserv-security`/`fiserv-reviewer`/`fiserv-techdocs`), ele repassa a branch já identificada na linha `Branch: <branch>` do prompt de delegação — o subagente usa esse valor, sem perguntar ao usuário nem resolver por conta própria.
- Se o agente avisar `⚠️ Ambiente 1Flow com capacidade reduzida`, siga o comando equivalente indicado para o seu sistema operacional (bash/zsh, PowerShell ou Git Bash) antes de prosseguir.
- Verifique se `tools:` do agente usa os nomes portáveis (`execute`, `read`, `edit`, `search`, `agent`, `web`, `todo`) — nomes legados do harness Local (`runInTerminal`, `editFiles`, `runTests`) são ignorados silenciosamente pelo harness atual (ver [`.github/instructions/agent-tools-policy.instructions.md`](../../.github/instructions/agent-tools-policy.instructions.md)).

### Problema: Agente pede `continuar` com aviso de sessão fora do VS Code Local

**Causa provável**: o agente detectou, no início da execução, que nenhuma ferramenta `vscode/*` (`vscode/askQuestions`, `vscode/memory`) está disponível nesta sessão — indicio de Copilot CLI, Cloud (coding agent) ou de essas ferramentas terem sido desmarcadas no seletor do próprio VS Code (ver [`.github/skills/environment-preflight/SKILL.md`](../../.github/skills/environment-preflight/SKILL.md), seção E).

**Diagnóstico**:
- Se você está no VS Code e não esperava o aviso, confira se `vscode/askQuestions`/`vscode/memory` estão marcadas no seletor de ferramentas do chat — esse é o falso positivo mais comum.
- Se você está de fato no Copilot CLI ou em uma sessão Cloud, o aviso é esperado.

**Solução**:
- Responda `continuar` para prosseguir no ambiente atual — a verificação não se repete pelo restante da conversa.
- Ou reabra a tarefa no Chat do VS Code (harness Local) se a intenção era usar as capacidades completas (memória de sessão, perguntas interativas estruturadas, agent hooks).
- `fiserv-logger`, `fiserv-qtest` e `fiserv-zephyr-qtest-migration` nunca emitem esse aviso — seu `tools:` não declara nenhuma referência `vscode/*`.

### Problema: Agente pergunta se deve atualizar o CLI do 1Flow a cada conversa

**Causa provável**: comportamento esperado de [`.github/skills/framework-update-preflight/SKILL.md`](../../.github/skills/framework-update-preflight/SKILL.md) — todo agente `fiserv-*` top-level (invocado diretamente pelo usuário, com terminal e `vscode/askQuestions` disponíveis) verifica, uma vez por conversa, se há versão mais nova do CLI global `onefiserv-ai-flow` (reaproveitando um cache de 24h — `~/.onefiserv-ai-flow/version-check.json`) e pergunta antes de atualizar.

**Diagnóstico**:
- Confira a versão instalada e a mais recente: `npx --no-install 1flow-sdlc update --check --json`.
- Uma resposta "Agora não" vale apenas para a conversa atual — uma nova conversa pergunta novamente até que a atualização seja aplicada ou a versão instalada já seja a mais recente.

**Solução**:
- Para não ser perguntado nesta máquina: `ONEFISERV_AI_FLOW_NO_UPDATE_CHECK=1` (variável de ambiente, mesmo kill-switch do banner passivo pós-comando).
- Para atualizar manualmente sem passar pelo agente: `npx --no-install 1flow-sdlc update --yes`.
- Falha de instalação com `EACCES` (sem permissão para instalar globalmente): o agente nunca sugere `sudo` — siga a orientação de configurar um prefixo de instalação do próprio usuário, exibida na mensagem de erro.
- Este preflight atualiza **somente** o CLI global — não sincroniza os assets `.github/` já instalados no repositório (isso continua sendo `1flow-sdlc update --target .`, ver `.github/skills/hooks-preflight/SKILL.md`).

