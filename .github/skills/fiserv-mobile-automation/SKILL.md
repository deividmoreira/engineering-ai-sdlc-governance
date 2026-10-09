---
name: "fiserv-mobile-automation"
description: "Referência autoritativa da automação mobile no automation-framework (framework-appium): bean AppiumDriver (Android/iOS) por cenário, capabilities e propriedades framework.appium.driver/automator/saucelabs, BaseScreen (isView, click, setText, getText, scroll*, waitDisappear, clearField), @FindBy vs @FlutterFindBy + PageFactoryFlutter, DriverContextManager (NATIVE_APP/FLUTTER), AppiumHook via @ImportStepDefinition, evidências em PDF via AppiumScenarioService.takeScreenshot, SauceLabs e erros comuns. NÃO existem steps prontos de mobile — use ao implementar ou revisar cenários Gherkin e código de automação mobile neste framework."
---

# Automação Mobile (`framework-appium`)

Infraestrutura, glue e escopos: `.github/skills/fiserv-automation-core/SKILL.md`.

> **Não existem step definitions de mobile no framework.** O módulo entrega driver, screen base,
> hooks, suporte a Flutter e evidências em PDF. Todo step é escrito no projeto.

---

## 1. Ativação no projeto

```java
@SpringBootTest(classes = {AppiumConfiguration.class, CommonConfiguration.class})
public class LoginScreenSteps { ... }
```

`AppiumConfiguration` é registrada por auto-configuration
(`org.springframework.boot.autoconfigure.AutoConfiguration.imports`).

### Hooks: exigem `@ImportStepDefinition`

`AppiumHook` usa `@CopyableHook` (não é anotação do Cucumber). **Herdar não basta**:

```java
@ImportStepDefinition(AppiumHook.class)
package com.fiserv.<projeto>.hooks;

import com.fiserv.automation.framework.appium.configuration.hooks.AppiumHook;
import com.fiserv.qabrazil.libs.stepsprocessor.ImportStepDefinition;
```

O que os hooks importados fazem:

| Hook | Ordem | Ação |
|---|---|---|
| `handleScreenshotEmbedToScenario` | `IMMEDIATELY_AFTER_SCENARIO` | screenshot final anexado ao cenário |
| `closeDriver` | `AFTER_SCENARIO` | anexa link do vídeo SauceLabs, gera/anexa o PDF de evidências e fecha o driver |

---

## 2. Driver

`AppiumConfiguration#appiumDriver(...)` é `@Bean @ScenarioScope`:

- `platformName = Android` → `AndroidDriver`; caso contrário → `IOSDriver`;
- `implicitlyWait(framework.appium.driver.implicitlyTimeout)`;
- URL de destino: servidor local (`appiumLocalInstallation`/`appiumServerUrl`) ou SauceLabs quando
  `framework.appium.saucelabs.enabled=true`.

```java
@Autowired
private AppiumDriver driver;
```

Um driver por cenário. Não guarde em `static` nem em bean singleton.

---

## 3. Propriedades (`application.yml`)

```yaml
framework:
  appium:
    driver:
      appiumServerUrl: 127.0.0.1
      implicitlyTimeout: PT30S            # java.time.Duration
      appiumLocalInstallation: ${APPIUMJS}
    automator:
      platformName: Android               # Android | iOS        (capability obrigatória)
      platformVersion: "15"
      deviceName: Google Pixel 9
      automationName: UiAutomator2        # UiAutomator2 | XCUITest | Flutter
      appPath: /caminho/app.apk           # appium:app
      appPackage: com.exemplo.app
      appWaitActivity: .MainActivity
      udId:
      bundleId:                           # iOS
      noReset:
      fullReset:
      autoGrantPermissions:
      autoAcceptAlerts:
      newCommandTimeout:
      resetKeyboard:
      unicodeKeyboard:
      ensureWebViewHasPages: true
      nativeWebScreenshot: false
      generatePdf: true                   # evidência em PDF ao final do cenário
      screenRecord: false
      bidi: false
      eventTimings: false
      defaultTimeSlice: PT5S              # timeout padrão das esperas do BaseScreen
    saucelabs:
      enabled: false
      url: https://ondemand.us-west-1.saucelabs.com:443/wd/hub
      username: ${SAUCELABS_USER}
      accessKey: ${SAUCELABS_ACCESSKEY}
      build:
      name:
      deviceOrientation: PORTRAIT
      appiumVersion: latest
```

Use **perfis** para separar plataformas: `application-android.yml` / `application-ios.yml`,
ativados com `-Dspring.profiles.active=android`. Credenciais sempre por variável de ambiente.

---

## 4. `BaseScreen` — page object de mobile

```java
public abstract class BaseScreen {
    protected final AppiumDriver driver;
    protected final DriverContextManager context;
    protected Duration timeSlice;                 // default: framework.appium.automator.defaultTimeSlice

    protected BaseScreen(AppiumDriver driver, DriverContextManager context);

    public abstract boolean isView();             // obrigatório: identifica a tela

    public    boolean isView(WebElement element);
    public    boolean isView(WebElement element, boolean hasException);
    protected boolean isView(WebElement element, String expectedText);
    protected boolean isView(WebElement element, String expectedText, boolean hasException);

    protected void   click(WebElement element);
    protected String getText(WebElement element);
    protected String getTextField(WebElement element);
    protected void   setText(String text, WebElement textField);
    protected void   clearField(WebElement fieldElement);
    protected void   waitDisappear(WebElement element, Duration duration);
    protected void   scrollMoveTo(WebElement source, WebElement target);
    protected void   scrollMoveToHorizontal(WebElement source, WebElement target);

    public void scrollToElement(WebElement element);
    public void scrollToElement(WebElement element, int maxAttempts);
    public void scrollToElement(WebElement element, boolean up);
    public void scrollToElement(WebElement element, boolean up, int maxAttempts);
    public void scrollToElement(WebElement element, double start, double end, int maxAttempts);
    public void scrollToElement(WebElement element, double start, double end, boolean up, int maxAttempts);
    public void scrollElementToMiddleOfScreen(WebElement element);
    public void scroll(boolean up);
    public void scroll(double startY, double endY, boolean up);

    protected boolean isFlutterAutomation();
    protected boolean isFlutterElement(WebElement element);
    public static void wait(int seconds);         // evitar: use as esperas da classe
}
```

O construtor já chama `PageFactory.initElements(new AppiumFieldDecorator(driver), this)` e, em
automação Flutter, `PageFactoryFlutter.initElements(driver, this)`.

> `BaseScreen` usa `@Autowired`/`@Value`/`@PostConstruct` internamente: a tela do projeto **precisa
> ser um bean Spring** (`@ScenarioComponent`), senão `timeSlice` e as propriedades não são
> inicializadas.

```java
@ScenarioComponent
public class LoginScreen extends BaseScreen {

    @AndroidFindBy(accessibility = "campo-usuario")
    private WebElement usuario;

    @AndroidFindBy(accessibility = "campo-senha")
    private WebElement senha;

    @AndroidFindBy(accessibility = "botao-entrar")
    private WebElement entrar;

    public LoginScreen(AppiumDriver driver, DriverContextManager context) {
        super(driver, context);
    }

    @Override
    public boolean isView() { return isView(entrar); }

    public void autenticar(String user, String pass) {
        setText(user, usuario);
        setText(pass, senha);
        click(entrar);
    }
}
```

---

## 5. Flutter

| Recurso | Uso |
|---|---|
| `@FlutterFindBy` | campos: `key`, `type`, `toolTip`, `text`, `semanticsLabel`, `semanticsLabelPattern` |
| `PageFactoryFlutter.initElements(driver, pageObject)` | inicialização (já feita pelo `BaseScreen`) |
| `DriverContextManager` | `toFlutter()`, `toNative()`, `set(String)` |
| `DriverContext` | enum `NATIVE_APP`, `FLUTTER` (`.value()`) |

Ative com `framework.appium.automator.automationName` terminando em `Flutter`. Screenshot exige
contexto nativo — o `AppiumScenarioService` já faz `toNative()` antes de capturar.

```java
@FlutterFindBy(key = "botao_continuar")
private WebElement continuar;
```

Elementos nativos e Flutter podem coexistir na mesma tela; alterne o contexto antes de interagir.

---

## 6. Evidências

`AppiumScenarioService` (bean):

```java
void takeScreenshot(String name);
void takeScreenshot(String name, Object... args);   // name aceita String.format
```

Cada chamada acumula um screenshot; no fim do cenário o `closeDriver` gera **um PDF** com todos e
anexa (`application/pdf`). Controlado por `framework.appium.automator.generatePdf`.

```java
@Quando("ele confirma a transferência")
public void confirma() {
    transferenciaScreen.confirmar();
    appiumScenarioService.takeScreenshot("comprovante-%s", id);
}
```

Com `saucelabs.enabled=true`, o link do vídeo da sessão é anexado ao cenário automaticamente.

> Não chame `driver.quit()` no projeto: o hook `closeDriver` faz isso depois de gerar a evidência.

---

## 7. Escrevendo o step de mobile

- Frase em linguagem de negócio; `@AndroidFindBy`/`@iOSXCUITFindBy`/`@FlutterFindBy` ficam na tela.
- Screens injetadas como `@ScenarioComponent`; estado compartilhado no `World`.
- Asserção só no `Then`, normalmente via `isView(...)` ou `getText(...)`.
- Evite `wait(int)`; prefira `isView`, `waitDisappear` e `scrollToElement`.

```gherkin
#language: pt
Funcionalidade: Login no app

  Cenário: Usuário autentica com credenciais válidas
    Dado que o aplicativo está na tela de login
    Quando ele autentica com o usuário "##usuario##" e a senha "##senha##"
    Então ele deve visualizar a tela inicial
```

---

## 8. Erros comuns

| Sintoma | Causa | Correção |
|---|---|---|
| Hooks do Appium não rodam | falta `@ImportStepDefinition(AppiumHook.class)` | criar `package-info.java` e `mvn test-compile` |
| `NoSuchBeanDefinitionException: AppiumDriver` | `AppiumConfiguration` fora do `@SpringBootTest(classes=...)` | incluir a configuração + `CommonConfiguration` |
| `timeSlice` nulo / NPE no `BaseScreen` | tela instanciada com `new` fora do Spring | anotar a tela com `@ScenarioComponent` e injetá-la |
| `SessionNotCreatedException` | capabilities incompletas (`platformName`, `appPath`, `deviceName`, `platformVersion`, `automationName`) | completar `framework.appium.automator.*` |
| Driver não conecta | servidor Appium fora do ar / URL errada | conferir `driver.appiumServerUrl` e `appiumLocalInstallation` |
| `NoSuchElementException` em app Flutter | contexto errado ou `@FindBy` em elemento Flutter | `context.toFlutter()` e `@FlutterFindBy` |
| Screenshot em branco no Flutter | captura em contexto Flutter | usar `AppiumScenarioService.takeScreenshot` (já faz `toNative()`) |
| PDF de evidência não aparece | `generatePdf=false` ou nenhum `takeScreenshot` chamado | ligar a flag e capturar nos pontos relevantes |
| Elemento fora da tela | falta rolagem | `scrollToElement(...)` / `scrollElementToMiddleOfScreen(...)` |
| Execução SauceLabs usando device local | `saucelabs.enabled=false` | ligar a flag e preencher `username`/`accessKey` |
| Teste intermitente por `wait(int)` | espera fixa | trocar por `isView`/`waitDisappear`/`scrollToElement` |

---

## 9. Checklist

- [ ] `@SpringBootTest(classes = {AppiumConfiguration.class, CommonConfiguration.class})` em uma classe de glue
- [ ] `@ImportStepDefinition(AppiumHook.class)` no `package-info.java` dos hooks
- [ ] Capabilities obrigatórias preenchidas no perfil da plataforma
- [ ] Telas estendendo `BaseScreen`, anotadas `@ScenarioComponent`, com `isView()` implementado
- [ ] `@FlutterFindBy` + troca de contexto quando a automação é Flutter
- [ ] Evidências por `appiumScenarioService.takeScreenshot(...)`, sem `driver.quit()` manual
- [ ] Sem `wait(int)` fixo; esperas pelos métodos do `BaseScreen`
- [ ] Credenciais de SauceLabs e dados sensíveis por variável de ambiente
