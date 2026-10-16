---
description: "Convenções obrigatórias de automação de testes (Gherkin + Cucumber/Java) nos projetos que consomem o automation-framework da Fiserv QA Brazil."
applyTo: "**/*.feature,**/src/test/java/**/*.java,**/src/test/resources/**/*.properties,**/src/test/resources/**/*.yml"
---

# Convenções de automação (automation-framework)

Referências completas: `.github/skills/fiserv-automation-core`, `fiserv-steps-discovery`,
`fiserv-api-automation`, `fiserv-web-automation`, `fiserv-mobile-automation`.

## Antes de escrever código

- Procure o step/page object/serviço existente antes de criar um novo. Reuso > criação.
- Nunca invente dado de negócio (ID, CPF/CNPJ, serial, número de OS, credencial, token).
  Dado desconhecido vira `##<nome>##` e entra na lista de pendências.

## Arquivos `.feature`

- Linguagem de negócio. Sem seletor CSS/XPath, URL crua, nome de campo de API ou detalhe técnico.
- `Dado` prepara, `Quando` age, `Então` verifica. Asserção somente nos steps de `Então`/`Then`.
- Um step = uma intenção. Cenário sempre termina com verificação observável.
- `Scenario Outline`: todo `<placeholder>` precisa existir como coluna em `Examples:`.
- Preserve tags existentes (`@TestCaseKey`, `@qTest:*`, `@smoke`) e o charset do arquivo.
- Features ficam no classpath de teste (`src/test/resources/com/fiserv/...`), conforme
  `cucumber.features`.

## Step definitions e glue

- Classe dentro do glue configurado (padrão do framework: `com.fiserv`).
- `@ScenarioComponent` quando a classe guarda estado; estado entre classes vai no `World`.
- Proibido `static` para `Page`, `WebDriver`, `AppiumDriver` ou estado de cenário.
- `Page`/`WebDriver`/`AppiumDriver` são **injetados** pelo Spring, nunca instanciados no step.
- Steps/hooks copiáveis do framework (`@CopyableStepDef`, `@CopyableHook`) só existem via
  `@ImportStepDefinition` em `package-info.java`; depois disso, recompile.
- Hooks do projeto usam constantes de `HookOrder`, nunca números crus.

## Esperas e estabilidade

- Proibido `Thread.sleep` e espera fixa. Use `waitUntilVisible`/locators auto-aguardados
  (Playwright), `WebDriverWait` (Selenium), `isView`/`waitDisappear`/`scrollToElement` (Appium).
- Locators semânticos (`getByRole`, `getByLabel`, `getByTestId`, `accessibility id`) em vez de
  XPath posicional.

## API

- Expressões dos steps copiadas literalmente do catálogo de `DefaultRestAssuredExprSteps`.
- `submit` único por cenário; verbo em maiúsculas e sem aspas (`GET|POST|PUT|DELETE`).
- `status is {int}` como primeira asserção + ao menos uma asserção de conteúdo.
- Payload > 20 linhas ou reutilizado → `src/test/resources/payload/`. Schema →
  `src/test/resources/schema/`.
- Nome de variável de `set`/`save value`: `[A-Za-z][A-Za-z0-9]+`.

## Configuração e segredos

- URL, credencial e token vêm de `application.yml` + variável de ambiente ou `-D`.
  Nunca hardcoded em `.feature`, `.java` ou arquivo versionado.
- Configuração do framework sob o prefixo `framework.*`; chaves de negócio fora dele.

## Evidências

- `scenario.attach(bytes, mimeType, nomeDoArquivo)` — o nome do arquivo é obrigatório.
- Não duplique anexos que os hooks do framework já produzem (request/response em API,
  screenshot/vídeo no Playwright, PDF no Appium).
