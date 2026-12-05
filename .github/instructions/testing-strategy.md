# Testing Strategy

## Meta obrigatória

- **Cobertura total ≥ 90%** — Gate bloqueante em CI/CD (referência: `.github/instructions/quality-gates.md`)
- **Delta coverage ≥ 90%** — Código novo ou alterado deve ter cobertura mínima de 90%

## Pirâmide de testes — enforcement rígido

| Tipo | Proporção mínima | Foco | Exemplo |
|------|-------------------|------|---------|
| Unitário | ≥ 70% | Lógica de negócio isolada, validações, transformações | Testar regra de cálculo de juros sem dependências externas |
| Integração | ≥ 20% | Boundaries: banco, APIs externas, messaging, cache | Testar repositório com Testcontainers (Postgres real) |
| E2E / contrato | ≥ 10% | Fluxos completos, contratos entre serviços | Pact test entre producer e consumer |

## Princípios

- Priorizar cobertura em lógica de negócio crítica
- Testes unitários devem ser rápidos (< 100ms por teste) e determinísticos (sem dependência de I/O)
- Testes de integração validam boundaries reais (banco, APIs, filas)
- Testes de contrato garantem interoperabilidade entre serviços
- Dados de teste nunca devem conter dados reais de produção ou dados sensíveis

## Regras por stack

### Java (Spring Boot / Quarkus)

- Framework: JUnit 5 + Mockito + AssertJ
- Cobertura: JaCoCo (relatório XML para CI)
- Integração: Testcontainers para banco, WireMock para APIs externas
- Contrato: Spring Cloud Contract ou Pact
- Naming: `deve_[comportamento]_quando_[condição]` ou `should_[behavior]_when_[condition]`
- Pattern: AAA (Arrange-Act-Assert), um assert lógico por teste
- Java 17 e 21 suportados; 21 recomendado

### Node.js / TypeScript

- Framework: Jest + Supertest
- Cobertura: Istanbul/nyc (relatório lcov para CI)
- Integração: Testcontainers + nock para HTTP mocks
- Contrato: Pact.js
- Naming: `it('should [behavior] when [condition]')`
- Pattern: AAA, mocks declarados no `beforeEach`

### Python

- Framework: pytest + pytest-mock + pytest-cov
- Cobertura: coverage.py (relatório XML para CI)
- Integração: Testcontainers + responses/httpx-mock
- Contrato: Pact Python
- Naming: `test_should_[behavior]_when_[condition]`
- Pattern: AAA, fixtures para setup

## Exceções de cobertura

Os seguintes tipos de código não contam para o cálculo de cobertura:

- DTOs puros (apenas getters/setters, sem lógica)
- Classes de configuração (beans, profiles)
- Main class / entry point
- Código gerado automaticamente (MapStruct, Lombok, Protobuf)
- Migrations de banco de dados

Exceções devem ser configuradas explicitamente no `sonar-project.properties` ou equivalente.

## Quality expectations

- Código novo deve incluir testes automatizados — PRs sem testes para lógica de negócio são bloqueados
- Falha de teste bloqueia promoção para qualquer ambiente superior
- Evidência de testes deve ser rastreável no pipeline CI/CD (relatórios JUnit XML)
- Testes flaky devem ser corrigidos ou removidos em até 5 dias úteis — nunca ignorados com `@Disabled`

## Anti-patterns

- ❌ Testes que dependem de ordem de execução
- ❌ Testes que acessam recursos externos reais (banco de produção, API de terceiros)
- ❌ `@Disabled` / `xit` / `@pytest.mark.skip` sem issue de tracking
- ❌ Assertions genéricas (`assertNotNull` sem validar valor)
- ❌ Testes que apenas executam código sem validar resultado (cobertura fake)
- ❌ Mock de tudo — testes sem valor que sempre passam

## Referências

- `.github/instructions/quality-gates.md` — metas numéricas e gates de CI
- `.github/instructions/guardrails.md` — GR-QUA-01 (cobertura) e GR-QUA-02 (testes obrigatórios)
- `.github/skills/unit-test-generator/SKILL.md` — geração de testes unitários
- `.github/skills/coverage-enforcement/SKILL.md` — enforcement de cobertura
