# Observability

## SLO/SLI obrigatórios

Todo serviço em produção deve definir SLOs (Service Level Objectives) baseados em SLIs (Service Level Indicators):

| SLI | SLO recomendado | Medição |
|-----|-----------------|---------|
| Disponibilidade | ≥ 99.9% | Percentual de requests com status != 5xx |
| Latência (p50) | ≤ 100ms | Percentil 50 do tempo de resposta |
| Latência (p99) | ≤ 500ms | Percentil 99 do tempo de resposta |
| Taxa de erro | ≤ 0.1% | Percentual de requests com erro |
| Throughput | Definido por serviço | Requests por segundo no pico |

- SLOs devem ser documentados no README do serviço
- SLOs revisados trimestralmente baseado em dados reais
- Error budget tracking recomendado para serviços de alta criticidade

## Logs estruturados

### Formato obrigatório: JSON

```json
{
  "timestamp": "2026-04-02T10:30:00.000Z",
  "level": "INFO",
  "service": "payment-service",
  "traceId": "abc-123-def-456",
  "spanId": "span-789",
  "requestId": "req-012",
  "message": "Pagamento processado com sucesso",
  "context": {
    "orderId": "ORD-001",
    "amount": 150.00,
    "method": "PIX"
  }
}
```

### Campos obrigatórios

| Campo | Descrição | Obrigatório |
|-------|-----------|-------------|
| `timestamp` | ISO 8601 com timezone UTC | Sim |
| `level` | DEBUG, INFO, WARN, ERROR | Sim |
| `service` | Nome do serviço | Sim |
| `traceId` | ID de correlação distribuída | Sim |
| `spanId` | ID do span no trace | Sim |
| `requestId` | ID da requisição original | Sim |
| `message` | Descrição do evento | Sim |
| `context` | Dados relevantes do contexto | Recomendado |
| `error` | Stack trace (somente em ERROR) | Quando aplicável |
| `userId` | ID do usuário (nunca PII) | Recomendado |

### Níveis de log

| Nível | Quando usar | Exemplo |
|-------|-------------|---------|
| ERROR | Falha que impactou o usuário ou precisa de ação | Timeout em chamada ao banco |
| WARN | Situação anômala mas recuperável | Retry bem-sucedido, fallback ativado |
| INFO | Evento de negócio relevante | Pagamento processado, pedido criado |
| DEBUG | Detalhe técnico para troubleshooting | Query executada, cache hit/miss |

- **Nunca logar em nível DEBUG em produção** por padrão — ativar sob demanda
- **Nunca logar dados sensíveis** em nenhum nível (PII, PCI, tokens, senhas)

### Política de retenção

| Ambiente | Retenção | Nível mínimo |
|----------|----------|--------------|
| Produção | 90 dias | INFO |
| Staging | 30 dias | INFO |
| Desenvolvimento | 7 dias | DEBUG |

## Métricas RED obrigatórias

Todo serviço deve expor métricas RED (Rate, Error, Duration):

| Métrica | Descrição | Tipo Prometheus |
|---------|-----------|-----------------|
| `http_requests_total` | Total de requests recebidas | Counter |
| `http_request_duration_seconds` | Duração das requests | Histogram |
| `http_request_errors_total` | Total de requests com erro (4xx, 5xx) | Counter |

### Métricas adicionais recomendadas

- `db_query_duration_seconds` — latência de queries ao banco
- `external_call_duration_seconds` — latência de chamadas externas
- `circuit_breaker_state` — estado do circuit breaker (open/closed/half-open)
- `queue_messages_processed_total` — mensagens processadas (para serviços event-driven)
- Métricas de negócio específicas (ex: `payments_processed_total`, `orders_created_total`)

## Correlação por request e trace ID

- Toda requisição deve propagar `traceId` entre serviços (distributed tracing)
- Header padrão: `X-Request-Id` (gerado no API Gateway ou primeiro serviço)
- Integração com OpenTelemetry recomendada
- Trace ID deve aparecer em logs, métricas e spans

## Splunk — Formato e boas práticas

### Source type e naming

Todo serviço deve seguir a convenção de source type para ingestão no Splunk via Universal Forwarder:

```
sourcetype = app:<service-name>:<environment>
source     = /var/log/<service-name>/<service-name>.log
host       = <hostname-ou-pod-name>
index      = idx_app_<domain>
```

### Campos Splunk CIM obrigatórios

Além dos campos obrigatórios gerais (seção acima), logs devem incluir campos compatíveis com o [Splunk Common Information Model (CIM)](https://docs.splunk.com/Documentation/CIM):

| Campo CIM | Campo no log | Exemplo | Obrigatório |
|-----------|-------------|---------|-------------|
| `_time` | `timestamp` | `2026-04-09T10:30:00.000Z` | Sim |
| `host` | `host` | `payment-service-pod-7b8c` | Sim (auto) |
| `source` | `source` | `/var/log/payment-service/app.log` | Sim (auto) |
| `sourcetype` | `sourcetype` | `app:payment-service:prod` | Sim (auto) |
| `severity` | `level` | `INFO` | Sim |
| `app` | `service` | `payment-service` | Sim |
| `dest` | `environment` | `prod` | Sim |
| `transaction_id` | `traceId` | `abc-123-def-456` | Sim |
| `category` | `event.category` | `application` | Recomendado |
| `action` | `event.action` | `payment.processed` | Recomendado |

### Formato de saída para Universal Forwarder

```json
{"timestamp":"2026-04-09T10:30:00.000Z","level":"INFO","service":"payment-service","environment":"prod","traceId":"abc-123-def-456","spanId":"span-789","dt.trace_id":"abc123def456","requestId":"req-012","event.category":"application","event.action":"payment.processed","message":"Pagamento processado com sucesso","context":{"orderId":"ORD-001","amount":150.00}}
```

**Regras de formato:**
- **JSON single-line** obrigatório — Universal Forwarder não interpreta JSON multi-line corretamente
- **Field naming em camelCase** — manter consistência entre logs e queries Splunk
- **Tamanho máximo: 10 KB por evento** — Splunk trunca eventos maiores por padrão
- **Sem newlines em valores** — sanitizar input antes de logar (prevenir Log Forging — CWE-117)
- **Timestamp ISO 8601 com timezone UTC** — nunca usar formato local

### Taxonomia de eventos

| `event.category` | Quando usar | Exemplos |
|-------------------|-------------|----------|
| `application` | Eventos de lógica de negócio | Pagamento processado, pedido criado |
| `security` | Eventos de auth, autorização, violations | Login, logout, acesso negado |
| `audit` | Eventos de compliance e trilha de auditoria | Alteração de dados sensíveis, export |
| `performance` | Eventos de performance e SLO | Timeout, circuit breaker open, slow query |

### Anti-patterns Splunk

- ❌ Logs multi-line sem delimitador (stack traces devem ser inline ou no campo `error`)
- ❌ Campos com cardinalidade extrema como indexed fields (ex: `userId` — usar como search-time field)
- ❌ Timestamps em formato local (ex: `dd/MM/yyyy HH:mm:ss`) — sempre ISO 8601 UTC
- ❌ Eventos maiores que 10 KB — quebrar em eventos menores ou mover payload para storage
- ❌ Source type genérico (ex: `json`) — sempre usar `app:<service>:<env>`

## Dynatrace — Integração e context propagation

### OneAgent auto-instrumentation

Dynatrace OneAgent está ativo em produção e injeta automaticamente:
- **W3C Trace Context**: headers `traceparent` e `tracestate` em chamadas HTTP/gRPC
- **Campos automáticos nos spans**: `dt.trace_id`, `dt.span_id`, `dt.entity.service`
- **PurePaths**: distributed traces end-to-end

**Regra fundamental: nunca sobrescrever o trace context injetado pelo OneAgent.** Usar o `dt.trace_id` do OneAgent como valor do campo `traceId` nos logs para garantir correlação.

### Campos Dynatrace em logs

| Campo | Fonte | Descrição |
|-------|-------|-----------|
| `dt.trace_id` | OneAgent (via MDC/context) | ID do distributed trace — usar para correlação com Splunk |
| `dt.span_id` | OneAgent (via MDC/context) | ID do span atual |
| `dt.entity.service` | Dynatrace auto-discovery | Entity ID do serviço no Dynatrace |

### Context propagation por stack

| Stack | Mecanismo | Biblioteca |
|-------|-----------|------------|
| Java (Spring Boot) | MDC + `TracingFilter` | Micrometer Tracing + Dynatrace OpenTelemetry |
| Java (Quarkus) | MDC + RESTEasy filter | `quarkus-opentelemetry` + Dynatrace exporter |
| Node.js | `AsyncLocalStorage` | `@dynatrace/oneagent-sdk` ou `@opentelemetry/api` |
| Python | `contextvars` | `opentelemetry-api` + `opentelemetry-sdk` |
| Angular | Dynatrace RUM JS snippet | `@dynatrace/dtrum-api-types` |
| React | Dynatrace RUM JS snippet | `@dynatrace/dtrum-api-types` |
| Flutter | Dynatrace Mobile Agent | `dynatrace_flutter_plugin` |

### Métricas para Dynatrace

- **Backend**: Micrometer com Dynatrace registry (`micrometer-registry-dynatrace`) ou OpenTelemetry OTLP exporter
- **Frontend**: Dynatrace RUM coleta automaticamente web-vitals (LCP, FID, CLS), user actions e erros JS
- **Custom metrics**: `Span.setAttribute("custom.key", value)` para enriquecer traces com dados de negócio
- **Entity tagging**: variáveis de ambiente `DT_CUSTOM_PROP` e `DT_TAGS` para metadata nos process groups

### Anti-patterns Dynatrace

- ❌ Sobrescrever `traceparent`/`tracestate` headers injetados pelo OneAgent
- ❌ Custom metrics com alta cardinalidade (ex: `orderId` como dimensão)
- ❌ Spans manuais sem fechar (`span.end()` faltando)
- ❌ Ignorar `dt.trace_id` nos logs — quebra correlação PurePath ↔ Splunk
- ❌ Desabilitar OneAgent via flags sem aprovação de SRE

## Correlação Splunk ↔ Dynatrace

### Princípio

O campo `traceId` nos logs (Splunk) deve ser idêntico ao `dt.trace_id` (Dynatrace). Isso permite:
1. **Splunk → Dynatrace**: pesquisar `traceId=X` no Splunk, abrir PurePath no Dynatrace com mesmo ID
2. **Dynatrace → Splunk**: no PurePath, copiar `dt.trace_id`, pesquisar `traceId=X` no Splunk para logs detalhados

### Tabela de mapeamento cross-platform

| Conceito | Campo no Log (Splunk) | Atributo Dynatrace | OTel Semantic Convention |
|----------|----------------------|-------------------|--------------------------|
| Trace ID | `traceId` | `dt.trace_id` | `trace_id` |
| Span ID | `spanId` | `dt.span_id` | `span_id` |
| Serviço | `service` | `dt.entity.service` | `service.name` |
| Ambiente | `environment` | Tag via `DT_CUSTOM_PROP` | `deployment.environment` |
| Request ID | `requestId` | Custom attribute | N/A |
| Nível de log | `level` | Log level | `severity_text` |
| Timestamp | `timestamp` | Timestamp do log | `Timestamp` |
| Categoria | `event.category` | Custom attribute | N/A |

### Exemplo de query correlacionada

**Splunk SPL:**
```spl
index=idx_app_payments sourcetype="app:payment-service:prod" traceId="abc-123-def-456"
| table timestamp, level, message, event.action, context.*
```

**Dynatrace DQL:**
```dql
fetch logs
| filter dt.trace_id == "abc-123-def-456"
| fields timestamp, loglevel, content
```

## Health checks

| Endpoint | Propósito | Resposta |
|----------|-----------|----------|
| `/health/live` | Liveness — processo está vivo | 200 OK (sem checks de dependência) |
| `/health/ready` | Readiness — pronto para receber tráfego | 200 OK (com checks de banco, cache, etc.) |
| `/health/startup` | Startup — inicialização completa | 200 OK (para slow-starting apps) |

## Alertas

- Todo alerta deve ter runbook vinculado: link para `docs/runbooks/{alerta}.md`
- Alertas devem ser acionáveis — evitar alertas que não requerem ação humana
- Severidade de alertas alinhada com SLOs: critical (SLO violado), warning (SLO em risco)
- Canais de notificação definidos por severidade (critical = PagerDuty, warning = Slack)

## Anti-patterns

- ❌ Logs em texto plano (não estruturado)
- ❌ `System.out.println` ou `console.log` em produção
- ❌ Log de objetos inteiros sem filtrar campos sensíveis
- ❌ Métricas com cardinalidade alta (ex: userId como label Prometheus)
- ❌ Alertas genéricos sem runbook ("server is down")
- ❌ Health check que retorna 200 OK quando dependências críticas estão fora

## Referências

- `.github/instructions/guardrails.md` — GR-OPS-02 (observabilidade obrigatória), GR-OPS-03 (runbook obrigatório), GR-OPS-07 (logging padronizado Splunk/Dynatrace)
- `.github/instructions/quality-gates.md` — gates de deploy e logging
- `.github/skills/structured-logging-.github/instructions/SKILL.md` — skill de validação de logging por stack
- `.github/skills/logging-sensitive-data-check/SKILL.md` — prevenção de dados sensíveis em logs
- `.github/skills/release-readiness/SKILL.md` — checklist de release
- `.github/instructions/openshift.instructions.md` — probes e health checks
