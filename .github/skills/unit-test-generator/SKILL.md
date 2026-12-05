---
name: unit-test-generator
description: Gerar ou sugerir testes unitários para regras críticas de negócio.
category: test
appliesTo: [Java, Node.js, Python, SQL, PL/SQL, Oracle]
version: 1.1.0
---

# Objetivo

Gerar ou sugerir testes unitários abrangentes para regras críticas de negócio, seguindo padrão AAA, convenções de nomenclatura do stack e meta de cobertura ≥ 90%, promovendo confiança nas mudanças e detecção precoce de regressões.

# Quando usar

- Ao implementar nova regra de negócio ou validação
- Ao revisar código sem testes ou com cobertura insuficiente
- Ao refatorar código existente (garantir não-regressão)
- Ao corrigir bug (primeiro escrever teste que reproduz o bug)
- Ao gerar testes para código legácio
- Ao criar ou alterar packages, procedures, functions ou table functions PL/SQL (`src/package_spec/`, `src/package_body/`, `src/function/`, `src/procedure/`)
- Ao escrever scripts de mudança em `scripts/BAN-XXXXX/` que exigem validação pós-execução (`XX.validation.sql`)

# Instruções

1. Siga o padrão **AAA** (Arrange-Act-Assert):
   - **Arrange**: preparar dados e dependências (builders, mocks)
   - **Act**: executar a operação sendo testada (uma única ação)
   - **Assert**: verificar resultado esperado (assertções específicas)
2. Siga **convenções de nomenclatura** por stack:
   - **Java**: `shouldDoSomething_whenCondition()` ou `givenCondition_whenAction_thenResult()`
   - **Node.js**: `it('should do something when condition')` ou `describe/it` BDD
   - **Python**: `test_should_do_something_when_condition()`
   - **PL/SQL (utPLSQL)**: package `UT_<OBJETO_TESTADO>` com procedures `ut_should_do_something_when_condition` e `--%test(Descrição do cenário)`
3. Cubra cenários **obrigatórios**:
   - **Positivo**: happy path, operação funciona como esperado
   - **Negativo**: input inválido, regra de negócio violada
   - **Edge case**: valores limites, nulo, vazio, máximo
   - **Erro**: exceções esperadas, tratamento de falha
4. Use **mocking** adequado:
   - Mock apenas dependências externas (repository, client, service externo)
   - NUNCA mock a classe sendo testada
   - Prefira fakes/stubs sobre mocks quando possível
   - **PL/SQL**: isole dependências externas (DB links, jobs, packages de integração) via wrapper procedure ou tabela de fixture; nunca chame serviço externo real no teste
5. Busque **cobertura ≥ 90%** em código de negócio (excluir DTOs, configs, generated code; em PL/SQL, excluir constantes de package, cabeçalhos de spec e blocos puramente declarativos — usar `ut_coverage_html_reporter` ou `DBMS_PLSQL_CODE_COVERAGE`)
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
11. Regras específicas de **SQL / PL/SQL / Oracle** (Oracle 19c):
    - Framework padrão: **utPLSQL 3.x** (`--%suite`, `--%test`, `--%beforeeach`, `--%aftereach`, `ut.expect(...)`)
    - **Isolamento transacional obrigatório**: cada teste deve deixar o banco no estado original — usar `--%rollback(manual)` com `ROLLBACK` explícito no `--%afterall`, ou `SAVEPOINT`/`ROLLBACK TO`
    - **Nunca** execute testes contra dados de produção ou massa compartilhada; monte fixtures no `--%beforeeach`
    - Nomenclatura corporativa: parâmetros `p_`, variáveis `v_`, cursores `c_`, exceções `err_` (ver `.github/instructions/plsql.instructions.md`)
    - Teste `NULL` explicitamente — em PL/SQL `NULL` não é igual a nada; cubra `IN` nulo, string vazia (`''` = `NULL` no Oracle) e zero
    - Para **table functions PIPELINED**: valide via `SELECT * FROM TABLE(pkg.fn(...))` comparando cursores com `ut.expect(l_actual).to_equal(l_expected)`
    - Para **exceções**: valide o código esperado com a annotation `--%throws(-20001)` — não use `EXCEPTION WHEN OTHERS THEN NULL`
    - Teste código de teste como código-fonte: versione os packages `UT_*` em `src/package_spec/` e `src/package_body/` com cabeçalho Liquibase (`--changeset`) e histórico de release
    - Quando utPLSQL não estiver disponível no ambiente, gerar `XX.validation.sql` com queries de asserção (contagens, comparações antes/depois) e `PROMPT` do resultado esperado, referenciado pelo `00.setup.sql` via `@@`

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

### Adicional para SQL / PL-SQL / Oracle
- [ ] Suíte utPLSQL com `--%suite` e `--%test` descritivos
- [ ] Fixtures criadas em `--%beforeeach` e limpas em `--%aftereach`/`--%afterall`
- [ ] Isolamento transacional garantido (`ROLLBACK` ou `SAVEPOINT`) — banco sem resíduo após execução
- [ ] Cenários com `NULL` e string vazia cobertos
- [ ] Exceções validadas por código (`--%throws(-20001)`), não por `WHEN OTHERS`
- [ ] Table functions validadas via `TABLE(...)` com comparação de cursor
- [ ] Nenhum dado de produção, PII ou PAN real na massa de teste
- [ ] Packages `UT_*` versionados em `src/` com cabeçalho Liquibase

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

## Bom: suíte utPLSQL com AAA, fixtures isoladas e cenários completos
```sql
--liquibase formatted sql
--changeset BW:PKS:UT_BW_CARD_LIMIT runOnChange:true context:sit
--dbms:oracle splitStatements:true stripComments:true endDelimiter:\n/
CREATE OR REPLACE PACKAGE ut_bw_card_limit AS
  --%suite(BW_CARD_LIMIT - regras de limite do cartão)
  --%rollback(manual)

  --%beforeeach
  PROCEDURE setup_fixture;

  --%aftereach
  PROCEDURE teardown_fixture;

  --%test(Aprova transação quando valor está dentro do limite disponível)
  PROCEDURE ut_should_approve_when_within_limit;

  --%test(Rejeita transação quando valor excede o limite disponível)
  PROCEDURE ut_should_reject_when_exceeds_limit;

  --%test(Lança erro de negócio quando o cartão não existe)
  --%throws(-20001)
  PROCEDURE ut_should_raise_when_card_not_found;

  --%test(Considera limite zero quando o limite cadastrado é NULL)
  PROCEDURE ut_should_default_to_zero_when_limit_is_null;
END ut_bw_card_limit;
/
```

```sql
CREATE OR REPLACE PACKAGE BODY ut_bw_card_limit AS

  c_card_id CONSTANT bw3.card.card_id%TYPE := -9001;

  PROCEDURE setup_fixture IS
  BEGIN
    INSERT INTO bw3.card (card_id, available_limit, status)
    VALUES (c_card_id, 1000, 'ACTIVE');
  END setup_fixture;

  PROCEDURE teardown_fixture IS
  BEGIN
    ROLLBACK;
  END teardown_fixture;

  PROCEDURE ut_should_approve_when_within_limit IS
    v_result VARCHAR2(20);
  BEGIN
    -- Arrange: fixture criada no beforeeach (limite disponível = 1000)
    -- Act
    v_result := bw_card_limit.authorize(p_card_id => c_card_id, p_amount => 500);

    -- Assert
    ut.expect(v_result).to_equal('APPROVED');
  END ut_should_approve_when_within_limit;

  PROCEDURE ut_should_reject_when_exceeds_limit IS
    v_result VARCHAR2(20);
  BEGIN
    v_result := bw_card_limit.authorize(p_card_id => c_card_id, p_amount => 1500);

    ut.expect(v_result).to_equal('REJECTED');
  END ut_should_reject_when_exceeds_limit;

  PROCEDURE ut_should_raise_when_card_not_found IS
    v_result VARCHAR2(20);
  BEGIN
    v_result := bw_card_limit.authorize(p_card_id => -1, p_amount => 100);
  END ut_should_raise_when_card_not_found;

  PROCEDURE ut_should_default_to_zero_when_limit_is_null IS
    v_result VARCHAR2(20);
  BEGIN
    UPDATE bw3.card SET available_limit = NULL WHERE card_id = c_card_id;

    v_result := bw_card_limit.authorize(p_card_id => c_card_id, p_amount => 1);

    ut.expect(v_result).to_equal('REJECTED');
  END ut_should_default_to_zero_when_limit_is_null;

END ut_bw_card_limit;
/
```

## Bom: validação de table function PIPELINED com comparação de cursor
```sql
PROCEDURE ut_should_return_active_cards_only IS
  v_actual   SYS_REFCURSOR;
  v_expected SYS_REFCURSOR;
BEGIN
  OPEN v_actual FOR
    SELECT card_id, status FROM TABLE(bw_card_query.list_active(p_customer_id => c_customer_id));

  OPEN v_expected FOR
    SELECT c_card_id AS card_id, 'ACTIVE' AS status FROM dual;

  ut.expect(v_actual).to_equal(v_expected);
END ut_should_return_active_cards_only;
```

## Bom: `XX.validation.sql` para script de mudança (quando utPLSQL indisponível)
```sql
-- ============================================================
-- BAN-XXXXX - Validação pós-execução
-- Esperado: 3 linhas atualizadas, 0 registros órfãos
-- ============================================================
PROMPT Cenário 1 - Registros migrados (esperado: 3)
SELECT COUNT(*) AS qtd_migrados
  FROM bw3.sys_configuration
 WHERE config_section = 'Visa'
   AND config_value IS NOT NULL;

PROMPT Cenário 2 - Registros órfãos (esperado: 0)
SELECT COUNT(*) AS qtd_orfaos
  FROM bw3.sys_configuration s
 WHERE NOT EXISTS (SELECT 1 FROM bw3.card_brand b WHERE b.code = s.config_section);
```

## Ruim: PL-SQL com anti-patterns
```sql
PROCEDURE ut_test1 IS
  v_result VARCHAR2(20);
BEGIN
  v_result := bw_card_limit.authorize(1, 500); -- usa cartão de massa compartilhada
  ut.expect(v_result).to_be_not_null();        -- assert genérico
  COMMIT;                                      -- suja o banco: sem isolamento transacional
EXCEPTION
  WHEN OTHERS THEN NULL;                       -- engole a exceção: teste nunca falha
END ut_test1;
```

# Escalation

- Cobertura < 90% em serviço crítico → [BLOCKING] não aprovar PR
- Regra de negócio complexa sem testes → [BLOCKING] exigir testes antes de merge
- Testes desabilitados > 30 dias → remover ou reativar, escalar para tech lead
- Package PL/SQL com regra de negócio crítica (autorização, limite, liquidação, cálculo de taxa) sem suíte utPLSQL → [BLOCKING]
- Script `scripts/BAN-XXXXX/` com DML/DDL sem `XX.validation.sql` → [BLOCKING]
- Teste PL/SQL que faz `COMMIT` ou depende de massa compartilhada → [BLOCKING] exigir isolamento transacional
- Massa de teste com PAN, CVV ou PII real → [BLOCKING] escalar para `fiserv-security` (ver `pci-data-handling.instructions.md`)

# Referências

- `.github/instructions/testing-strategy.md`
- `.github/instructions/testing.instructions.md`
- `.github/instructions/quality-gates.md`
- `.github/instructions/plsql.instructions.md`
- `.github/instructions/pci-data-handling.instructions.md`
- `.github/skills/plsql-bw-table-function-standards/SKILL.md`
- `.github/skills/plsql-performance/SKILL.md`
- `.github/skills/test-data-strategy/SKILL.md`
