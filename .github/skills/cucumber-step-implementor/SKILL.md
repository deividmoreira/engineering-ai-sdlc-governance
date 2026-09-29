---
name: cucumber-step-implementor
description: Mapear e implementar steps Gherkin em cenários Cucumber usando exclusivamente DefaultRestAssuredExprSteps. Invocável por outros agentes que precisem gerar ou validar cenários REST no contexto de projetos com Rest Assured corporativo.
category: test
appliesTo: [Java, Cucumber, Rest Assured]
version: 1.0.0
---

# Objetivo

Implementar steps Gherkin em cenários Cucumber usando exclusivamente os steps da `DefaultRestAssuredExprSteps`, garantindo legibilidade, rastreabilidade técnica e ausência de dados fictícios. Campos de negócio não disponíveis são marcados com o padrão `##<nomeCampo>##` para confirmação posterior pelo QA.

# Quando usar

- Ao automatizar um cenário de teste de API que usa Cucumber + Rest Assured
- Ao receber solicitação por arquivo `.feature` + `TestCaseKey`/ID do cenário (ex.: `LBT-T1524`)
- Ao revisar cenários existentes para garantir uso correto dos steps padrão
- Ao verificar se um cenário usa steps fora do catálogo oficial
- Ao ser invocado pelo `fiserv-cucumber-automator` para mapeamento específico de steps
- Ao ser invocado pelo `fiserv-tester` para geração de cenários de integração

# Instruções

## 0. Resolução de cenário por arquivo + ID

Quando a entrada vier no formato "implemente o cenário `<ID>` do arquivo `<arquivo>.feature`":

1. Abrir o arquivo `.feature` informado
2. Localizar o cenário por `@TestCaseKey=<ID>`
3. Se não existir `@TestCaseKey`, buscar por `<ID>` nas tags ou descrição próximas ao `Scenario:`
4. Extrair o bloco completo do cenário (tags + linha `Scenario` + steps)
5. Se houver mais de um cenário compatível com o mesmo ID, retornar ambiguidade
6. Se não houver cenário compatível, retornar erro claro de não encontrado

Formato de resposta para casos especiais:

- **Ambiguidade**:
  `Foram encontrados múltiplos cenários para o ID <ID> no arquivo <arquivo>.feature. Informe o nome exato do Scenario a implementar.`
- **Não encontrado**:
  `Nenhum cenário com ID <ID> foi encontrado no arquivo <arquivo>.feature.`

## 1. Priorização de Fontes

Sempre seguir esta ordem ao decidir o conteúdo de um step:

1. **Cenário/Feature** — fonte primária e inviolável para endpoint, método, status e validações explícitas. Quando o cenário for o BDD funcional canônico aprovado no gate `BDD Ready` (ver `.github/skills/bdd-specification/SKILL.md`), a implementação técnica é uma derivação vinculada por ID de cenário — nunca reescreva o comportamento funcional para acomodar o que o código do produto faz.
2. **OpenAPI/Swagger** — complementar lacunas, confirmar contrato, inferir schema.
3. **`application.yml`** — base URI, configurações de ambiente.
4. **Arquivos de payload em `src/test/resources/payload/`** — reutilizar se existirem.

## 2. Catálogo Oficial de Steps

### PRIORIDADE ALTA — Usar sempre que aplicável

```gherkin
# Payload inline (≤ 20 linhas, não reutilizável)
Given request payload
  """
  { "campo": "valor" }
  """

# Payload externalizado (> 20 linhas ou reutilizável)
Given request payload from resources "payload/nome-do-arquivo.json"

# Header obrigatório para APIs JSON
And header "Content-Type" = "application/json"

# Submissão com URL completa (forma preferencial)
When submit POST "https://host/path"
When submit GET "https://host/path"
When submit PUT "https://host/path"
When submit DELETE "https://host/path"

# Status HTTP — sempre obrigatório como primeira asserção
Then status is 200
Then status is 400
Then status is 404
```

### PRIORIDADE MÉDIA — Usar quando aplicável

```gherkin
# Asserções de campo
And property "$.campo" in json response body is equal to "valor esperado"
And property value "$.campo" in json response body is equal to 42
And property "$.campo" in json response body is not null
And property "$.campo" in json response body is null

# Parâmetros de URL
And query param "merchantId" = "000000091088516"
And path param "institutionNumber" = "00000001"

# Base URI + path (alternativa ao submit com URL completa)
Given base uri "https://uat-brtmp.1dc.com"
And base path "/tmp-api/v1/resource"
When submit POST
```

### PRIORIDADE BAIXA — Usar com parcimônia

```gherkin
# Captura de valor para encadeamento entre cenários
And save value "$.referenceNumberId" from response to "savedRef"

# Variável de contexto
Given set "varName" = "valor"

# Expressão arbitrária (Spring EL) — apenas quando sem alternativa padrão
And expr "#{@algumServico.metodo()}"

# Validação de schema (quando schema JSON disponível)
And response body matches json schema in resources "schemas/response-schema.json"
```

## 3. Regra de Externalização de Payload

| Critério | Ação |
|---|---|
| Payload ≤ 20 linhas E cenário único | Inline com docstring |
| Payload > 20 linhas | Externalizar em `src/test/resources/payload/` |
| Payload compartilhado entre ≥ 2 cenários | Externalizar em `src/test/resources/payload/` |
| Feature indica reaproveitamento | Externalizar |

**Convenção de nome para payloads externalizados:**
```
src/test/resources/payload/{dominio}/{acao}-{contexto}.json
Exemplos:
  payload/schedule/update-schedule-invalid-date.json
  payload/install/install-valid-request.json
  payload/cancel/cancel-order-request.json
```

## 4. Marcação de Dados Ausentes

Quando dados de negócio não estiverem disponíveis nos arquivos fornecidos, marcar com:

```
##<nomeDoCampo>##
```

**Campos que SEMPRE requerem este tratamento se não fornecidos:**

| Campo | Exemplo de Tag |
|---|---|
| CPF do operador | `##cpf##` |
| CNPJ do merchant | `##cnpj##` |
| Número de OS / referência | `##referenceNumberId##` |
| ID do prestador | `##serviceProviderID##` |
| Serial do terminal | `##serialTerminal##` |
| ID do merchant | `##merchantId##` |
| Número da instituição | `##institutionNumber##` |
| ID do contrato | `##contractId##` |
| Part number | `##partNumber##` |
| Endereço completo | `##endereco##` |
| Número do endereço | `##numeroEndereco##` |
| CEP | `##cep##` |
| Cidade | `##cidade##` |
| LTN / chip serial | `##ltn##` |

**NUNCA** usar:
- Valores genéricos como `123456`, `test`, `valor`
- Placeholders como `TODO`, `<valor>`, `XXXXX`
- Dados inventados que pareçam reais (CPFs válidos gerados, por exemplo)

## 5. Autenticação

Padrão para APIs com autenticação via `authService`:
```gherkin
And header "Authorization" = "#{@authService.getCatWebFarmAccessToken()}"
```

Se o projeto não tiver mecanismo de autenticação identificável, retornar aviso ao agente pai indicando bloqueio.

## 6. Estrutura Mínima de um Cenário

Todo cenário implementado deve ter ao **mínimo**:

```gherkin
# 1. Payload ou parâmetros de entrada
Given request payload
  """
  { ... }
  """
# 2. Headers obrigatórios  
And header "Content-Type" = "application/json"
# 3. Execução
When submit {METHOD} "{URL}"
# 4. Validação de status (OBRIGATÓRIA)
Then status is {codigo}
# 5. Ao menos uma validação de campo do response
And property "$.campo" in json response body is ...
```

**Exceção ao passo 5**: quando o contrato aprovado declarar explicitamente resposta sem corpo (ex.: `204 No Content`), `status is {int}` é a asserção suficiente. Nunca inventar um campo de response para satisfazer a regra geral — se houver dúvida sobre o contrato ter ou não corpo, parar e perguntar ao QA.

## 7. Saída desta Skill

Ao ser invocada, esta skill retorna:

1. **Mapeamento de steps**: tabela com cada step mapeado e justificativa de escolha
2. **Cenário implementado**: Gherkin completo com steps corretos
3. **Lista de `##tags##`**: campos pendentes para confirmação do QA (se houver)
4. **Decisão de externalização**: se payload foi ou não externalizado e por quê
5. **Origem do cenário**: informar se o cenário veio de texto direto ou de arquivo `.feature` + ID

# Exemplos

## Exemplo 1 — Cenário de erro 400 (payload inline)

**Entrada:**
```gherkin
Scenario: Enviar CPF inválido e verificar erro de validação
  Given que o usuário envia um CPF inválido
  When acessa a API de agendamento
  Then deve receber erro 400
```

**Saída:**
```gherkin
Scenario: Enviar CPF inválido e verificar erro de validação
  Given request payload
    """
    {
      "dateTimeTransmission": "0512091032",
      "identificationCPF": "987654321-00",
      "serviceProviderID": "##serviceProviderID##",
      "additionalData48": {
        "referenceNumberId": "##referenceNumberId##",
        "scheduleDate": "202601302359",
        "productPartNumber": "##productPartNumber##"
      }
    }
    """
  And header "Content-Type" = "application/json"
  When submit POST "https://uat-brtmp.1dc.com/tmp-api/service-provider/v2/update/schedule"
  Then status is 400
  And property "message" in json response body is equal to "CPF invalido"
```

## Exemplo 2 — Cenário positivo com query param (GET)

**Entrada:**
```gherkin
Scenario: Consultar lista de tickets por merchant
  Given que existe um merchant válido
  When eu consulto os tickets do merchant
  Then devo receber a lista com status 200
```

**Saída:**
```gherkin
Scenario: Consultar lista de tickets por merchant
  Given query param "merchantId" = "##merchantId##"
  And query param "page" = "0"
  And query param "pageSize" = "10"
  When submit GET "https://uat-brtmp.1dc.com/tmp-api/v1/ticket-list"
  Then status is 200
  And property "$.referenceNumberID" in json response body is not null
```

**Pendências:**
```
⚠️ Dados pendentes:
- ##merchantId## — ID do merchant (cardAcceptorIDCode) válido no ambiente UAT
```
