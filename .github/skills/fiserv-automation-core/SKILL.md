---
name: "fiserv-automation-core"
description: "Referência autoritativa do núcleo do automation-framework da Fiserv QA Brazil (com.fiserv.qabrazil): mapa dos módulos (common, restassured, restassured-expr, playwright, selenium, appium, csv, database, libs/mfa, libs/imported-steps), bootstrap Spring Boot + Cucumber (@ApiTest, @CucumberWebDriverTests, @SpringBootTest), escopos de bean (@ScenarioScope/@ScenarioComponent/@ThreadScope/@SingletonScope), glue e cucumber.properties, mecanismo @ImportStepDefinition/@CopyableStepDef/@CopyableHook, serviços comuns (World, TextService, Resources, DateMaker), HookOrder, layout de projeto consumidor e troubleshooting de wiring. Use ao escrever ou revisar step definitions, hooks, page objects e configuração de qualquer projeto de automação que consome este framework, ou ao diagnosticar 'step undefined', bean não injetado e glue não carregado."
---

# Núcleo do automation-framework (Fiserv QA Brazil)

Fonte única da verdade sobre **como o framework é montado** e **como um projeto consumidor se
conecta a ele**. Skills irmãs cobrem cada stack:

| Stack | Skill |
|---|---|
| API REST | `.github/skills/fiserv-api-automation/SKILL.md` |
| Web (Playwright/Selenium) | `.github/skills/fiserv-web-automation/SKILL.md` |
| Mobile (Appium) | `.github/skills/fiserv-mobile-automation/SKILL.md` |
| Descoberta de steps do projeto | `.github/skills/fiserv-steps-discovery/SKILL.md` |

> **Regra de ouro:** o framework entrega **infraestrutura** (beans, hooks, page objects base,
> evidências, configuração). **Steps prontos existem em um único lugar**:
> `DefaultRestAssuredExprSteps` (API). Em Web, Mobile, CSV e Database **não há step definitions**
> — o projeto escreve os seus sobre os beans do framework.

---

## 1. Mapa dos módulos

GroupId raiz: `com.fiserv.qabrazil`. Pacote raiz do código: `com.fiserv`
(`Constants.FRAMEWORK_SOURCE_ROOT`).

| Módulo | Pacote | O que entrega | Steps prontos |
|---|---|---|---|
| `framework-common` | `com.fiserv.automation.framework.common` | escopos, `World`, `TextService`, `Resources`, `DateMaker`, `HookOrder`, logging/AOP, `cucumber.properties` padrão | — |
| `framework-parent-cucumber` | (pom) | dependências Cucumber/TestNG + **annotation processor** dos imported steps | — |
| `framework-restassured` | `...framework.restassured` | `RestAssuredContext`, `RequestSpecification` `@ScenarioScope`, matchers, log via SLF4J, anotação `@ApiTest` | não |
| `framework-restassured-expr` | `...framework.restassured.expr` | **`DefaultRestAssuredExprSteps`** (17 steps), contexto SpEL, JSON Schema | **sim** |
| `framework-playwright` | `...framework.playwright` | `Page`/`BrowserContext`/`Browser` como beans, `BasePage`, `PlaywrightHook`, screenshot/vídeo/PDF/storage state | não |
| `framework-selenium` | `...framework.selenium` | bean `WebDriver` (Chrome), `@CucumberWebDriverTests` | não |
| `framework-appium` | `...framework.appium` | `AppiumDriver` (Android/iOS), `BaseScreen`, `AppiumHook`, Flutter, PDF de evidências, SauceLabs | não |
| `framework-csv` | `com.fiserv.qabrazil` | `CsvService` (leitura/escrita CSV, sem Spring) | não |
| `framework-database` | (pom) | só agrega dependências: spring-data-jpa, hibernate-core, `ojdbc8`, lombok, JAXB | não |
| `libs/mfa` | `com.fiserv.qabrazil.libs.mfa` | interface `Mfa` → token MFA/OTP (`framework.mfa.*`) | não |
| `libs/imported-steps-annotations` / `-processor` | `com.fiserv.qabrazil.libs.stepsprocessor` | mecanismo de **importação de steps** entre módulos | — |

---

## 2. Bootstrap: Spring Boot + Cucumber

Toda classe de glue (steps/hooks) precisa que o contexto Spring exista. O framework oferece
meta-anotações prontas:

| Anotação | Módulo | Equivale a |
|---|---|---|
| `@ApiTest` | `framework-restassured` | `@SpringBootTest(classes = CommonConfiguration.class, webEnvironment = NONE)` |
| `@CucumberWebDriverTests` | `framework-selenium` | `@SpringBootTest(classes = {WebDriverConfiguration.class, CommonConfiguration.class})` |

Playwright e Appium **não** têm meta-anotação: declare explicitamente.

```java
@SpringBootTest(classes = {PlaywrightConfiguration.class, CommonConfiguration.class})
public class LoginSteps { ... }
```

```java
@SpringBootTest(classes = {AppiumConfiguration.class, CommonConfiguration.class})
public class LoginScreenSteps { ... }
```

`CommonConfiguration` é `@TestConfiguration` com `@ComponentScan("com.fiserv")`,
`@ConfigurationPropertiesScan("com.fiserv")` e `@EnableRetry`, e registra o escopo `thread`.

> A anotação de bootstrap precisa aparecer em **uma** classe de glue do projeto (padrão Cucumber
> Spring). Repeti-la em todas as classes é desnecessário e, com `classes` divergentes, cria mais
> de um contexto.

---

## 3. Escopos de bean

| Anotação | Escopo | Vida útil | Uso típico |
|---|---|---|---|
| `@ScenarioScope` | `cucumber-glue` | um por **cenário** | `Page`, `WebDriver`, `AppiumDriver`, `RequestSpecification`, `World` |
| `@ThreadScope` | `thread` (`SimpleThreadScope`) | um por **thread** | `Browser`, `BrowserContext` (reuso em execução paralela) |
| `@SingletonScope` | singleton | toda a execução | `ObjectMapper`, `Clock`, `Resources`, `TextService`, `DateMaker` |
| `@PrototypeScope` | prototype | nova instância a cada injeção | `Logger` (injetado pelo `InjectionPoint`) |

Atalhos de componente: `@ScenarioComponent` (= `@Lazy` + `@TestComponent` + `@ScenarioScope`),
`@ThreadComponent`, `@SingletonComponent`.

**Classe de steps do projeto deve ser `@ScenarioComponent`** (ou pelo menos um bean com escopo de
cenário) quando guarda estado entre steps. Estado compartilhado entre classes de steps vai no
`World`, nunca em campo `static`.

---

## 4. Serviços do `framework-common`

### `World` — contexto do cenário (`@ScenarioComponent`)

```java
public <T> Optional<T> getOptional(String key);
public <T> T get(String key);
public <T> World put(String key, T value);
public Map<String, Object> getAll();
public World clear();
```

Use para passar dados entre steps de classes diferentes:

```java
world.put("contaCriada", conta);
var conta = world.<Conta>get("contaCriada");
```

### `Resources` (impl. `ClassPathResources`, singleton)

```java
String asString(String path);
List<String> asLines(String path);
<T> T as(String path, Class<T> clazz);   // desserializa JSON com Jackson
byte[] asBytes(String path);
```

### `TextService` (singleton)

```java
String toWordCharsOnly(String input);          // remove não-ASCII
String normalize(String input);                // troca acentos por equivalente ASCII
UUID randomUUID(); String randomUUIDAsString();
String toFilename(String anyString, String fileExtension);        // com UUID
String toFilenameWithoutUUID(String anyString, String fileExtension);
String addUUIDToFilename(String fileName);
```

Use `toFilename(...)` para nomear evidências (é o que os serviços do framework usam).

### `DateMaker` (singleton)

Formatos `BR_FORMAT` (`dd/MM/yyyy`), `US_FORMAT` (`MM/dd/yyyy`), `ISO_FORMAT` (`yyyy/MM/dd`) e
`makeDate("D+1")` / `"D-30"` (**`@Deprecated`** — prefira `java.time` direto com o `Clock` injetado).

### `HookOrder` — ordem canônica dos hooks

```java
BEFORE_SCENARIO_BEFORE_STORAGE_STATE_SAVE   = -10005;
BEFORE_SCENARIO_WHEN_STORAGE_STATE_IS_SAVED = -10004;
BEFORE_SCENARIO_AFTER_STORAGE_STATE_IS_SAVED= -10003;
BEFORE_SCENARIO                             = -10002;
AFTER_SCENARIO_WHEN_BROWSER_CONTEXT_CLOSES  =  10001;
AFTER_SCENARIO                              =  10002;
IMMEDIATELY_AFTER_SCENARIO                  =  10003;
```

Hook do projeto que precisa rodar **antes** do fechamento do browser/driver usa
`@After(order = HookOrder.IMMEDIATELY_AFTER_SCENARIO)`. Nunca use número cru.

---

## 5. Glue e `cucumber.properties`

Padrão herdado de `framework-common/src/main/resources/cucumber.properties`:

```properties
cucumber.glue=com.fiserv
cucumber.features=classpath:com.fiserv
cucumber.filter.tags=not @ignore
```

Consequências práticas:

- O glue carregado é **`com.fiserv`**. Step definitions fora desse pacote raiz **não são
  descobertas** — causa nº 1 de `UndefinedStepException`.
- As features são lidas do **classpath**, em `src/test/resources/com/fiserv/...`, e não de uma
  pasta `features/` solta, salvo se o projeto sobrescrever `cucumber.features`.
- `@ignore` é filtrado por padrão.
- O projeto pode sobrescrever qualquer chave no seu próprio
  `src/test/resources/cucumber.properties`; **leia esse arquivo antes de concluir qualquer coisa
  sobre glue/paths**.

Plugin de relatório disponível via `framework-parent-cucumber`: `me.jvt.cucumber:reporting-plugin`.
Runner padrão: **TestNG** (`cucumber-testng` + surefire com `surefire-testng`).

---

## 6. Importação de steps entre módulos (`@ImportStepDefinition`)

Mecanismo próprio, por **processador de anotações em tempo de compilação**. É o que torna os
steps do framework visíveis para o Cucumber do projeto.

### Anotações (em `com.fiserv.qabrazil.libs.stepsprocessor`)

| Anotação | Onde | Para quê |
|---|---|---|
| `@ImportStepDefinition(value, includeMethods, excludeMethods)` | **`package-info.java`** do projeto (repetível) | importa uma classe de steps/hooks de outro módulo |
| `@CopyableStepDef(of = Given.class, cucumberExpr = "...")` | método da classe de origem | marca o método como step copiável |
| `@CopyableHook(of = After.class, cucumberExpr = "", order = 0)` | método da classe de origem | marca o método como hook copiável |
| `@CopyableParameterType(of = ParameterType.class, regex = "...")` | método da classe de origem | marca um parameter type copiável |

### Como funciona

`src/test/java/<pacote do projeto>/package-info.java`:

```java
@ImportStepDefinition(DefaultRestAssuredExprSteps.class)
package com.fiserv.meuprojeto.steps;

import com.fiserv.automation.framework.restassured.expr.DefaultRestAssuredExprSteps;
import com.fiserv.qabrazil.libs.stepsprocessor.ImportStepDefinition;
```

O `StepsProcessor` gera, **no mesmo pacote**, a classe:

```java
@Generated("com.fiserv.qabrazil.libs.stepsprocessor.StepsProcessor")
public class ImportedSteps_DefaultRestAssuredExprSteps extends DefaultRestAssuredExprSteps {
    @Override
    @Given("base uri {string}")
    public void baseUri(String arg0) throws Throwable { super.baseUri(arg0); }
    // ... um override por método copiável, com a anotação Cucumber real
}
```

Filtros opcionais: `includeMethods = {"baseUri", "submit"}` (whitelist) e `excludeMethods = {...}`
(blacklist).

### Pontos que quebram na prática

- **`@CopyableStepDef`/`@CopyableHook` não são anotações do Cucumber.** Herdar a classe de origem
  (ex.: `extends AppiumHook`) **não** registra nada — só o `@ImportStepDefinition` registra.
  Exceção: classes que usam `@After`/`@Before` **nativos** (caso do `PlaywrightHook`), onde herdar
  basta.
- O processador só roda com `framework-parent-cucumber` como parent (ele declara
  `imported-steps-processor` em `annotationProcessorPaths` e o `build-helper-maven-plugin`
  adicionando `target/generated-test-sources/test-annotations` ao source path).
- Depois de criar/alterar o `package-info.java`, é preciso **recompilar** (`mvn test-compile`)
  para a classe gerada existir.
- O `package-info.java` precisa estar **dentro do glue** (`com.fiserv...`).

| Classe do framework | Como ativar no projeto |
|---|---|
| `DefaultRestAssuredExprSteps` | `@ImportStepDefinition` no `package-info.java` |
| `AppiumHook` (`@CopyableHook`) | `@ImportStepDefinition` no `package-info.java` |
| `PlaywrightHook` (`@After` nativo) | `public class MeusHooks extends PlaywrightHook {}` |

---

## 7. Layout esperado de um projeto consumidor

```
pom.xml                       -> parent: framework-parent-cucumber; deps: framework-<stack>
src/test/java/com/fiserv/<projeto>/
    runner/        RunCucumberTest (TestNG)
    steps/         *Steps.java  (@ScenarioComponent)  + package-info.java (@ImportStepDefinition)
    pages/         *Page.java   (extends BasePage)          [web]
    screens/       *Screen.java (extends BaseScreen)        [mobile]
    hooks/         *Hooks.java  (extends PlaywrightHook)    [web]
    support/       serviços, builders, clients do projeto
src/test/resources/
    com/fiserv/<projeto>/**/*.feature
    application.yml            -> configuração do framework (framework.*)
    cucumber.properties        -> só se precisar sobrescrever o padrão
    payload/*.json             -> payloads de request
    schema/*.json              -> JSON Schemas
```

---

## 8. Configuração (`src/test/resources/application.yml`)

Prefixos reais lidos pelo framework:

```yaml
framework:
  logging:
    enableExecutionTracing: false     # LoggingAspect: loga duração de métodos com.fiserv.*
  playwright: { ... }                 # ver skill fiserv-web-automation
  selenium:   { ... }                 # ver skill fiserv-web-automation
  appium:     { ... }                 # ver skill fiserv-mobile-automation
  mfa:
    baseUri: https://...
    username: ...
    password: ...
    channelClientId: ...
    institutionCode: ...
    serviceContract: ...
    datasource: { url: ..., username: ..., password: ..., driverClassName: ... }
```

Regras:

- **Segredo não vai em arquivo versionado.** Use `${VAR_AMBIENTE}` / `-Dchave=valor`. Valores de
  propriedade são resolvidos por `Environment.resolvePlaceholders`.
- Chaves de negócio do projeto (URLs, usuários de teste) ficam fora do namespace `framework.*` e
  podem ser lidas nos steps de API com `${...}` (ver skill de API) ou via `@Value`/`Environment`.
- `SpringApplication` do framework exclui `DataSourceAutoConfiguration` e
  `SqlInitializationAutoConfiguration` — um projeto que precisa de banco configura o `DataSource`
  explicitamente (ou usa `framework-database` + configuração própria).

---

## 9. Dados e integrações auxiliares

### CSV (`framework-csv`, `com.fiserv.qabrazil.CsvService`)

Sem Spring: instancie (`new CsvService()`) ou exponha como bean do projeto.

```java
List<Map<String,String>> linhas = csvService.read(path, HEADERS, CSVRecord::toMap, ";");
csvService.appendSingleRow(path, ";", 1, "Alice", "alice@email.com");
csvService.overwriteWithMultipleRows(path, HEADERS, ";", linhas);
csvService.ensureFileWithHeaders(path, HEADERS, ";");
```

Interfaces funcionais: `CsvRowMapper<T>` (leitura) e `CsvRecordWritter<T>` (escrita).

> Massa de dados que varia por execução → CSV. Massa fixa de um cenário → `Examples:` do
> `Scenario Outline`. Payload de request → arquivo em `payload/`.

### MFA (`libs/mfa`, `com.fiserv.qabrazil.libs.mfa.Mfa`)

```java
Optional<String> getMfaToken();                     // usa framework.mfa.*
Optional<String> getMfaToken(MfaDetails details);
Optional<String> getMfaToken(URI baseUri, String username, String password,
                             String channelClientId, String serviceContract, String institutionCode);
```

Bean auto-configurado (`MfaAutoConfiguration`), com cache por username. Em step de API o token
pode ser injetado via bean do projeto e usado na tag `header "Authorization" = "#{@...}"`.

### Banco (`framework-database`)

Só agrega dependências (`spring-boot-starter-data-jpa`, `hibernate-core`, `ojdbc8`, lombok, JAXB).
Repositórios, entidades e `DataSource` são do projeto.

---

## 10. Logging e evidências

- `logback.xml` do framework: root `ERROR`; `com.fiserv`, `io.restassured`, `io.cucumber` em `INFO`.
- `LoggingAspect` mede duração de métodos `com.fiserv.*` (fora de `com.fiserv.automation.framework.*`)
  quando `framework.logging.enableExecutionTracing=true`.
- Evidência sempre via `scenario.attach(bytes, mimeType, nomeDoArquivo)` — **o nome do arquivo é
  obrigatório** para os plugins de report/qTest.
- Playwright e Appium já anexam evidência automaticamente (ver skills das stacks). Não duplique.

---

## 11. Troubleshooting de wiring

| Sintoma | Causa provável | Correção |
|---|---|---|
| `UndefinedStepException` / step em amarelo | classe de steps fora de `com.fiserv`, ou `@ImportStepDefinition` ausente/não compilado | mover para o glue; criar `package-info.java`; `mvn test-compile` |
| Steps do framework não existem no projeto | faltou `@ImportStepDefinition(DefaultRestAssuredExprSteps.class)` | adicionar no `package-info.java` do pacote de steps |
| `ImportedSteps_*` não é gerada | parent errado (sem `framework-parent-cucumber`) ou processor desligado | corrigir o parent / `annotationProcessorPaths` |
| `DuplicateStepDefinitionException` | mesmo step importado em dois pacotes, ou step do projeto repetindo o do framework | manter um único `@ImportStepDefinition`; usar `excludeMethods` |
| `NoSuchBeanDefinitionException: Page/WebDriver/AppiumDriver` | falta a configuração da stack no `@SpringBootTest(classes = ...)` | incluir `PlaywrightConfiguration`/`WebDriverConfiguration`/`AppiumConfiguration` + `CommonConfiguration` |
| Bean de cenário vazando entre cenários | componente singleton guardando estado | anotar com `@ScenarioComponent` ou mover o estado para o `World` |
| Feature não encontrada | `.feature` fora de `src/test/resources/com/fiserv/...` | mover, ou sobrescrever `cucumber.features` |
| Cenário "sumiu" da execução | `@ignore` + `cucumber.filter.tags=not @ignore` | remover a tag ou ajustar o filtro |
| Dois contextos Spring subindo | anotações de bootstrap divergentes em classes de glue | manter uma única classe com a anotação |
| Hook do projeto roda depois do browser fechar | ordem errada | `@After(order = HookOrder.IMMEDIATELY_AFTER_SCENARIO)` |

---

## 12. Checklist de implementação

- [ ] Stack identificada e configuração correspondente no `@SpringBootTest`/meta-anotação
- [ ] Classe de steps dentro do glue (`com.fiserv...`) e anotada como `@ScenarioComponent` quando tem estado
- [ ] `package-info.java` com `@ImportStepDefinition` quando usa steps/hooks copiáveis do framework
- [ ] Nenhum step novo criado onde já existe equivalente (framework ou projeto)
- [ ] Estado entre classes de steps via `World`, nunca `static`
- [ ] Recursos lidos via `Resources`/classpath, não caminho absoluto
- [ ] Evidência anexada com nome de arquivo, sem duplicar o que o hook do framework já anexa
- [ ] Segredos e URLs por `application.yml` + variável de ambiente, nunca hardcoded
- [ ] Hooks do projeto usando constantes de `HookOrder`
