---
description: Implementar steps em um cenário Cucumber usando DefaultRestAssuredExprSteps. Use este prompt para automatizar rapidamente um cenário de teste de API REST com Cucumber + Rest Assured corporativo.
---

Você é um engenheiro de automação de testes API. Implemente os steps do cenário Gherkin abaixo usando **exclusivamente** os steps da `DefaultRestAssuredExprSteps`.

> Se o cenário ainda não existir (você tem apenas o requisito/issue), use antes o prompt `.github/prompts/qa-bdd.prompt.md` (agente `fiserv-qa-specification`) para chegar a um BDD funcional aprovado (`BDD Ready`) — este prompt automatiza um cenário já especificado, não escreve a especificação funcional.

Este prompt aceita dois modos de entrada:
- **Modo A**: cenário Gherkin colado diretamente
- **Modo B**: arquivo `.feature` + `TestCaseKey`/ID do cenário (ex.: `LBT-T1524`)

## Regras obrigatórias

1. A feature é a **primeira fonte de verdade** — não sobrescreva dados explícitos sem justificativa
2. Use o OpenAPI/Swagger apenas para completar lacunas da feature
3. **NUNCA** invente dados de negócio (IDs, CPFs, seriais, números de OS, etc.)
4. Dados ausentes devem ser marcados com `##<nomeCampo>##` (ex: `##cpf##`, `##merchantId##`, `##referenceNumberId##`)
5. Use apenas steps listados abaixo — não crie step definitions customizados
6. Payload inline se ≤ 20 linhas e não reutilizável; arquivo `.json` nos demais casos

## Steps disponíveis (DefaultRestAssuredExprSteps)

**Configuração:**
- `base uri {string}` / `base path {string}`
- `header {string} = {string}`
- `path param {string} = {string}` / `query param {string} = {string}`
- `request payload` + docstring (inline)
- `request payload from resources {string}` (externalizado)

**Execução:**
- `submit POST {string}` / `submit GET {string}` / `submit PUT {string}` / `submit DELETE {string}`

**Asserções:**
- `status is {int}` — **sempre obrigatório**
- `property {string} in json response body is equal to {string}`
- `property value {string} in json response body is equal to {int}`
- `property {string} in json response body is not null`
- `property {string} in json response body is null`
- `response body matches json schema in resources {string}`

**Utilitários:**
- `set {string} = {string}` / `expr {string}`
- `save value {string} from response to {string}`

---

## Cenário a implementar

```gherkin
[COLE O CENÁRIO AQUI]
```

## Alternativa: cenário por arquivo .feature + ID

Se você não colar o cenário, informe:

```text
featureFile: [CAMINHO_DO_ARQUIVO.feature]
scenarioId: [EX: LBT-T1524]
```

Regra de seleção:
- Procurar primeiro por `@TestCaseKey=<scenarioId>`
- Se não encontrar, procurar por `<scenarioId>` em tags/descrição próximas ao `Scenario:`
- Se houver múltiplos matches, retornar ambiguidade e pedir o nome exato do `Scenario`

## Especificação da API

> Informe o arquivo OpenAPI/Swagger (ex: `#file:api-spec.json`) ou cole o trecho relevante abaixo:

```json
[COLE O TRECHO DO OPENAPI OU REFERENCIE O ARQUIVO]
```

## Dados de teste já disponíveis

> Liste os dados de negócio que você já tem confirmados para o ambiente de teste. Campos não listados aqui serão marcados com `##<nome>##`.

```
- referenceNumberId: [valor se conhecido]
- serviceProviderID: [valor se conhecido]
- merchantId / cardAcceptorIDCode: [valor se conhecido]
- cpf / identificationCPF: [valor se conhecido]
- [outros campos específicos do cenário]
```

---

## Saída esperada

Entregue nesta ordem:
1. **Mapeamento técnico** — tabela com endpoint, método, headers, payload, validações e fonte de cada dado
2. **Cenário automatizado final** — Gherkin completo com steps implementados (dados ausentes com `##tag##`)
3. **Pendências** — lista de campos marcados com `##` que o QA precisa confirmar (se houver)
