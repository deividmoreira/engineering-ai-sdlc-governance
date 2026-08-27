# Cucumber Agent - Guia de Uso

Este documento mostra como usar o agente `fiserv-cucumber-automator` para implementar steps em cenarios Cucumber com `DefaultRestAssuredExprSteps`.

## 1. Quando usar

Use o agente quando voce tiver:
- Um cenario Gherkin sem steps implementados
- Uma spec OpenAPI/Swagger ou Postman
- (Opcional) arquivos de apoio como `application.yml` e payloads

## 1.1 Como localizar este guia no filesystem

Se voce instalou pelo Nexus e quer apenas descobrir o caminho local deste `.md`, execute:

```text
npx onefiserv-ai-flow help --preset cucumber
```

O comando imprime no console o caminho absoluto da documentacao do preset cucumber.

## 2. Como chamar o agente

O agente aceita dois formatos:
- Cenario colado diretamente no prompt
- Referencia por arquivo `.feature` + ID/TestCaseKey do cenario

Exemplo de chamada no chat:

```text
@fiserv-cucumber-automator
Implemente os steps do cenario abaixo usando a spec em #file:docs/cucumber/tmpv3.json

@TestCaseKey=LBT-T1524
Scenario: Enviar data no formato incorreto e verificar a resposta de erro - FEDEX
  Given que eu tenho o payload
  When eu envio uma requisicao POST para "/service-provider/v2/update/schedule"
  Then eu devo receber uma resposta com status 400
  And a resposta deve conter uma mensagem de erro
```

Exemplo por arquivo + ID:

```text
@fiserv-cucumber-automator
Implemente o cenario "LBT-T1524" do arquivo src/test/resources/features/schedule/update_schedule.feature,
usando a spec em #file:docs/cucumber/tmpv3.json
```
Se o arquivo .feature estiver aberto na IDE (VSCode) e selecionado na janela do gh copilot apenas referencie o ID do cenário. Exemplo se o arquivo:  src/test/resources/features/schedule/update_schedule.feature estiver aberto e habilidado no file context da janela do gh copilot use o prompt abaixo. 

```text
@fiserv-cucumber-automator
Implemente o cenario "LBT-T1524"
usando a spec em #file:docs/cucumber/tmpv3.json
```

Regra de busca do cenario nesse modo:
- O agente procura primeiro por `@TestCaseKey=LBT-T1524`
- Se nao achar, procura o ID nas tags/descricao proximas do `Scenario:`
- Se houver mais de um cenario com o mesmo ID, o agente pede desambiguacao

## 3. Regras principais

- A feature e a primeira fonte de verdade
- A spec da API complementa apenas o que estiver faltando
- Nao inventar dados de negocio (CPF, CNPJ, IDs, endereco, serial etc.)
- Se faltar dado, usar tag no formato `##<nomeDoCampo>##`

## 4. Padrao de tags para dados ausentes

Quando um dado nao estiver disponivel, o agente deve marcar no cenario:

- CPF: `##cpf##`
- CNPJ: `##cnpj##`
- Endereco: `##endereco##`
- CEP: `##cep##`
- Reference Number: `##referenceNumberId##`
- ID do prestador: `##serviceProviderID##`
- Merchant: `##merchantId##`
- Serial do terminal: `##serialTerminal##`

## 5. Exemplo de saida esperada (com tags)

```gherkin
@TestCaseKey=LBT-T1524
Scenario: Enviar data no formato incorreto e verificar a resposta de erro - FEDEX
  Given request payload
    """
    {
      "dateTimeTransmission": "0512091032",
      "trace": "##trace##",
      "timeTransaction": "091032",
      "dateTransaction": "0512",
      "serviceProviderID": "##serviceProviderID##",
      "additionalData48": {
        "referenceNumberId": "##referenceNumberId##",
        "scheduleDate": "99991399999",
        "productPartNumber": "##productPartNumber##"
      }
    }
    """
  And header "Content-Type" = "application/json"
  When submit POST "https://uat-brtmp.1dc.com/tmp-api/service-provider/v2/update/schedule"
  Then status is 400
  And property "message" in json response body is not null
```

## 6. Exemplo de uso com payload externalizado

Use payload externalizado quando:
- O JSON tiver mais de 20 linhas
- O mesmo payload for reutilizado em mais de um cenario

Exemplo:

```gherkin
Given request payload from resources "payload/schedule/update-schedule-invalid-date.json"
And header "Content-Type" = "application/json"
When submit POST "https://uat-brtmp.1dc.com/tmp-api/service-provider/v2/update/schedule"
Then status is 400
And property "message" in json response body is not null
```

## 7. Exemplo de prompt completo para uso diario

```text
@fiserv-cucumber-automator
Implemente os steps do cenario abaixo com base em #file:docs/cucumber/tmpv3.json.

Regras:
1) Use apenas steps da DefaultRestAssuredExprSteps
2) Se faltar dado de negocio, marque com ##<campo>##
3) Entregue mapeamento tecnico + cenario final + lista de pendencias

Cenario:
@TestCaseKey=LBT-T9999
Scenario: Atualizar schedule com dado invalido e validar erro
  Given que eu tenho o payload
  When eu envio uma requisicao POST para "/service-provider/v2/update/schedule"
  Then eu devo receber uma resposta com status 400
  And a resposta deve conter uma mensagem de erro
```

## 8. Checklist rapido

Antes de finalizar, confirme:
- Steps sao da `DefaultRestAssuredExprSteps`
- Existe `status is {int}` no cenario
- Ha pelo menos 1 validacao de campo no body
- Dados desconhecidos estao com `##tag##`
- Nao existem dados inventados
- Se a entrada foi por arquivo `.feature`, o ID/TestCaseKey foi localizado corretamente

## 9. Exemplo pratico usando o cucumber-automate.prompt.md

Use este fluxo quando quiser aproveitar o template pronto em `.github/prompts/cucumber-automate.prompt.md`.

Passo a passo:
1. Abra o arquivo `.github/prompts/cucumber-automate.prompt.md`
2. Copie o conteudo do prompt para o chat
3. Preencha os blocos `[COLE O CENARIO AQUI]` e `[COLE O TRECHO DO OPENAPI OU REFERENCIE O ARQUIVO]`
4. Informe os dados ja conhecidos em `Dados de teste ja disponiveis`
5. Envie para o agente `@fiserv-cucumber-automator`

Exemplo completo (modo A: cenario colado):

```text
@fiserv-cucumber-automator
Voce e um engenheiro de automacao de testes API. Implemente os steps do cenario Gherkin abaixo usando exclusivamente os steps da DefaultRestAssuredExprSteps.

Regras obrigatorias:
1. A feature e a primeira fonte de verdade
2. Use o OpenAPI apenas para completar lacunas
3. NUNCA invente dados de negocio
4. Dados ausentes devem usar ##<nomeCampo>##

Cenario a implementar:
@TestCaseKey=LBT-T1524
Scenario: Enviar data no formato incorreto e verificar a resposta de erro - FEDEX
  Given que eu tenho o payload
  When eu envio uma requisicao POST para "/service-provider/v2/update/schedule"
  Then eu devo receber uma resposta com status 400
  And a resposta deve conter uma mensagem de erro

Especificacao da API:
#file:docs/cucumber/tmpv3.json

Dados de teste ja disponiveis:
- serviceProviderID: 90001
- referenceNumberId: 123456
- merchantId: [nao informado]
- cpf: [nao informado]

Saida esperada:
1. Mapeamento tecnico
2. Cenario automatizado final
3. Pendencias com campos marcados em ## ##
```

Resultado esperado desse fluxo:
- O agente converte o cenario para steps validos da `DefaultRestAssuredExprSteps`
- Campos sem valor confirmado ficam marcados como `##campo##`
- A resposta vem organizada em mapeamento tecnico, cenario final e pendencias

Exemplo completo (modo B: arquivo .feature + scenarioId):

```text
@fiserv-cucumber-automator
Voce e um engenheiro de automacao de testes API. Implemente os steps do cenario usando exclusivamente os steps da DefaultRestAssuredExprSteps.

featureFile: src/test/resources/features/schedule/update_schedule.feature
scenarioId: LBT-T1524

Especificacao da API:
#file:docs/cucumber/tmpv3.json

Dados de teste ja disponiveis:
- serviceProviderID: 90001
- referenceNumberId: 123456

Regras de selecao:
- Procurar primeiro por @TestCaseKey=LBT-T1524
- Se nao encontrar, procurar LBT-T1524 nas tags/descricao proximas ao Scenario
- Se houver mais de um match, pedir o nome exato do Scenario

Saida esperada:
1. Mapeamento tecnico
2. Cenario automatizado final
3. Pendencias com campos marcados em ## ##
```

Quando preferir o modo B:
- Quando o cenario oficial ja existe no repositorio
- Quando voce quer evitar colar Gherkin grande no chat
- Quando ha rastreabilidade por `TestCaseKey` no arquivo `.feature`
