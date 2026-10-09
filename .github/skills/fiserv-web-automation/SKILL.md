---
name: "fiserv-web-automation"
description: "Referência autoritativa da automação web no automation-framework: framework-playwright (beans Playwright/Browser/BrowserContext/Page por escopo, BasePage, PlaywrightHook com screenshot/vídeo/storage state, ScreenshotHelper, PdfHelper, VisibleMatcher, propriedades framework.playwright.cli-options/launch-options/context-options) e framework-selenium (bean WebDriver Chrome, @CucumberWebDriverTests, framework.selenium.args/implicitlyWaitTimeout). Cobre como escrever step definitions, page objects e hooks de projeto, injeção de Page/WebDriver, evidências, execução paralela e erros comuns. NÃO existem steps prontos de UI — use ao implementar ou revisar cenários e código de automação web neste framework."
---

# Automação Web (`framework-playwright` / `framework-selenium`)

Infraestrutura, glue e escopos: `.github/skills/fiserv-automation-core/SKILL.md`.

> **Não existem step definitions de UI no framework.** Os dois módulos entregam beans, page object
> base, hooks e evidências. Todo step de UI é escrito no projeto, em linguagem de negócio.

---

## 1. Escolha do módulo

| Critério | `framework-playwright` | `framework-selenium` |
|---|---|---|
| Objeto de automação | `Page` (Playwright) | `WebDriver` (Selenium) |
| Browsers | chromium/chrome, firefox, webkit | **apenas Chrome** |
| Evidência automática | screenshot, vídeo, storage state (hooks prontos) | nenhuma — por conta do projeto |
| PDF | `PdfHelper` | não |
| Configuração | `framework.playwright.*` (cli/launch/context) | `framework.selenium.args` + `implicitlyWaitTimeout` |
| Bootstrap | `@SpringBootTest(classes = {PlaywrightConfiguration.class, CommonConfiguration.class})` | `@CucumberWebDriverTests` |

**Padrão para projeto novo: Playwright.** Selenium só em projeto legado ou exigência específica.

---

## 2. Playwright

### 2.1 Beans e escopos

| Bean | Escopo | Observação |
|---|---|---|
| `Playwright` | thread | criado com `Playwright.CreateOptions` das `cli-options` |
| `BrowserType` | thread | `browserTypeChrome` / `browserTypeFirefox` / `browserTypeWebkit`, selecionados por `framework.playwright.browserType` |
| `Browser` | thread | `launch(LaunchOptions)` |
| `BrowserContext` | thread | aplica viewport, vídeo e storage state |
| `Page` | **cenário** | `browserContext.newPage()` |
| `APIRequest` / `APIRequestContext` | — | chamadas HTTP pelo próprio Playwright |

Injeção no step/page do projeto:

```java
@SpringBootTest(classes = {PlaywrightConfiguration.class, CommonConfiguration.class})
public class LoginSteps {

    @Autowired
    private Page page;
}
```

> `Page` é por cenário; `Browser`/`BrowserContext` são por thread (reuso em execução paralela).
> Nunca guarde `Page` em campo `static` nem em bean singleton.

### 2.2 `BasePage`

```java
public abstract class BasePage {
    protected Page page;
    public BasePage(Page page) { this.page = page; }

    protected void waitUntilVisible(Locator locator);   // AssertionError se não ficar visível
    protected void click(Locator locator);              // espera visível + click
    protected void fill(Locator locator, String text);  // espera visível + fill
    protected String getText(Locator locator);
    protected Locator getLocatorByText(String selector, String text);
}
```

Os métodos são `protected`: são usados **dentro** do page object, não pelo step.

```java
public class LoginPage extends BasePage {

    private final Locator email;
    private final Locator senha;
    private final Locator entrar;

    public LoginPage(Page page) {
        super(page);
        this.email  = page.getByLabel("E-mail");
        this.senha  = page.getByLabel("Senha");
        this.entrar = page.getByRole(AriaRole.BUTTON, new Page.GetByRoleOptions().setName("Entrar"));
    }

    public void acessar(String url) { page.navigate(url); }

    public void autenticar(String usuario, String password) {
        fill(email, usuario);
        fill(senha, password);
        click(entrar);
    }
}
```

Prefira locators semânticos (`getByRole`, `getByLabel`, `getByTestId`) a seletores CSS/XPath
frágeis. Seletor literal nunca aparece no `.feature`.

### 2.3 Hooks e evidências

`PlaywrightHook` é abstrata e usa `@After` **nativo** do Cucumber — basta herdar:

```java
package com.fiserv.<projeto>.hooks;

public class PlaywrightHooks extends PlaywrightHook {}
```

O que a herança já entrega (`order` de `HookOrder`):

| Hook | Ordem | Ação | Flag |
|---|---|---|---|
| `handleScreenshotEmbedToScenario` | `IMMEDIATELY_AFTER_SCENARIO` | screenshot anexado ao cenário | `context-options.useScreenshot` |
| `handleVideoEmbedToScenario` | `IMMEDIATELY_AFTER_SCENARIO` | vídeo `video/mp4` ao fechar o contexto | `context-options.useRecordVideo` |
| `handleStorageStateSaving` | `IMMEDIATELY_AFTER_SCENARIO` | salva cookies/estado em arquivo | `context-options.useStorageState` |
| `closeBrowserContext` | `AFTER_SCENARIO` | fecha o `BrowserContext` | — |

Hook próprio que precise do browser vivo: `@After(order = HookOrder.IMMEDIATELY_AFTER_SCENARIO)`.

Evidência manual (`ScreenshotHelper`, bean do framework):

```java
byte[] png = screenshotHelper.takeLocatorScreenshot(locator, "target/screenshots", "botao-entrar.png");
scenario.attach(png, "image/png", "botao-entrar.png");
```

Métodos disponíveis: `takePageScreenshot([ScreenshotOptions,] [dir, file])`,
`takeLocatorScreenshot(Locator[, ScreenshotOptions][, dir, file])`, `saveScreenshot(bytes, dir, file)`.
`PdfHelper`: `readPdfFromPage(...)`, `downloadPdfFromPage(...)`.
`VisibleMatcher.visible()` é um matcher Hamcrest para `Locator`.

> Com `useScreenshot=true` o screenshot final já é anexado. Não anexe o mesmo print de novo.

### 2.4 Propriedades (`application.yml`)

```yaml
framework:
  playwright:
    browserType: chrome            # chrome | firefox | webkit
    cli-options:
      useLocalPlaywrightInstallation: false
      localPlaywrightInstallationPath:
      useCustomDriverTempDir: false
      customDriverTempDirPath:
      useCustomNodeJs: false
      customNodeJsPath:
      useSeleniumRemoteUrl: false
      seleniumRemoteUrl:
      skipBrowserDownload: false
    launch-options:
      headless: true               # padrão true
      timeout: 30000               # ms
      slowMo: 0
      args: []
      channel:
      downloadsPath:
      tracesDir:
      chromiumSandbox: false
      proxy: { server: , bypass: , username: , password: }
    context-options:
      useScreenshot: false
      useRecordVideo: false
      useStorageState: false
      tempPdfDirectory: ./target/playwright/temp/pdf
      tempPngDirectory: ./target/playwright/temp/png
      viewport: { width: 1920, height: 1080 }
      video:    { width: 1280, height: 720 }
```

URLs da aplicação **não** pertencem a `framework.*`: declare chaves do projeto
(ex.: `app.base-url`) e leia com `@Value`/`Environment`.

---

## 3. Selenium

### 3.1 Bean e bootstrap

```java
@CucumberWebDriverTests          // = @SpringBootTest(classes = {WebDriverConfiguration.class, CommonConfiguration.class})
public class LoginSteps {

    @Autowired
    private WebDriver driver;
}
```

`WebDriverConfiguration#chromeDriver()` é `@Lazy @Bean @ScenarioScope`: cria `ChromeDriver` com
`framework.selenium.args` e `implicitlyWait(framework.selenium.implicitlyWaitTimeout)`.

```yaml
framework:
  selenium:
    args: ["--headless=new", "--no-sandbox", "--window-size=1920,1080"]
    implicitlyWaitTimeout: 10      # segundos
```

### 3.2 O que o projeto precisa prover

- Page objects próprios (não há `BasePage` no módulo Selenium).
- Esperas explícitas (`WebDriverWait`) — o implicit wait não cobre asserção de estado.
- Hook de evidência e de `driver.quit()`:

```java
@After(order = HookOrder.IMMEDIATELY_AFTER_SCENARIO)
public void evidencia(Scenario scenario) {
    byte[] png = ((TakesScreenshot) driver).getScreenshotAs(OutputType.BYTES);
    scenario.attach(png, "image/png", textService.toFilename(scenario.getName(), "png"));
}
```

---

## 4. Escrevendo o step de UI

Regras:

- A frase descreve **intenção de negócio**; seletor, URL e espera ficam no page object.
- Um step = uma ação do usuário ou uma verificação.
- `Given` prepara estado, `When` age, `Then` verifica (asserção **só** no `Then`).
- Estado entre classes de steps vai no `World`, nunca em `static`.
- Page object instanciado no step (`new LoginPage(page)`) ou exposto como `@ScenarioComponent`.

```gherkin
#language: pt
Funcionalidade: Login

  Cenário: Usuário autentica com credenciais válidas
    Dado que o usuário está na página de login
    Quando ele autentica com o usuário "##usuario##" e a senha "##senha##"
    Então ele deve visualizar a página inicial
```

```java
@ScenarioComponent
@SpringBootTest(classes = {PlaywrightConfiguration.class, CommonConfiguration.class})
public class LoginSteps {

    private final Page page;
    private final Environment env;
    private LoginPage loginPage;

    public LoginSteps(Page page, Environment env) { this.page = page; this.env = env; }

    @Dado("que o usuário está na página de login")
    public void acessaLogin() {
        loginPage = new LoginPage(page);
        loginPage.acessar(env.getProperty("app.base-url") + "/login");
    }

    @Quando("ele autentica com o usuário {string} e a senha {string}")
    public void autentica(String usuario, String senha) {
        loginPage.autenticar(usuario, senha);
    }

    @Entao("ele deve visualizar a página inicial")
    public void validaHome() {
        assertThat(page.getByRole(AriaRole.HEADING, new Page.GetByRoleOptions().setName("Início")))
                .isVisible();
    }
}
```

---

## 5. Erros comuns

| Sintoma | Causa | Correção |
|---|---|---|
| `NoSuchBeanDefinitionException: Page` | faltou `PlaywrightConfiguration` no `@SpringBootTest(classes=...)` | incluir a configuração + `CommonConfiguration` |
| `NoSuchBeanDefinitionException: WebDriver` | faltou `@CucumberWebDriverTests` | anotar a classe de glue |
| Browser abre em branco / não acha elemento | navegação antes do carregamento, locator frágil | usar `waitUntilVisible` / locators semânticos |
| `Elemento não ficou visível dentro do tempo esperado` | timeout do Playwright | revisar locator; ajustar `launch-options.timeout`; verificar pré-condição do cenário |
| Screenshot/vídeo não aparece no relatório | flag desligada ou classe de hook não existe no glue | ligar `context-options.use*` e criar `class X extends PlaywrightHook` |
| `Target page, context or browser has been closed` | hook do projeto rodando após `closeBrowserContext` | usar `order = HookOrder.IMMEDIATELY_AFTER_SCENARIO` |
| Estado vazando entre cenários | bean singleton guardando `Page`/dados | `@ScenarioComponent` + `World` |
| Execução paralela instável | `Page` compartilhada ou `static` | respeitar os escopos (`Page` por cenário) |
| Browser não baixa / não inicia em CI | instalação do Playwright ausente | `cli-options.useLocalPlaywrightInstallation` / `skipBrowserDownload` conforme o ambiente |
| Chrome headless em CI falha | faltam args | `framework.selenium.args` ou `launch-options.args` com `--no-sandbox` |

---

## 6. Checklist

- [ ] Módulo correto (Playwright por padrão) e bootstrap Spring declarado
- [ ] `Page`/`WebDriver` injetados, nunca instanciados manualmente
- [ ] Page objects com locators semânticos; nenhum seletor no `.feature`
- [ ] `PlaywrightHooks extends PlaywrightHook` criado (Playwright) ou hook de evidência/quit (Selenium)
- [ ] Flags de evidência coerentes com o que o cenário precisa, sem duplicar anexos
- [ ] URL base e credenciais vindas de propriedade/ambiente
- [ ] Hooks do projeto com `HookOrder`
- [ ] Asserções apenas nos steps de `Then`
