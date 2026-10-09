---
name: "fiserv-api-automation"
description: "Referência autoritativa da automação de API REST no automation-framework: catálogo literal e completo dos 17 steps de DefaultRestAssuredExprSteps (base uri, base path, header, path/query param, request payload, submit, status is, property in json response body, save value, response body matches json schema, set, expr), ativação via @ImportStepDefinition, sintaxe e funções SpEL disponíveis (#request, #response, #responseBody, #json, #resource, #assert, #equal_to, #matches_json_schema, @beans, ${propriedades}), convenções de payload/schema no classpath, Scenario Outline, autenticação/MFA, evidências automáticas e erros comuns. Use ao implementar, revisar ou depurar cenários Gherkin de API REST neste framework."
---

# Automação de API REST (`framework-restassured-expr`)

Fonte única da verdade dos steps de API. Infraestrutura, glue e `@ImportStepDefinition` estão em
`.github/skills/fiserv-automation-core/SKILL.md`.

---

## 1. Ativação no projeto

```xml
<dependency>
    <groupId>com.fiserv.qabrazil</groupId>
    <artifactId>framework-restassured-expr</artifactId>
</dependency>
```

`src/test/java/com/fiserv/<projeto>/steps/package-info.java`:

```java
@ImportStepDefinition(DefaultRestAssuredExprSteps.class)
package com.fiserv.<projeto>.steps;

import com.fiserv.automation.framework.restassured.expr.DefaultRestAssuredExprSteps;
import com.fiserv.qabrazil.libs.stepsprocessor.ImportStepDefinition;
```

Bootstrap Spring em uma classe de glue: `@ApiTest`
(= `@SpringBootTest(classes = CommonConfiguration.class, webEnvironment = NONE)`).

> Sem o `@ImportStepDefinition` **nenhum** step de API existe no projeto: a classe
> `DefaultRestAssuredExprSteps` é `abstract` e usa `@CopyableStepDef`, que não é anotação do
> Cucumber. Quem registra os steps é a classe gerada `ImportedSteps_DefaultRestAssuredExprSteps`.

---

## 2. Catálogo completo dos steps

Expressões **literais** (copie trocando apenas os placeholders). Todas são geradas como `@Given`,
mas no Gherkin use a palavra-chave que faz sentido (`Given/When/Then/And/*`).

### 2.1 Configuração da requisição

| Expressão | Parâmetros | Efeito |
|---|---|---|
| `base uri {string}` | URI (expr) | `request.baseUri(...)` |
| `base path {string}` | path (expr) | `request.basePath(...)` |
| `path param {string} = {string}` | nome, valor (expr) | `request.pathParam(nome, valor)` |
| `query param {string} = {string}` | nome, valor (expr) | `request.queryParam(nome, valor)` |
| `header {string} = {string}` | nome, valor (expr) | `request.header(nome, valor)` |

### 2.2 Payload

| Expressão | Entrada | Efeito |
|---|---|---|
| `request payload` + **DocString** | JSON inline (`"""`) | `request.body(texto)` — **texto cru, sem avaliação SpEL** |
| `request payload {string}` | expressão SpEL que retorna String | `request.body(avaliado)` |
| `request payload from resources {string}` | caminho no classpath | `request.body(#resource('classpath:<caminho>'))` |

### 2.3 Execução

| Expressão | Parâmetros | Efeito |
|---|---|---|
| `submit {method}` | `GET\|POST\|PUT\|DELETE` | envia usando `base uri` + `base path` já configurados |
| `submit {method} {string}` | método + path/URI (expr) | **preferencial** — envia para o path/URI informado |

`{method}` é um `@ParameterType` com regex `GET|POST|PUT|DELETE`: escreva o verbo **sem aspas e em
maiúsculas**. Qualquer outro verbo (PATCH, HEAD, OPTIONS) **não é suportado** por estes steps.

### 2.4 Asserções

| Expressão | Parâmetros | Valida |
|---|---|---|
| `status is {int}` | status esperado | código HTTP |
| `property {string} in json response body is equal to {string}` | JSONPath, valor | campo **string** exato |
| `property value {string} in json response body is equal to {int}` | JSONPath, valor | campo **numérico** exato |
| `property {string} in json response body is not null` | JSONPath | presença do campo |
| `property {string} in json response body is null` | JSONPath | ausência/nulo do campo |
| `response body matches json schema` + **DocString** | schema inline | corpo inteiro contra JSON Schema |
| `response body matches json schema in resources {string}` | caminho no classpath | corpo inteiro contra schema externo |

### 2.5 Utilitários

| Expressão | Parâmetros | Efeito |
|---|---|---|
| `set {string} = {string}` | nome da variável, expressão | avalia e guarda no contexto |
| `expr {string}` | expressão SpEL | executa sem guardar o retorno |
| `save value {string} from response to {string}` | JSONPath, nome da variável | extrai do response e guarda |

Nome de variável em `set` e `save value` é validado por `[A-Za-z][A-Za-z0-9]+`: **só letras e
números, começando por letra, mínimo 2 caracteres**. Nada de `_`, `-` ou `.`.

### 2.6 Hook automático

Um `@After` anexa ao cenário `request-<nome>.txt` e, se houver resposta, `response-<nome>.txt`
(`text/plain`). **Não reimplemente** esse attach no projeto.

---

## 3. SpEL: o que é avaliado e o que está disponível

Quase todo `{string}` destes steps é **expressão**, não texto literal. A avaliação faz, nesta ordem:

1. `${chave}` → `Environment.resolvePlaceholders` (propriedade do `application.yml`, system
   property, variável de ambiente);
2. `#{...}` → template SpEL;
3. expressão SpEL pura (quando a string inteira é uma expressão, como em `expr`).

### Variáveis do contexto

| Variável | Conteúdo |
|---|---|
| `#request` | `RequestSpecification` do cenário |
| `#response` | `Response` após o `submit` |
| `#responseBody` | corpo da resposta como String |
| `#<nome>` | variável criada por `set` / `save value` |
| `@<beanName>` | qualquer bean Spring do contexto |

### Funções registradas

| Função | Uso |
|---|---|
| `#assert(valor, matcher)` | `MatcherAssert.assertThat` |
| `#equal_to(x)`, `#equal_to_ignore_case(x)` | igualdade |
| `#is_not(m)` / `#do_not(m)`, `#contains(m)`, `#any_of(iter)` | composição |
| `#null_value()`, `#not_null_value()`, `#not_null_value_of_class(c)` | nulidade |
| `#empty()`, `#iterable_with_size(m)` | coleções |
| `#json(texto)` | `JsonPath.parse(...)` → objeto navegável/mutável |
| `#resource('classpath:caminho')` | lê arquivo do classpath como String |
| `#matches_json_schema(schema)` | matcher de JSON Schema (DRAFT 2020-12) |

### Padrões úteis

```gherkin
Given base uri "${api.base-uri}"
And header "Authorization" = "#{@authService.getToken()}"
And set idUnico = "#{T(java.util.UUID).randomUUID().toString()}"
And query param "cliente" = "#{#idUnico}"
When submit GET "/clientes/#{#idUnico}"
Then status is 200
And save value "$.id" from response to "clienteId"
When submit DELETE "/clientes/#{#clienteId}"
Then status is 204
```

Montagem dinâmica de payload (padrão real do framework):

```gherkin
* expr "#body = #json(#resource('classpath:payload/produto-v1.json'))"
* expr "#body.set('title', 'Produto Eletronico')"
* expr "#body.set('price', 99.90)"
* expr "#request.body(#body.jsonString())"
```

---

## 4. Payloads e schemas

| Condição | Decisão |
|---|---|
| Payload ≤ 20 linhas **e** usado em um único cenário | inline com `request payload` + DocString |
| Payload > 20 linhas | externalizar em `src/test/resources/payload/<nome>.json` |
| Payload reutilizado em ≥ 2 cenários | externalizar |
| Payload que varia por linha do `Examples:` | externalizar uma variante por arquivo, ou um arquivo base + `#body.set(...)` |

Convenções de caminho (relativo ao classpath de teste, **sem** o prefixo `classpath:` no step):

```
src/test/resources/payload/<dominio>-<acao>.json
src/test/resources/schema/<dominio>-<recurso>-response.json
```

```gherkin
Given request payload from resources "payload/cliente-create.json"
Then response body matches json schema in resources "schema/cliente-response.json"
```

> `request payload` com DocString **não** avalia SpEL. Para payload com valor dinâmico use
> `request payload {string}` ou o padrão `#json(...) + #body.set(...) + #request.body(...)`.

---

## 5. Estrutura mínima de um cenário de API

Todo cenário REST precisa, no mínimo:

1. configuração (`base uri` e/ou `submit {method} {string}` com URL completa, headers necessários);
2. payload quando o método o exige (`POST`/`PUT`);
3. **um** `submit`;
4. `status is {int}` — primeira asserção, sempre;
5. **pelo menos uma** asserção de conteúdo (campo, nulidade ou schema).

```gherkin
#language: pt
Funcionalidade: Consulta de CEP

  Cenário: Consultar CEP válido
    Dado base uri "${url.viacep}"
    Quando submit GET "/ws/01310100/json"
    Então status is 200
    E property "$.cep" in json response body is equal to "01310-100"
    E property "$.uf" in json response body is not null
```

`Scenario Outline`: cada `<coluna>` precisa existir no `Examples:`.

```gherkin
  Esquema do Cenário: Consultar CEP <cep>
    Dado base uri "${url.viacep}"
    Quando submit GET "/ws/<cep>/json"
    Então status is <status>

    Exemplos:
      | cep      | status |
      | 01310100 | 200    |
      | 00000000 | 400    |
```

---

## 6. Autenticação

1. Procure no projeto um serviço existente (`AuthService`, `TokenService`, uso de `Mfa`) — ele é a
   fonte preferencial.
2. Com bean disponível: `And header "Authorization" = "#{@authService.getToken()}"`.
3. Com token por configuração: `And header "Authorization" = "Bearer ${api.token}"` (valor vindo de
   variável de ambiente, **nunca** hardcoded).
4. Fluxo MFA: a interface `Mfa` (`libs/mfa`) devolve `Optional<String>` com o access token,
   configurada por `framework.mfa.*`.

Se a API exige autenticação e **não há** mecanismo no projeto, **pare** e pergunte ao QA; não
invente header nem token.

---

## 7. Conexão: defaults do framework

- SSL: `relaxedHTTPSValidation()` (aceita certificado inválido em ambiente de teste).
- Conexão ociosa fechada após 60s de cada resposta.
- Log do RestAssured roteado para SLF4J (`io.restassured` em `INFO`).
- **Não há base uri padrão**: sempre informe `base uri` ou URL completa no `submit`.
- Sem suporte nativo a proxy/timeout por propriedade nestes steps — se o projeto precisar,
  configure um `RequestSpecification` próprio.

---

## 8. Erros comuns

| Sintoma | Causa | Correção |
|---|---|---|
| Step de API `UNDEFINED` | falta `@ImportStepDefinition` ou não recompilou | criar `package-info.java` e rodar `mvn test-compile` |
| `Unsupported method! Must be one of GET, POST, PUT or DELETE` | verbo fora da lista (ex.: PATCH) | usar verbo suportado ou implementar step próprio |
| `variable name should contain only letters/numbers...` | nome com `_`, `-`, `.` ou 1 caractere | renomear a variável |
| Placeholder `${...}` aparece cru na URL | propriedade inexistente no `application.yml`/ambiente | declarar a propriedade |
| `NullPointerException` em `#responseBody` | asserção antes do `submit`, ou resposta sem corpo | mover a asserção para depois do `submit` |
| Campo numérico falha com `is equal to {string}` | step errado para o tipo | usar `property value ... is equal to {int}` |
| JSONPath não encontra o campo | caminho sem `$.` ou estrutura diferente | conferir o JSON real anexado em `response-*.txt` |
| Schema sempre falha | schema de outra versão/dialeto | validador usa **DRAFT 2020-12** |
| Payload dinâmico não substitui valores | DocString não avalia SpEL | usar `request payload {string}` ou `#json(...).set(...)` |
| `request payload from resources` não acha o arquivo | caminho com `classpath:` no step, ou fora de `src/test/resources` | informar caminho relativo ao classpath |

---

## 9. Checklist

- [ ] `@ImportStepDefinition(DefaultRestAssuredExprSteps.class)` presente e compilado
- [ ] Bootstrap `@ApiTest` em uma classe de glue
- [ ] Expressões dos steps copiadas literalmente do catálogo
- [ ] `submit` único por cenário, com verbo suportado e sem aspas
- [ ] `status is {int}` como primeira asserção
- [ ] Ao menos uma asserção de conteúdo além do status
- [ ] Payload/schema externalizados conforme a regra das 20 linhas/reuso
- [ ] Nomes de variáveis válidos (`[A-Za-z][A-Za-z0-9]+`)
- [ ] URLs e segredos por propriedade/ambiente, não hardcoded
- [ ] Sem reimplementar o attach de request/response (já existe no hook)
