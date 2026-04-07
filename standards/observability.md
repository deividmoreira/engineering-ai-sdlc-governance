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

- `standards/guardrails.md` — GR-OPS-02 (observabilidade obrigatória), GR-OPS-03 (runbook obrigatório)
- `standards/quality-gates.md` — gates de deploy
- `skills/release-ops/release-readiness/SKILL.md` — checklist de release
- `instructions/openshift.instructions.md` — probes e health checks
