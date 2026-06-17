# Plano de Implementação — Agent `fiserv-cucumber-automator`

## 1. Visão Geral

O objetivo é criar um agente especializado (`fiserv-cucumber-automator`) que auxilie engenheiros de QA a implementar steps Gherkin em cenários Cucumber usando exclusivamente os steps disponíveis na classe `DefaultRestAssuredExprSteps` do framework Rest Assured corporativo.

O agente receberá como entradas:
- Um cenário Gherkin sem steps implementados (ou com steps incompletos)
- Uma especificação OpenAPI/Swagger ou Postman Collection do endpoint
- (Opcional) Arquivos de suporte do projeto (`application.yml`, payloads, etc.)

E entregará como saída:
- O cenário Gherkin com steps implementados, usando apenas steps disponíveis na `DefaultRestAssuredExprSteps`
- Payload inline ou externalizado em `.json` conforme critérios definidos
- Mapeamento técnico documentado (fonte de cada decisão)

---

## 2. Arquivos a Criar

| Arquivo | Propósito |
|---|---|
| `.github/agents/fiserv-cucumber-automator.agent.md` | Definição do agente |
| `.github/skills/cucumber-step-implementor/SKILL.md` | Skill de implementação de steps |
| `.github/prompts/cucumber-automate.prompt.md` | Prompt reutilizável para automação rápida |

---

## 3. Estrutura do Agente — `fiserv-cucumber-automator.agent.md`

### 3.1 Metadados

```yaml
---
name: fiserv-cucumber-automator
description: >
  Agente especializado em implementar steps Gherkin para cenários Cucumber
  usando Rest Assured + DefaultRestAssuredExprSteps. Recebe cenário sem steps,
  especificação OpenAPI/Postman e arquivos de projeto, e entrega o cenário
  completamente automatizado.
tools:
  - read_file
  - grep_search
  - file_search
  - semantic_search
  - create_file
  - replace_string_in_file
  - vscode_askQuestions
---
```

### 3.2 Responsabilidades do Agente

1. **Analisar o cenário** recebido e extrair tudo que já está explícito (endpoint, método, headers, payload, status esperado, validações)
2. **Consultar o OpenAPI/Swagger** apenas para completar lacunas não cobertas pelo cenário
3. **Mapear steps disponíveis** na `DefaultRestAssuredExprSteps` e montar o cenário exclusivamente com eles
4. **Decidir externalização de payload**: inline se ≤ 20 linhas e não reutilizável; arquivo `.json` nos demais casos
5. **Bloquear e perguntar** ao QA sempre que dados de negócio obrigatórios estiverem ausentes (OS, merchant, serial, CPF, referenceNumberID, etc.)
6. **Entregar resumo técnico** com rastreabilidade de cada decisão

### 3.3 Guardrails do Agente

- **NUNCA inventar** valores de dados de teste — parar e perguntar ao QA
- **NUNCA criar step definitions customizados** se existir step padrão equivalente
- **NUNCA avançar com placeholders** (`TODO`, `<valor>`, dados fictícios)
- **SEMPRE priorizar** a feature como primeira fonte de verdade funcional
- **SEMPRE documentar** a trilha de raciocínio usada para inferir o endpoint

---

## 4. Catálogo de Steps Disponíveis

O agente deve conhecer e priorizar os seguintes steps da `DefaultRestAssuredExprSteps`:

### Configuração de Requisição
| Step Gherkin | Método Java | Uso |
|---|---|---|
| `base uri {string}` | `baseUri` | Base URL da API |
| `base path {string}` | `basePath` | Path base complementar |
| `header {string} = {string}` | `header` | Adicionar header |
| `path param {string} = {string}` | `pathParam` | Path parameter |
| `query param {string} = {string}` | `queryParam` | Query parameter |
| `request payload` + docstring | `requestPayloadFromMultilineString` | Payload inline |
| `request payload {string}` | `requestPayloadFromExpr` | Payload via expressão |
| `request payload from resources {string}` | `requestPayloadFromResources` | Payload externalizado |

### Execução da Requisição
| Step Gherkin | Método Java | Uso |
|---|---|---|
| `submit {method} {string}` | `submit(method, path)` | Submeter com URL completa |
| `submit {method}` | `submit(method)` | Submeter com base URI configurada |

### Asserções
| Step Gherkin | Método Java | Uso |
|---|---|---|
| `status is {int}` | `statusCode` | Validar status HTTP |
| `property {string} in json response body is equal to {string}` | `propertyInJsonBodyIsEqualString` | Validar campo string |
| `property value {string} in json response body is equal to {int}` | `propertyInJsonBodyIsEqualToInt` | Validar campo inteiro |
| `property {string} in json response body is not null` | `jsonBodyIsNotNull` | Campo não nulo |
| `property {string} in json response body is null` | `jsonBodyIsNull` | Campo nulo |
| `response body matches json schema` | `bodyMatchesSchema` | Validar schema |
| `response body matches json schema in resources {string}` | `bodyMatchesSchemaInClasspath` | Schema externalizado |

### Utilitários
| Step Gherkin | Método Java | Uso |
|---|---|---|
| `set {string} = {string}` | `setVar` | Definir variável |
| `expr {string}` | `expr` | Expressão arbitrária |
| `save value {string} from response to {string}` | `saveValueFromResponse` | Capturar valor do response |

---

## 5. Fluxo de Trabalho do Agente

```mermaid
flowchart TD
    A[Recebe cenário + OpenAPI + arquivos opcionais] --> B[Extrai dados explícitos do cenário]
    B --> C{Dados de negócio\nobrigatórios presentes?}
    C -- Não --> D[PARAR: Perguntar ao QA\nlista de dados faltantes]
    D --> A
    C -- Sim --> E[Consulta OpenAPI para\ncompletar lacunas]
    E --> F{Endpoint identificável\ncom segurança?}
    F -- Não, ambiguidade --> G[PARAR: Perguntar ao QA\nsomente sobre endpoint]
    G --> E
    F -- Sim --> H[Seleciona steps da\nDefaultRestAssuredExprSteps]
    H --> I{Payload > 20 linhas\nou reutilizável?}
    I -- Sim --> J[Externalizar em .json\nem src/test/resources/payload/]
    I -- Não --> K[Payload inline no cenário]
    J --> L[Montar cenário final]
    K --> L
    L --> M[Gerar resumo técnico\ncom rastreabilidade]
    M --> N[Entregar arquivos criados/alterados]
```

---

## 6. Regras de Decisão para Externalização de Payload

| Condição | Decisão |
|---|---|
| Payload ≤ 20 linhas E usado em apenas 1 cenário | Inline (docstring no step `request payload`) |
| Payload > 20 linhas | Externalizar em `src/test/resources/payload/{nome}.json` |
| Payload reutilizado em múltiplos cenários | Externalizar |
| Feature indica explicitamente reaproveitamento | Externalizar |

Step usado para payload externalizado:
```gherkin
Given request payload from resources "payload/{nome}.json"
```

---

## 7. Dados que Sempre Requerem Confirmação do QA

O agente deve **PARAR IMEDIATAMENTE** e perguntar ao QA se qualquer um dos seguintes dados não estiver disponível nos arquivos fornecidos:

- `referenceNumberId` / `referenceNumberID`
- Número de OS / `serviceorder`
- `merchantId` / `cardAcceptorIDCode`
- `institutionNumber` / `serviceContractID` / `contractId`
- Serial de terminal (`cardAcceptorTermID`, `productSerialNumber`)
- CPF / CNPJ (`identificationCPF`, `cnpj`)
- `serviceProviderID`
- `trace` / `sysRetRefNumber`
- Qualquer ID de ticket ou entidade de negócio específica do ambiente de teste

**Formato obrigatório da pergunta ao QA:**

```
⚠️ AUTOMAÇÃO PAUSADA — Dados de teste obrigatórios não encontrados

Para prosseguir com a automação do cenário "{nome do cenário}", 
preciso dos seguintes dados de teste do ambiente UAT:

1. referenceNumberId — ID do ticket/OS a ser usado
2. serviceProviderID — ID do prestador de serviço
3. [outros campos faltantes]

Por favor, forneça os valores reais confirmados para o ambiente de teste.
```

---

## 8. Formato de Saída Padrão do Agente

Quando todos os dados estiverem disponíveis, o agente entrega:

### 8.1 Resumo do Mapeamento Técnico
```
## Mapeamento Técnico

| Campo        | Valor                              | Fonte                                    |
|--------------|------------------------------------|------------------------------------------|
| Método HTTP  | POST                               | Cenário Gherkin (explícito)              |
| Endpoint     | /service-provider/v2/update/schedule | OpenAPI — operationId: updateServiceProviderSchedule |
| Content-Type | application/json                   | Padrão REST (inferido)                   |
| Status esperado | 400                             | Cenário Gherkin (explícito)              |
| referenceNumberId | 700002360479               | Fornecido pelo QA / arquivo de apoio     |
| Payload      | Inline (< 20 linhas)               | Decisão de externalização                |
| Validação    | $.message = "..."                  | Cenário Gherkin / contrato da API        |
```

### 8.2 Lista de Arquivos Criados/Alterados
```
📄 Arquivos criados/alterados:
- src/test/resources/features/schedule/update_schedule.feature  [ALTERADO]
- src/test/resources/payload/update_schedule_invalid.json       [CRIADO, se externalizado]
```

### 8.3 Cenário Automatizado Final (apenas com dados reais)

---

## 9. Padrão de Autenticação

Para APIs que exigem autenticação:

```gherkin
And header "Authorization" = "#{@authService.getCatWebFarmAccessToken()}"
```

Se não existir mecanismo de autenticação no projeto para uma API que exige auth, o agente deve:
```
⚠️ BLOQUEIO DE AUTENTICAÇÃO

A API {endpoint} exige autenticação, mas não foi identificado mecanismo 
de auth no projeto (ex.: authService, token configurado em application.yml).

Por favor, informe:
1. Existe um serviço de autenticação disponível no classpath?
2. Qual a forma de obtenção do token para este endpoint?
```

---

## 10. Exemplo Completo de Implementação

### Entrada (cenário sem steps):
```gherkin
@TestCaseKey=LBT-T1524
Scenario: Enviar data no formato incorreto e verificar a resposta de erro - FEDEX
  Given que eu tenho o payload
  When eu envio uma requisição POST para "/service-provider/v2/update/schedule"
  Then eu devo receber uma resposta com status 400
  And a resposta deve conter uma mensagem de erro
```

### Saída esperada do agente (após confirmação de dados pelo QA):
```gherkin
@TestCaseKey=LBT-T1524
Scenario: Enviar data no formato incorreto e verificar a resposta de erro - FEDEX
  Given request payload
    """
    {
      "dateTimeTransmission": "0512091032",
      "trace": "123456",
      "timeTransaction": "091032",
      "dateTransaction": "0512",
      "serviceProviderID": "100112",
      "additionalData48": {
        "referenceNumberId": "700002360479",
        "scheduleDate": "20261399999",
        "productPartNumber": "CLOFLX30-00"
      }
    }
    """
  And header "Content-Type" = "application/json"
  When submit POST "https://uat-brtmp.1dc.com/tmp-api/service-provider/v2/update/schedule"
  Then status is 400
  And property "message" in json response body is not null
```

> **Nota**: O campo `scheduleDate` com valor inválido (`"20261399999"`) é o gatilho para o erro 400. O valor exato deve ser confirmado pelo QA caso não esteja na feature ou nos arquivos de apoio.

---

## 11. Conteúdo do Arquivo `.github/agents/fiserv-cucumber-automator.agent.md`

```markdown
---
name: fiserv-cucumber-automator
description: >
  Implementa steps Gherkin em cenários Cucumber usando exclusivamente os steps
  da DefaultRestAssuredExprSteps. Recebe cenário vazio/incompleto + OpenAPI/Postman
  e entrega cenário automatizado com rastreabilidade de cada decisão técnica.
  Bloqueia e pergunta ao QA quando dados de negócio obrigatórios estiverem ausentes.
tools:
  - read_file
  - grep_search
  - file_search
  - create_file
  - replace_string_in_file
  - vscode_askQuestions
---

[corpo do agente com as instruções completas do prompt_v2.md refatoradas
 para o formato de agente, incluindo o catálogo de steps, regras de 
 externalização, lista de dados que requerem confirmação e formato de saída]
```

---

## 12. Conteúdo do Arquivo `.github/skills/cucumber-step-implementor/SKILL.md`

A skill encapsula a lógica reutilizável de mapeamento de steps, podendo ser invocada por outros agentes (ex.: `fiserv-tester`) quando precisarem gerar ou validar cenários Cucumber no contexto do projeto.

Responsabilidades da skill:
- Receber um cenário e o contrato da API
- Retornar o cenário com steps mapeados e justificativas
- Não tomar decisões sobre dados de teste (delegar para o agente pai)

---

## 13. Conteúdo do Arquivo `.github/prompts/cucumber-automate.prompt.md`

Prompt reutilizável para uso rápido no VS Code Chat:

```markdown
---
description: Implementar steps em um cenário Cucumber usando DefaultRestAssuredExprSteps
---

Implemente os steps do cenário abaixo seguindo as regras do agente fiserv-cucumber-automator.

**Cenário:**
[COLE O CENÁRIO AQUI]

**Especificação da API:**
[COLE O TRECHO RELEVANTE DO OPENAPI/SWAGGER OU INFORME O ARQUIVO]

**Dados de teste disponíveis:**
[LISTE OS DADOS DE TESTE JÁ CONHECIDOS, EX.: referenceNumberId, serviceProviderID, etc.]
```

---

## 14. Integração com o SDLC Corporativo

| Etapa | Integração |
|---|---|
| **Plan** | `fiserv-plan` identifica cenários sem steps como item do backlog de automação |
| **Implementation** | `fiserv-cucumber-automator` implementa os steps |
| **Tester** | `fiserv-tester` valida cobertura e qualidade dos cenários gerados |
| **DoD** | Cenários implementados contam para a meta de ≥ 90% de cobertura |
| **TechDocs** | `fiserv-techdocs` documenta novos cenários e payloads externalizados |

---

## 15. Critérios de Aceite do Agent

- [ ] Cenário automatizado com endpoint/método corretos conforme OpenAPI
- [ ] Uso exclusivo dos steps de `DefaultRestAssuredExprSteps`
- [ ] Payload externalizado quando aplicável (> 20 linhas ou reutilizável)
- [ ] Validações mínimas presentes: status code + campo essencial do response
- [ ] Resumo técnico com rastreabilidade de cada decisão entregue
- [ ] Agente para e pergunta ao QA quando dados de negócio estão ausentes
- [ ] Agente NÃO inventa dados de teste em nenhuma circunstância
- [ ] Feature legível e fácil de manter

---

## 16. Próximos Passos

1. **Criar** `.github/agents/fiserv-cucumber-automator.agent.md` com o corpo completo do agente baseado no `prompt_v2.md` e nas regras deste plano
2. **Criar** `.github/skills/cucumber-step-implementor/SKILL.md` com a lógica de mapeamento de steps reutilizável
3. **Criar** `.github/prompts/cucumber-automate.prompt.md` para uso rápido no chat
4. **Atualizar** `AGENTS.md` com a documentação do novo agente
5. **Atualizar** `CATALOG.md` com a nova skill e prompt
6. **Testar** o agente com os cenários de exemplo (`LBT-T1524` e `LBT-T1523`) usando o `tmpv3.json` como spec de referência
