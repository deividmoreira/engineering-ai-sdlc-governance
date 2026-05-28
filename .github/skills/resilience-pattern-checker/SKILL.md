---
name: resilience-pattern-checker
description: Avaliar necessidade e adequação de padrões de resiliência.
category: design
appliesTo: [Java, Node.js, Python]
version: 1.0.0
---

# Objetivo

Avaliar e garantir a aplicação adequada de padrões de resiliência em serviços que possuem dependências externas, assegurando que falhas parciais não se propaguem em cascata e que o sistema degrada graciosamente.

# Quando usar

- Ao integrar com serviço externo (API, banco de dados, fila, cache)
- Ao revisar chamadas HTTP/gRPC entre microsserviços
- Ao identificar ponto único de falha em fluxo crítico
- Ao planejar comportamento do sistema sob carga ou falha parcial
- Ao configurar health checks e readiness probes

# Instruções

1. Mapeie todas as dependências externas do serviço (APIs, bancos, filas, caches)
2. Configure **timeout** explícito em toda chamada externa — padrão: 5 segundos (ajustar conforme SLA da dependência)
3. Implemente **retry com backoff exponencial + jitter** para falhas transitórias — padrão: 3 tentativas, backoff 100ms/200ms/400ms + jitter aleatório
4. Configure **circuit breaker** com threshold de 50% de erros em janela de 10 requisições — estados: Closed → Open (falha) → Half-Open (teste)
5. Defina **fallback** para cada dependência crítica: cache local, valor default, resposta degradada ou fila para processamento posterior
6. Aplique **bulkhead** (isolamento) para separar pools de conexão por dependência, evitando que falha em uma esgote recursos de outra
7. Integre com **health check**: dependência indisponível deve refletir em readiness probe (não em liveness)
8. Configure **métricas** de resiliência: taxa de circuit breaker open, retries por minuto, timeout rate
9. Documente comportamento esperado sob falha para cada dependência (runbook)
10. Teste cenários de falha: simule timeout, erro 5xx e indisponibilidade total

# Checklist de verificação

- [ ] Timeout explícito configurado em toda chamada externa (padrão: 5s)
- [ ] Retry com backoff exponencial + jitter (máx 3 tentativas)
- [ ] Circuit breaker configurado (threshold: 50% erros)
- [ ] Fallback definido para dependências críticas
- [ ] Bulkhead aplicado (pools separados por dependência)
- [ ] Health check diferencia liveness de readiness
- [ ] Métricas de resiliência expostas (circuit breaker, retries, timeouts)
- [ ] Runbook documenta comportamento sob falha
- [ ] Testes de falha simulados (chaos testing ou testes de integração)

# Exemplos

## Bom: chamada HTTP com timeout, retry e circuit breaker (Resilience4j)
```java
@CircuitBreaker(name = "paymentGateway", fallbackMethod = "fallbackPayment")
@Retry(name = "paymentGateway")
@TimeLimiter(name = "paymentGateway")
public CompletableFuture<PaymentResponse> processPayment(PaymentRequest request) {
    return CompletableFuture.supplyAsync(() ->
        paymentClient.process(request)
    );
}

public CompletableFuture<PaymentResponse> fallbackPayment(PaymentRequest request, Throwable t) {
    log.warn("Payment gateway indisponível, enfileirando para retry: {}", t.getMessage());
    retryQueue.send(request);
    return CompletableFuture.completedFuture(PaymentResponse.pendente());
}
```

## Ruim: chamada HTTP sem timeout, sem retry e sem tratamento de falha
```java
public PaymentResponse processPayment(PaymentRequest request) {
    return restTemplate.postForObject(url, request, PaymentResponse.class);
}
```

# Escalation

- Dependência sem SLA definido → escalar para arquiteto para definir budget de timeout
- Circuit breaker abrindo frequentemente em produção → escalar como incidente operacional
- Sem fallback possível para dependência crítica → escalar para arquiteto para redesenho

# Referências

- `.github/instructions/observability.md`
- `.github/instructions/guardrails.md`
- `.github/instructions/engineering-principles.md`
