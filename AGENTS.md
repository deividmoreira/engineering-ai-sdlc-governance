# Fiserv SDLC Agents

Documentação do sistema de agentes de IA assistida para o GitHub Copilot, implementando o modelo de governança corporativo Fiserv.

## Visão Geral

O sistema é composto por **10 agentes especializados** que cobrem o ciclo completo de desenvolvimento: planejamento, implementação, revisão de segurança, code review, testes, documentação e release. Cada agente é focado em uma responsabilidade específica e se comunica com os demais via **handoffs estruturados**.

### Princípios de Design

- **Separação de responsabilidades**: Cada agente tem uma função clara e não invade a responsabilidade de outros
- **Orquestração sequencial**: O fluxo DoD garante que etapas críticas são respeitadas na ordem
- **Guardrails invioláveis**: Segurança e cobertura de testes bloqueiam progresso se não atenderem mínimos
- **Handoffs estruturados**: Comunicação entre agentes é explícita e rastreável
- **Suporte multi-stack**: Todos os agentes suportam Java, TypeScript, Python, Dart e outras linguagens corporativas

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
- Plano estruturado em `/memories/session/plan.md`
- Identificação de riscos e ADRs necessários
- DoD pré-validado
- TechDocs pre-planned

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

## Fluxos Típicos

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

## Regras de Ouro

1. **Sempre planejar antes de implementar**: `fiserv-plan` identifica riscos, ADRs e DoD necessário
2. **DoD é inviolável**: Sem ≥ 90% de cobertura ou findings Crítico/Alto, tarefa não sai do DoD
3. **Handoffs são rastreáveis**: Toda transição entre agentes fica registrada em contexto
4. **Agentes não duplicam responsabilidades**: Reviewer não faz security profunda, Tester não faz design review
5. **Memória de sessão é compartilhada**: `/memories/session/plan.md` é o documento de verdade durante a tarefa
6. **Guardrails são invioláveis**: GR-SEC-01..07, GR-LOG-01, etc. bloqueiam implementação se violados
7. **Suporte multi-stack**: Detecção automática garante padrões corretos por linguagem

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

---

## Estrutura do Projeto

Este projeto é uma estrutura de governança corporativa para desenvolvimento assistido por IA com o GitHub Copilot. Todos os componentes estão organizados dentro da pasta `.github`:

```
.github/
├── agents/          # Definições de agentes especializados (.agent.md)
├── skills/          # Skills reutilizáveis para tarefas específicas (SKILL.md)
├── instructions/    # Padrões e standards por linguagem e tema
├── hooks/           # Git hooks e validações automáticas
├── prompts/         # Prompts pre-configurados para casos de uso
└── AGENTS.md        # Este documento
```

Cada arquivo na pasta `.github` faz parte integrante do framework de desenvolvimento corporativo.

---

## Referências

- **Guardrails**: Ver `instructions/guardrails.md`
- **Skills**: Ver `skills/` (cada skill tem SKILL.md)
- **Instruções**: Ver `instructions/` (padrões por linguagem e tema)
- **Exemplos de agentes**: Ver `agents/` (cada arquivo `.agent.md` tem detalhes internos)
