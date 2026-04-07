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

### Segurança
- SmallRye JWT para autenticação via Bearer token
- `@RolesAllowed` para autorização baseada em roles
- CORS configurado explicitamente em `application.properties`
- Input validation via Bean Validation (`@Valid`)

### Testes
- `@QuarkusTest` para testes de integração (startup da aplicação)
- Testes unitários puros (sem `@QuarkusTest`) para lógica de negócio
- Cobertura ≥ 90% (ref: `standards/quality-gates.md`)
- RestAssured para testes de endpoints

### Extensions
- Preferir extensions oficiais Quarkus sobre libraries genéricas
- Verificar compatibilidade com Quarkus platform BOM antes de adicionar
- Documentar extensions não-padrão com justificativa

## Standards aplicáveis
- `standards/api-standards.md` — padrões de API REST e OpenAPI
- `standards/secure-coding.md` — práticas de segurança
- `standards/testing-strategy.md` — estratégia de testes
- `standards/observability.md` — logging, métricas e health checks
- `standards/quality-gates.md` — metas de qualidade
- `instructions/java.instructions.md` — padrões Java base
