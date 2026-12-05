# Quarkus Instructions

Use estas instruções quando a mudança tocar projetos Quarkus.

## Objetivo

Padronizar decisões e respostas do agente para aplicações Quarkus 3.x com Java 17+/21.

## Diretrizes

### Arquitetura
- Seguir layered architecture: Resource → Service → Repository
- `@Path` / JAX-RS para endpoints REST
- CDI (`@ApplicationScoped`, `@RequestScoped`) para injeção de dependência
- Panache para acesso a dados (Active Record ou Repository pattern)
- DTOs para entrada/saída — nunca expor entidades diretamente

### CDI patterns
- Prefira `@ApplicationScoped` sobre `@Singleton` (CDI proxy vs instância direta)
- Use `@Inject` para injeção — evite lookup programático
- Usar qualifiers para múltiplas implementações
- Producers (`@Produces`) para beans de configuração

### Reactive vs imperative
- Usar Mutiny (`Uni<T>`, `Multi<T>`) para endpoints I/O-bound quando necessário
- Manter abordagem imperativa para lógica simples — não forçar reactive
- Nunca bloquear thread de I/O em código reactive (usar `@Blocking` quando necessário)

### Native build
- Validar compatibilidade com GraalVM antes de adicionar dependências
- Registrar classes para reflection quando necessário (`@RegisterForReflection`)
- Testar build nativo no CI (ao menos em releases)
- Evitar features incompatíveis com native: dynamic proxies, reflection intensiva

### Dev Services
- Usar Quarkus Dev Services para banco, Kafka, Redis em desenvolvimento
- Configurar containers de teste via `%test` profile
- `@QuarkusTest` para testes de integração
- `@QuarkusTestResource` para recursos customizados

### Configuração
- Configurações em `application.properties` ou `application.yml`
- Profiles: `%dev`, `%test`, `%staging`, `%prod`
- Secrets via variáveis de ambiente ou vault
- `@ConfigProperty` com validação para configurações tipadas

### Health checks e observabilidade
- SmallRye Health para health checks customizados
- SmallRye Metrics / Micrometer para métricas
- OpenTelemetry para distributed tracing
- Logging com JBoss Logging (facade) — formato JSON em produção

### Logging — Splunk/Dynatrace
- Extension `quarkus-logging-json` para saída JSON single-line compatível Splunk
- Campos adicionais via `quarkus.log.console.json.additional-field.<nome>=<valor>` para Splunk CIM (service, environment, event.category)
- MDC obrigatório: `traceId`, `spanId`, `dt.trace_id`, `service`, `environment`
- Extension `quarkus-opentelemetry` com Dynatrace exporter para distributed tracing e context propagation
- RESTEasy reactive filter para injetar `dt.trace_id` no MDC a partir do contexto OpenTelemetry/OneAgent
- Micrometer Dynatrace registry para métricas nativas
- Entity tagging via `DT_CUSTOM_PROP` e `DT_TAGS` environment variables
- Referência completa: `.github/instructions/observability.md` seções Splunk, Dynatrace e Correlação

### Segurança
- SmallRye JWT para autenticação via Bearer token
- `@RolesAllowed` para autorização baseada em roles
- CORS configurado explicitamente em `application.properties`
- Input validation via Bean Validation (`@Valid`)

### Testes
- `@QuarkusTest` para testes de integração (startup da aplicação)
- Testes unitários puros (sem `@QuarkusTest`) para lógica de negócio
- Cobertura ≥ 90% (ref: `.github/instructions/quality-gates.md`)
- RestAssured para testes de endpoints

### Extensions
- Preferir extensions oficiais Quarkus sobre libraries genéricas
- Verificar compatibilidade com Quarkus platform BOM antes de adicionar
- Documentar extensions não-padrão com justificativa

## Standards aplicáveis
- `.github/instructions/api-standards.md` — padrões de API REST e OpenAPI
- `.github/instructions/secure-coding.md` — práticas de segurança
- `.github/instructions/testing-strategy.md` — estratégia de testes
- `.github/instructions/observability.md` — logging, métricas e health checks
- `.github/instructions/quality-gates.md` — metas de qualidade
- `.github/instructions/java.instructions.md` — padrões Java base
