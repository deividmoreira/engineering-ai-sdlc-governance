---
name: test-data-strategy
description: Definir estratégia de dados de teste segura e reprodutível.
category: test
appliesTo: [Java, Node.js, Python]
version: 1.0.0
---

# Objetivo

Definir estratégia de dados de teste segura, reprodutível e isolada, garantindo que testes sejam confiáveis, independentes entre si e em conformidade com LGPD e PCI-DSS quanto ao uso de dados.

# Quando usar

- Ao planejar massa de teste para nova funcionalidade
- Ao configurar testes de integração com banco de dados
- Ao revisar testes que usam dados hardcoded ou compartilhados
- Ao garantir conformidade de dados de teste com PCI/LGPD
- Ao configurar ambiente de testes com Testcontainers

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
10. Mantenha **dados de referlência** (enums, configurações) em arquivos de seed reutilizáveis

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

# Escalation

- Dados de produção encontrados em testes → remover imediatamente, notificar DPO
- PAN real em código de teste → incidente PCI, escalar para security
- Testes interdependentes causando flakiness → refatorar para isolamento total

# Referências

- `.github/instructions/testing-strategy.md`
- `.github/instructions/pci-data-handling.instructions.md`
- `.github/instructions/testing.instructions.md`
