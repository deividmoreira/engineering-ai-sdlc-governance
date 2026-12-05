---
name: test-data-strategy
description: Definir estratégia de dados de teste segura e reprodutível.
category: test
appliesTo: [Java, Node.js, Python, SQL, PLSQL, Oracle]
version: 1.1.0
---

# Objetivo

Definir estratégia de dados de teste segura, reprodutível e isolada, garantindo que testes sejam confiáveis, independentes entre si e em conformidade com LGPD e PCI-DSS quanto ao uso de dados.

# Quando usar

- Ao planejar massa de teste para nova funcionalidade
- Ao configurar testes de integração com banco de dados
- Ao revisar testes que usam dados hardcoded ou compartilhados
- Ao garantir conformidade de dados de teste com PCI/LGPD
- Ao configurar ambiente de testes com Testcontainers
- Ao preparar massa de teste para packages, procedures e functions PL/SQL
- Ao validar scripts `scripts/BAN-XXXXX/` em ambiente SIT antes de promover

# Instruções

1. Use **Builder/Factory patterns** para criar dados de teste:
   - Builders: constroem objetos com valores default sensíveis
   - Factories: criam entidades pré-configuradas por cenário (happy path, edge case, error)
2. Use **Faker** para dados sintéticos realistas:
   - Java: `javafaker` ou `datafaker`
   - Node.js: `@faker-js/faker`
   - Python: `faker`
3. **NUNCA use dados de produção** em testes — viola LGPD e PCI-DSS
4. Para dados PCI em testes, use apenas **números de cartão de teste** (ex: 4111111111111111)
5. Configure **Testcontainers** para inicialização de banco:
   - Scripts SQL de seed em `src/test/resources/`
   - Estado limpo por teste
6. Implemente **estratégia de limpeza** entre testes:
   - **Rollback transacional** (`@Transactional` em testes Spring)
   - **Truncate** de tabelas entre testes (quando rollback não é possível)
   - **Database per test** com Testcontainers (isolamento total)
7. Garanta **independência entre testes** — nenhum teste deve depender do resultado de outro
8. Para testes de **evento/fila**, use consumer de teste que valida mensagem publicada
9. Documente estratégia de dados de teste no README do projeto
10. Mantenha **dados de referência** (enums, configurações) em arquivos de seed reutilizáveis

## SQL / PL/SQL / Oracle

11. Use **utPLSQL** para testes de packages, procedures e functions:
    - Um package de teste por package testado (`ut_<PACKAGE>`)
    - `--%beforeeach` para seed, `--%aftereach` para limpeza
12. **NUNCA execute testes contra schema de produção nem contra cópia de dados de produção**:
    - Usar schema dedicado de teste (ex.: `BW3_TEST`) em ambiente SIT
    - Refresh de ambiente a partir de massa sintética, nunca de dump produtivo sem mascaramento aprovado
13. Isole cada teste por **transação**:
    - `SAVEPOINT` no início + `ROLLBACK TO SAVEPOINT` no fim
    - Evitar `COMMIT` dentro do código sob teste; se inevitável, compensar com script de limpeza determinístico
    - Atenção: DDL provoca commit implícito — nunca emitir DDL dentro de um teste transacional
14. Gere massa sintética com blocos PL/SQL determinísticos (`DBMS_RANDOM` com `SEED` fixo) ou seeds em `.sql` versionados junto ao script da mudança
15. Para dados PCI, use apenas **PAN de teste** (ex.: `4111111111111111`) e CPF/CNPJ sintéticos válidos — nunca dados de portador reais
16. Para scripts de mudança (`scripts/BAN-XXXXX/`), inclua um `XX.validation.sql` com queries que comprovem o efeito esperado (contagens antes/depois, amostras dos registros afetados)
17. Seeds de dados de referência (`SYS_CONFIGURATION`, tabelas de domínio, taxas) devem ser **idempotentes** — usar `MERGE` ou `DELETE` + `INSERT` no mesmo escopo transacional
18. Nunca dependa de `SYSDATE` real nos assertions — parametrize a data ou congele via variável/coluna controlada, garantindo reprodutibilidade
19. Documente pré-requisitos de massa (schemas, tabelas, sequences, grants) no cabeçalho do script de teste

# Checklist de verificação

- [ ] Builders/Factories para criação de dados
- [ ] Faker para dados sintéticos
- [ ] Zero dados de produção em testes
- [ ] Números de cartão de teste (nunca reais)
- [ ] Testcontainers para banco de dados
- [ ] Limpeza entre testes (rollback/truncate)
- [ ] Testes independentes entre si
- [ ] Estratégia documentada
- [ ] Compliance PCI/LGPD validada

## SQL / PL/SQL / Oracle

- [ ] Testes utPLSQL com `--%beforeeach` / `--%aftereach`
- [ ] Schema de teste dedicado (nunca produção)
- [ ] Isolamento via `SAVEPOINT` + `ROLLBACK TO SAVEPOINT`
- [ ] Sem `COMMIT` implícito ou DDL dentro do teste transacional
- [ ] Massa sintética determinística (sem dump de produção)
- [ ] PAN/CPF de teste apenas
- [ ] Seeds de dados de referência idempotentes (`MERGE`)
- [ ] `XX.validation.sql` presente no `scripts/BAN-XXXXX/`
- [ ] Sem dependência de `SYSDATE` real nos assertions

# Exemplos

## Bom: factory com Faker e Testcontainers
```java
public class CustomerTestFactory {
    private static final Faker faker = new Faker(new Locale("pt-BR"));

    public static Customer createValid() {
        return Customer.builder()
            .name(faker.name().fullName())
            .email(faker.internet().emailAddress())
            .cpf(faker.cpf().valid()) // CPF sintético
            .build();
    }

    public static Customer createWithInvalidEmail() {
        return createValid().toBuilder()
            .email("invalid-email")
            .build();
    }
}

@SpringBootTest
@Testcontainers
class CustomerServiceTest {
    @Container
    static PostgreSQLContainer<?> postgres = new PostgreSQLContainer<>("postgres:15");

    @Test
    @Transactional // rollback automático
    void shouldCreateCustomer() {
        Customer customer = CustomerTestFactory.createValid();
        Customer saved = customerService.create(customer);
        assertThat(saved.getId()).isNotNull();
    }
}
```

## Ruim: dados hardcoded e de produção
```java
@Test
void testCustomer() {
    Customer c = new Customer();
    c.setName("João Silva"); // dados reais hardcoded
    c.setCpf("123.456.789-00"); // CPF real?
    c.setCardNumber("5432109876543210"); // PAN real em teste!
}
```

## Bom: utPLSQL com seed sintético e rollback por teste
```sql
CREATE OR REPLACE PACKAGE ut_bw_card_limit AS
  --%suite(BW_CARD_LIMIT)

  --%beforeeach
  PROCEDURE seed;

  --%aftereach
  PROCEDURE cleanup;

  --%test(Calcula limite disponível para cartão ativo)
  PROCEDURE should_calculate_available_limit;
END ut_bw_card_limit;
/

CREATE OR REPLACE PACKAGE BODY ut_bw_card_limit AS

  PROCEDURE seed IS
  BEGIN
    SAVEPOINT sp_test;
    INSERT INTO bw3.card (card_id, pan, status, credit_limit)
    VALUES (-1, '4111111111111111', 'ACTIVE', 1000); -- PAN de teste, ID negativo reservado a testes
  END seed;

  PROCEDURE cleanup IS
  BEGIN
    ROLLBACK TO SAVEPOINT sp_test;
  END cleanup;

  PROCEDURE should_calculate_available_limit IS
    l_available NUMBER;
  BEGIN
    l_available := bw_card_limit.get_available(p_card_id => -1);
    ut.expect(l_available).to_equal(1000);
  END should_calculate_available_limit;

END ut_bw_card_limit;
/
```

## Ruim: massa acoplada a produção e sem limpeza
```sql
-- Depende de dado real existente no ambiente e comita sem reversão
DECLARE
  l_available NUMBER;
BEGIN
  UPDATE bw3.card SET credit_limit = 5000
   WHERE pan = '5432109876543210'; -- PAN real de produção
  COMMIT;                          -- estado vaza para os próximos testes

  l_available := bw_card_limit.get_available(p_card_id => 84213); -- ID real
  dbms_output.put_line(l_available); -- sem assertion
END;
/
```

# Escalation

- Dados de produção encontrados em testes → remover imediatamente, notificar DPO
- PAN real em código de teste → incidente PCI, escalar para security
- Testes interdependentes causando flakiness → refatorar para isolamento total
- Script de teste PL/SQL executado com `CURRENT_SCHEMA` de produção → interromper, escalar para DBA e security

# Referências

- `.github/instructions/testing-strategy.md`
- `.github/instructions/pci-data-handling.instructions.md`
- `.github/instructions/testing.instructions.md`
- `.github/instructions/plsql.instructions.md`
- `.github/skills/plsql-performance/SKILL.md`
