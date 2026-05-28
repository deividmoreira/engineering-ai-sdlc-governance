---
name: integration-test-planner
description: Planejar testes de integração entre componentes.
category: test
appliesTo: [Java, Node.js, Python]
version: 1.0.0
---

# Objetivo

Planejar testes de integração abrangentes entre componentes, bancos de dados, filas e serviços externos, garantindo cobertura de cenários reais incluindo falhas, limites e side effects.

# Quando usar

- Ao implementar fluxo que envolve banco de dados, fila ou serviço externo
- Ao criar ou modificar integração entre microsserviços
- Ao planejar estratégia de testes para nova funcionalidade
- Ao revisar PR sem testes de integração adequados
- Ao validar fluxo fim-a-fim entre API, persistência e mensageria

# Instruções

1. Identifique **todas as dependências** que precisam de teste de integração:
   - Banco de dados (PostgreSQL, Oracle, MongoDB)
   - Filas/tópicos (SQS, SNS, Kafka)
   - Cache (Redis, ElastiCache)
   - APIs externas (payment gateway, parceiros)
2. Use **Testcontainers** para dependências de infraestrutura:
   - `@Testcontainers` + `PostgreSQLContainer` para banco
   - Container Redis, Kafka, LocalStack para AWS services
3. Use **WireMock** para simular APIs externas:
   - Stub de respostas de sucesso e erro
   - Simulação de timeout e indisponibilidade
4. Planeje **cenários de teste por boundary**:
   - API → Service → Repository → Database
   - API → Service → MessageProducer → Queue
   - Consumer → Service → Repository
5. Inclua **cenários de falha** obrigatórios:
   - Banco indisponível → tratamento de erro adequado
   - API externa retornando 500 → retry/fallback funciona
   - Fila cheia/indisponível → DLQ acionada
   - Timeout → circuit breaker abre
6. Defina **estratégia de dados de teste**:
   - Factories/builders para criar dados
   - Limpeza após cada teste (@Transactional rollback ou truncate)
   - Nunca dados de produção
7. Configure testes para rodar no **CI pipeline** com Testcontainers
8. Mantenha testes de integração **rápidos** (< 5 min total) — paralelizar quando possível

# Checklist de verificação

- [ ] Dependências mapeadas (banco, fila, cache, APIs)
- [ ] Testcontainers configurado para dependências de infra
- [ ] WireMock configurado para APIs externas
- [ ] Cenários de sucesso cobertos
- [ ] Cenários de falha cobertos (timeout, 5xx, indisponibilidade)
- [ ] Dados de teste com factories/builders
- [ ] Limpeza de dados entre testes
- [ ] Testes rodam no CI (< 5 min)
- [ ] Sem dados de produção em testes

# Exemplos

## Bom: teste de integração com Testcontainers e WireMock
```java
@SpringBootTest
@Testcontainers
class PaymentFlowIntegrationTest {

    @Container
    static PostgreSQLContainer<?> postgres = new PostgreSQLContainer<>("postgres:15");

    @RegisterExtension
    static WireMockExtension paymentGateway = WireMockExtension.newInstance()
        .options(wireMockConfig().dynamicPort()).build();

    @Test
    void shouldProcessPaymentAndPersist() {
        paymentGateway.stubFor(post("/charge")
            .willReturn(okJson("{\"status\": \"APPROVED\"}")));

        var response = restClient.post("/v1/payments",
            new PaymentRequest("ORD-1", 100.00));

        assertThat(response.getStatusCode()).isEqualTo(HttpStatus.CREATED);
        assertThat(paymentRepository.findByOrderId("ORD-1")).isPresent();
    }

    @Test
    void shouldHandleGatewayTimeout() {
        paymentGateway.stubFor(post("/charge")
            .willReturn(aResponse().withFixedDelay(10000))); // timeout

        var response = restClient.post("/v1/payments",
            new PaymentRequest("ORD-2", 50.00));

        assertThat(response.getStatusCode()).isEqualTo(HttpStatus.SERVICE_UNAVAILABLE);
    }
}
```

## Ruim: teste de integração que depende de serviço externo real
```java
@Test
void testPayment() {
    // Chama API real de pagamento em teste!
    var response = realPaymentClient.charge(request);
    assertThat(response).isNotNull();
}
```

# Escalation

- Fluxo crítico sem testes de integração → [BLOCKING] não aprovar PR
- Testes de integração > 10 min → refatorar, paralelizar ou revisar escopo
- Dependência sem container disponível → escalar para time de plataforma

# Referências

- `.github/instructions/testing-strategy.md`
- `.github/instructions/quality-gates.md`
- `.github/instructions/testing.instructions.md`
