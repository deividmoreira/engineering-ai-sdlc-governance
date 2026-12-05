# Node.js Instructions

Use estas instruções quando a mudança tocar código Node.js ou TypeScript.

## Objetivo

Padronizar decisões e respostas do agente para aplicações Node.js/TypeScript.

## Diretrizes

### TypeScript obrigatório
- Todo código Node.js novo deve ser em TypeScript (`strict: true`)
- Usar `tsconfig.json` com `strict`, `noImplicitAny`, `strictNullChecks` habilitados
- Evitar `any` — usar `unknown` quando tipo é desconhecido
- Tipos explícitos em interfaces públicas; inferência permitida em variáveis locais
- Não usar `@ts-ignore` sem justificativa em comentário

### Estrutura de projeto
- Seguir layered architecture: Routes/Controllers → Services → Repositories
- Separar código em módulos por domínio (feature-based)
- Entry point: `src/index.ts` ou `src/main.ts`
- Configuração via variáveis de ambiente — usar `dotenv` apenas em dev
- Package manager: npm ou yarn (consistente no projeto — não misturar)

### Async patterns
- Usar `async/await` — nunca callbacks ou `.then()` chains longas
- Tratar erros com `try/catch` em async functions
- Usar `Promise.all()` para operações paralelas independentes
- Evitar `Promise.allSettled()` sem tratar rejeições individualmente
- Streams para processamento de dados grandes — não carregar tudo em memória

### Error handling
- Criar classes de erro de domínio (`class PaymentError extends Error`)
- Middleware de error handling global (Express/Fastify)
- Nunca expor stack trace na resposta HTTP
- Estrutura de erro padrão: `{code, message, details, traceId}`
- Logging de erros com contexto (traceId, userId, operação)

### Segurança
- Helmet para headers de segurança (Express)
- Rate limiting em endpoints públicos
- Input validation com Zod, Joi ou class-validator
- SQL injection: usar query builders (Knex, Prisma) — nunca concatenar SQL
- Dependências: `npm audit` no CI, resolver vulnerabilidades críticas/altas antes de merge

### Testes
- Framework: Jest com ts-jest
- Cobertura: Istanbul/nyc ≥ 90%
- HTTP tests: Supertest
- Mocks: nock para HTTP, mocks de Jest para dependências
- Naming: `it('should [behavior] when [condition]')`
- Dados de teste: factories com Faker.js — nunca dados reais

### Linting e formatação
- ESLint com `@typescript-eslint/recommended`
- Prettier para formatação
- Configuração compartilhada via `.eslintrc.js` e `.prettierrc`
- Lint check obrigatório no CI (bloqueante)

### Logging
- Usar logger estruturado: **Pino** (recomendado) ou Winston
- **Formato JSON single-line** em produção (compatível Splunk Universal Forwarder)
- Campos obrigatórios Splunk CIM: `timestamp` (ISO 8601 UTC), `level`, `service`, `environment`, `traceId`, `spanId`, `dt.trace_id`, `message`
- Campos recomendados: `event.category` (application|security|audit|performance), `event.action`, `requestId`, `userId` (hash)
- Nunca `console.log()` em produção — usar logger configurado
- Nunca logar dados sensíveis

### Logging — Splunk/Dynatrace
- Pino child logger com campos fixos: `{ service, environment }` configurados no bootstrap
- `AsyncLocalStorage` para propagar `traceId`, `dt.trace_id` e `spanId` em todas as chamadas
- Middleware Express/Fastify que extrai `traceparent` header (W3C Trace Context injetado pelo Dynatrace OneAgent) e popula o async context
- `@dynatrace/oneagent-sdk` para enriquecimento de traces com custom attributes
- Sanitizar input antes de logar — remover `\n`, `\r` e caracteres de controle (CWE-117)
- Tamanho máximo por evento: 10 KB
- Referência completa: `.github/instructions/observability.md` seções Splunk, Dynatrace e Correlação

### Performance
- Evitar operações síncronas em event loop (crypto, file I/O)
- Connection pooling para banco de dados
- Compression habilitada para respostas HTTP
- Graceful shutdown: tratar SIGTERM/SIGINT

## Standards aplicáveis
- `.github/instructions/api-standards.md` — padrões de API REST e OpenAPI
- `.github/instructions/secure-coding.md` — práticas de segurança
- `.github/instructions/testing-strategy.md` — estratégia de testes (Jest, Istanbul)
- `.github/instructions/observability.md` — logging e métricas
- `.github/instructions/quality-gates.md` — metas de qualidade
