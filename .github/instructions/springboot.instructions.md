---
applyTo: "**/*.java, **/pom.xml, **/application.yml, **/application*.properties"
---

# Spring Boot Instructions

Use estas instruções quando a mudança tocar projetos Spring Boot.

## Objetivo

Padronizar decisões e respostas do agente para aplicações Spring Boot 3.x com Java 17+/21.

## Diretrizes

### Arquitetura em camadas
- Seguir layered architecture: Controller → Service → Repository
- `@RestController` apenas para entrada HTTP — sem lógica de negócio
- `@Service` para lógica de negócio — sem dependência de framework web
- `@Repository` para acesso a dados — usar Spring Data JPA ou JdbcTemplate
- DTOs para entrada/saída de API — nunca expor entidades JPA diretamente

### Controllers
- Mapeamento explícito: `@GetMapping`, `@PostMapping`, etc. — não usar `@RequestMapping` genérico
- Validação via `@Valid` com Bean Validation — não validar manualmente no controller
- Retornar `ResponseEntity<T>` para controle explícito de status e headers
- Documentar com anotações OpenAPI (`@Operation`, `@ApiResponse`)

### Exception handling
- Usar `@RestControllerAdvice` global para tratamento de exceções
- Mapear exceções de domínio para códigos HTTP apropriados
- Estrutura de erro padrão: `{code, message, details, traceId}` (ref: `.github/instructions/api-standards.md`)
- Nunca expor stack trace na resposta — logar internamente em ERROR

### Configuração e profiles
- Configurações externalizadas via `application.yml` — nunca hardcoded
- Profiles: `local`, `dev`, `staging`, `prod`
- Secrets via variáveis de ambiente ou vault — nunca em `application.yml`
- Usar `@ConfigurationProperties` com `@Validated` para configurações tipadas

### Actuator e observabilidade
- Habilitar Spring Boot Actuator com endpoints: `health`, `info`, `metrics`, `prometheus`
- Health checks customizados para dependências críticas (`@Component implements HealthIndicator`)
- Expor métricas via Micrometer para Prometheus
- Integrar com OpenTelemetry para distributed tracing

### Logging — Splunk/Dynatrace
- **logback-spring.xml**: usar `LoggingEventCompositeJsonEncoder` com campos Splunk CIM (timestamp, level, service, environment, traceId, spanId, dt.trace_id, event.category, event.action, message)
- `spring.application.name` propagado via MDC para campo `service`
- Configurar `management.tracing.propagation.type=W3C` para compatibilidade Dynatrace OneAgent
- Adicionar MDC filter que injeta `dt.trace_id` e `dt.span_id` do contexto OpenTelemetry/OneAgent
- Micrometer Dynatrace registry (`micrometer-registry-dynatrace`) para métricas nativas Dynatrace
- Variáveis de ambiente `DT_CUSTOM_PROP` e `DT_TAGS` para entity tagging nos process groups
- Nunca sobrescrever `traceparent`/`tracestate` headers injetados pelo OneAgent
- Referência completa: `.github/instructions/observability.md` seções Splunk, Dynatrace e Correlação

### Segurança
- Spring Security configurado para toda aplicação — sem endpoints públicos por padrão
- Autenticação via JWT (Bearer token) — validar assinatura e expiração
- Autorização via roles/scopes — `@PreAuthorize` ou `SecurityFilterChain`
- CORS configurado explicitamente — nunca `allowAll()`

### Testes
- `@SpringBootTest` apenas para testes de integração — não para testes unitários
- `@WebMvcTest` para testar controllers isoladamente
- `@DataJpaTest` para testar repositórios
- Testcontainers para banco real em testes de integração
- WireMock para mocks de APIs externas
- Cobertura ≥ 90% (ref: `.github/instructions/quality-gates.md`)

### Performance
- Connection pool configurado (HikariCP): `maximumPoolSize`, `connectionTimeout`
- Usar `@Async` com cautela — configurar `ThreadPoolTaskExecutor` explicitamente
- Paginação obrigatória para endpoints de listagem (`Pageable`)
- Cache com `@Cacheable` para dados estáveis — configurar TTL explícito

### Startup e shutdown
- Graceful shutdown habilitado: `server.shutdown=graceful`
- Timeout de shutdown configurado: `spring.lifecycle.timeout-per-shutdown-phase=30s`
- Não executar lógica pesada no startup — usar `@EventListener(ApplicationReadyEvent.class)` se necessário

## Standards aplicáveis
- `.github/instructions/api-standards.md` — padrões de API REST e OpenAPI
- `.github/instructions/secure-coding.md` — práticas de segurança
- `.github/instructions/testing-strategy.md` — estratégia de testes
- `.github/instructions/observability.md` — logging, métricas e health checks
- `.github/instructions/quality-gates.md` — metas de qualidade
- `.github/instructions/java.instructions.md` — padrões Java base
