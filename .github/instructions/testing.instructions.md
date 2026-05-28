---
applyTo: "**/*Test.java, **/*Spec.ts, **/*_test.py, **/*.spec.ts, **/*.test.ts, **/*_test.dart"
---

# Testing Instructions

Use estas instruções quando a mudança tocar testes ou quando precisar gerar/revisar testes.

## Objetivo

Padronizar decisões e respostas do agente para criação, revisão e manutenção de testes automatizados.

## Diretrizes

### Metas obrigatórias
- Cobertura total ≥ 90% (bloqueante em CI)
- Distribuição: ≥ 70% unitários, ≥ 20% integração, ≥ 10% e2e/contrato
- Delta coverage ≥ 90% (código novo ou alterado)
- Referência: `.github/instructions/quality-gates.md`

### Pattern: AAA (Arrange-Act-Assert)
- **Arrange**: preparar dados e dependências
- **Act**: executar a ação sendo testada (uma única ação)
- **Assert**: verificar o resultado esperado (um assert lógico por teste)

### Naming convention
- Java: `deve_[comportamento]_quando_[condição]` ou `should_[behavior]_when_[condition]`
- Node.js: `it('should [behavior] when [condition]')`
- Python: `test_should_[behavior]_when_[condition]`

### Cenários obrigatórios para toda lógica de negócio
- Cenário positivo (happy path)
- Cenário negativo (input inválido, erro esperado)
- Cenários de borda (null, vazio, limites, overflow)
- Cenários de erro (exceção, timeout, falha de dependência)

### Testes unitários
- Rápidos (< 100ms por teste) e determinísticos
- Sem I/O: sem banco, sem rede, sem filesystem
- Mocks para dependências externas — mas não mock de tudo
- Foco em lógica de negócio, validações e transformações

### Testes de integração
- Testcontainers para banco de dados real
- WireMock / nock para APIs externas
- Validar boundaries reais: serialização, queries, transações
- Podem ser mais lentos — rodar em stage separada no CI

### Testes de contrato
- Obrigatórios para serviços que consomem ou expõem APIs
- Pact ou Spring Cloud Contract
- Verificar backward compatibility de contratos

### Dados de teste
- Nunca usar dados reais de produção
- Builders ou factories para criar dados de teste
- Dados mínimos — somente o necessário para o cenário
- Cleanup após execução (transação rollback ou truncate)

### Anti-patterns — nunca faça
- ❌ `@Disabled` / `xit` / `skip` sem issue de tracking
- ❌ Testes que dependem de ordem de execução
- ❌ Assertions genéricas (`assertNotNull` sem validar valor)
- ❌ Testes com `Thread.sleep` — use `Awaitility` ou equivalente
- ❌ Catch de exceção no teste para "não falhar" — use `assertThrows`
- ❌ Cobertura fake: executar código sem validar resultado

### Ferramentas por stack
- Java: JUnit 5, Mockito, AssertJ, Testcontainers, WireMock, JaCoCo
- Node.js: Jest, Supertest, nock, Testcontainers, Istanbul/nyc
- Python: pytest, pytest-mock, pytest-cov, Testcontainers, responses

## Standards aplicáveis
- `.github/instructions/testing-strategy.md` — estratégia detalhada e pirâmide
- `.github/instructions/quality-gates.md` — metas numéricas
- `.github/instructions/guardrails.md` — GR-QUA-01 (cobertura) e GR-QUA-02 (testes obrigatórios)
