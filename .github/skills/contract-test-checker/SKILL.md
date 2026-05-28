---
name: contract-test-checker
description: Revisar necessidade e cobertura de testes de contrato.
category: test
appliesTo: [Java, Node.js, Python]
version: 1.0.0
---

# Objetivo

Revisar necessidade e cobertura de testes de contrato entre serviços producer e consumer, garantindo que mudanças em APIs não quebrem consumidores e que breaking changes sejam detectadas automaticamente no CI.

# Quando usar

- Ao criar ou modificar API consumida por outros serviços
- Ao adicionar novo consumer para API existente
- Ao revisar PR que altera contrato (request/response schema)
- Ao planejar estratégia de testes para integração entre serviços
- Ao avaliar cobertura de testes em serviço com múltiplos consumers

# Instruções

1. Identifique se testes de contrato são **obrigatórios**: todo serviço que consome ou expõe API deve ter contract tests
2. Escolha o **framework** adequado ao stack:
   - **Java/Spring**: Spring Cloud Contract (producer-driven) ou Pact JVM
   - **Node.js**: Pact JS
   - **Python**: Pact Python
3. Defina **quem gera o contrato**:
   - **Consumer-driven** (Pact): consumer define expectativas, producer valida — recomendado para múltiplos consumers
   - **Producer-driven** (Spring Cloud Contract): producer define contratos, stubs gerados para consumers
4. Configure **verificação no CI pipeline**:
   - Consumer publica contrato → Producer valida automaticamente
   - Falha no contract test = **build quebrado** (blocking)
5. Verifique **cobertura dos contratos**:
   - Todos os endpoints consumidos têm contrato?
   - Cenários de sucesso E erro cobertos?
   - Variações de payload cobertas?
6. Valide **detecção de breaking changes**:
   - Remoção de campo obrigatório → contrato deve falhar
   - Mudança de tipo → contrato deve falhar
   - Adição de campo opcional → contrato deve passar
7. Confirme que **contratos são versionados** junto com o código
8. Verifique que **Pact Broker** ou equivalente está configurado para compartilhar contratos

# Checklist de verificação

- [ ] Testes de contrato presentes para toda API consumida/exposta
- [ ] Framework escolhido (Pact ou Spring Cloud Contract)
- [ ] Contratos validados no CI (build quebra se contrato falhar)
- [ ] Cenários de sucesso e erro cobertos
- [ ] Breaking changes detectados automaticamente
- [ ] Contratos versionados no repositório
- [ ] Broker configurado (Pact Broker ou equivalente)
- [ ] Consumers e producers identificados

# Exemplos

## Bom: contract test com Pact (consumer side)
```java
@ExtendWith(PactConsumerTestExt.class)
class PaymentClientContractTest {

    @Pact(consumer = "order-service", provider = "payment-service")
    V4Pact createPaymentPact(PactDslWithProvider builder) {
        return builder
            .given("payment gateway available")
            .uponReceiving("a valid payment request")
            .path("/v1/payments")
            .method("POST")
            .body(newJsonBody(body -> {
                body.stringType("orderId", "ORD-123");
                body.numberType("amount", 100.00);
            }).build())
            .willRespondWith()
            .status(201)
            .body(newJsonBody(body -> {
                body.stringType("paymentId");
                body.stringMatcher("status", "APPROVED|PENDING", "APPROVED");
            }).build())
            .toPact(V4Pact.class);
    }

    @Test
    @PactTestFor(pactMethod = "createPaymentPact")
    void testCreatePayment(MockServer mockServer) {
        PaymentResponse response = paymentClient.createPayment(
            mockServer.getUrl(), new PaymentRequest("ORD-123", 100.00));
        assertThat(response.getStatus()).isIn("APPROVED", "PENDING");
    }
}
```

## Ruim: sem testes de contrato, apenas mock manual
```java
@Test
void testPayment() {
    when(mockClient.pay(any())).thenReturn(new Response("ok"));
    // Não valida contrato real do provider
}
```

# Escalation

- API crítica sem contract tests → [BLOCKING] não aprovar PR
- Breaking change detectada entre services → escalar para tech lead e time consumidor
- Provider muda contrato sem atualizar consumers → escalar para arquiteto

# Referências

- `.github/instructions/testing-strategy.md`
- `.github/instructions/api-standards.md`
- `.github/instructions/quality-gates.md`
