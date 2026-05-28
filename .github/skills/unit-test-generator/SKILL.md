---
name: unit-test-generator
description: Gerar ou sugerir testes unitários para regras críticas de negócio.
category: test
appliesTo: [Java, Node.js, Python]
version: 1.0.0
---

# Objetivo

Gerar ou sugerir testes unitários abrangentes para regras críticas de negócio, seguindo padrão AAA, convenções de nomenclatura do stack e meta de cobertura ≥ 90%, promovendo confiança nas mudanças e detecção precoce de regressões.

# Quando usar

- Ao implementar nova regra de negócio ou validação
- Ao revisar código sem testes ou com cobertura insuficiente
- Ao refatorar código existente (garantir não-regressão)
- Ao corrigir bug (primeiro escrever teste que reproduz o bug)
- Ao gerar testes para código legácio

# Instruções

1. Siga o padrão **AAA** (Arrange-Act-Assert):
   - **Arrange**: preparar dados e dependências (builders, mocks)
   - **Act**: executar a operação sendo testada (uma única ação)
   - **Assert**: verificar resultado esperado (assertções específicas)
2. Siga **convenções de nomenclatura** por stack:
   - **Java**: `shouldDoSomething_whenCondition()` ou `givenCondition_whenAction_thenResult()`
   - **Node.js**: `it('should do something when condition')` ou `describe/it` BDD
   - **Python**: `test_should_do_something_when_condition()`
3. Cubra cenários **obrigatórios**:
   - **Positivo**: happy path, operação funciona como esperado
   - **Negativo**: input inválido, regra de negócio violada
   - **Edge case**: valores limites, nulo, vazio, máximo
   - **Erro**: exceções esperadas, tratamento de falha
4. Use **mocking** adequado:
   - Mock apenas dependências externas (repository, client, service externo)
   - NUNCA mock a classe sendo testada
   - Prefira fakes/stubs sobre mocks quando possível
5. Busque **cobertura ≥ 90%** em código de negócio (excluir DTOs, configs, generated code)
6. Evite **anti-patterns**:
   - Testes desabilitados (`@Disabled`, `.skip`) sem justificativa
   - Asserts genéricos (`assertNotNull` sozinho, `assertTrue(true)`)
   - Catch genérico que engole exceção (`catch (Exception e) {}`)
   - Testes que dependem de ordem de execução
   - Múltiplos acts no mesmo teste
7. Use **assertivas específicas** e descritivas:
   - `assertThat(result.getStatus()).isEqualTo("APPROVED")` (bom)
   - `assertNotNull(result)` (ruim — não valida comportamento)
8. Um teste, um **comportamento** — se precisa de 2 asserts independentes, faça 2 testes
9. Testes devem ser **rápidos** (< 100ms cada unit test) e **independentes**
10. Para bug fix: escreva o **teste que falha** primeiro, depois corrija o código

# Checklist de verificação

- [ ] Padrão AAA seguido
- [ ] Nomenclatura consistente com o stack
- [ ] Cenário positivo (happy path) coberto
- [ ] Cenários negativos cobertos
- [ ] Edge cases cobertos (nulo, vazio, limites)
- [ ] Exceções esperadas testadas
- [ ] Mocking apenas de dependências externas
- [ ] Cobertura ≥ 90%
- [ ] Sem anti-patterns (disabled, empty catch, generic asserts)
- [ ] Testes rápidos e independentes

# Exemplos

## Bom: teste AAA com nomenclatura clara e cenários completos
```java
class PaymentServiceTest {

    @Mock
    private PaymentGatewayClient gatewayClient;
    @Mock
    private PaymentRepository paymentRepository;
    @InjectMocks
    private PaymentService paymentService;

    @Test
    void shouldProcessPayment_whenAmountIsValid() {
        // Arrange
        var request = PaymentTestFactory.createValidRequest();
        when(gatewayClient.charge(any())).thenReturn(GatewayResponse.approved());
        when(paymentRepository.save(any())).thenAnswer(inv -> inv.getArgument(0));

        // Act
        var result = paymentService.process(request);

        // Assert
        assertThat(result.getStatus()).isEqualTo("APPROVED");
        verify(paymentRepository).save(any(Payment.class));
    }

    @Test
    void shouldRejectPayment_whenAmountExceedsLimit() {
        var request = PaymentTestFactory.createWithAmount(999999.99);

        assertThatThrownBy(() -> paymentService.process(request))
            .isInstanceOf(BusinessException.class)
            .hasMessageContaining("Valor excede limite");
    }

    @Test
    void shouldHandleNullRequest() {
        assertThatThrownBy(() -> paymentService.process(null))
            .isInstanceOf(IllegalArgumentException.class);
    }
}
```

## Ruim: testes com anti-patterns
```java
@Test
void test1() {
    var result = service.process(request);
    assertNotNull(result); // assert genérico, não valida comportamento
}

@Disabled("TODO: fix later") // teste desabilitado sem justificativa
@Test
void testEdgeCase() { }

@Test
void testAll() {
    // Múltiplos acts e asserts não relacionados
    var a = service.create(req1);
    var b = service.update(req2);
    var c = service.delete(id);
    assertTrue(true); // assert inútilmente genérico
}
```

# Escalation

- Cobertura < 90% em serviço crítico → [BLOCKING] não aprovar PR
- Regra de negócio complexa sem testes → [BLOCKING] exigir testes antes de merge
- Testes desabilitados > 30 dias → remover ou reativar, escalar para tech lead

# Referências

- `.github/instructions/testing-strategy.md`
- `.github/instructions/testing.instructions.md`
- `.github/instructions/quality-gates.md`
