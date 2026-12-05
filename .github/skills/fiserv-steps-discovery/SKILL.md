---
name: "fiserv-steps-discovery"
description: "Procedimento determinístico para descobrir e catalogar os step definitions, hooks, page objects, parameter types e serviços JÁ EXISTENTES em um projeto de automação Cucumber (Java/Kotlin) antes de implementar qualquer cenário: estratégias de busca por import, pacote, anotação e glue configurado; montagem do catálogo local; regras de precedência projeto > framework; fidelidade da expressão Cucumber (placeholders, regex, DataTable, DocString, idioma); e como propor um step novo quando não existe equivalente. Use SEMPRE antes de escrever steps Gherkin ou código de step definition, e ao investigar 'esse step já existe?', step duplicado ou undefined."
---

# Descoberta de steps do projeto

Objetivo: **nunca inventar step** e **nunca duplicar** o que já existe. Antes de escrever
qualquer linha de Gherkin ou de Java, monte o *catálogo local* do projeto alvo.

---

## 1. Ordem de execução

### Passo 1 — Descobrir o glue efetivo (define o que pode ser usado)

Steps fora do glue carregado **não existem** para o Cucumber. Leia, nesta ordem:

1. `src/test/resources/cucumber.properties` do projeto (`cucumber.glue`, `cucumber.features`,
   `cucumber.filter.tags`);
2. `@CucumberOptions(glue = ...)` / `@ConfigurationParameter(key = GLUE_PROPERTY_NAME, ...)` na
   classe runner;
3. `junit-platform.properties`;
4. se nada sobrescrever: vale o padrão do framework —
   `cucumber.glue=com.fiserv`, `cucumber.features=classpath:com.fiserv`,
   `cucumber.filter.tags=not @ignore`.

### Passo 2 — Varrer o código

Diretórios: `src/test/java/**`, `src/main/java/**` (e `src/test/kotlin/**`,
`src/main/kotlin/**` quando existirem).

| # | Estratégia | O que procurar |
|---|---|---|
| 1 | **Por import** | `io.cucumber.java.en` (`@Given/@When/@Then/@And/@But`), `io.cucumber.java.pt` (`@Dado/@Quando/@Entao/@E/@Mas`), `io.cucumber.java.*`, `cucumber.api.java` (legado) |
| 2 | **Por anotação (regex)** | `@(Given\|When\|Then\|And\|But\|Dado\|Quando\|Entao\|Então\|E\|Mas)\s*\(` |
| 3 | **Por convenção de pacote/nome** | `**/steps/**`, `**/stepdefinitions/**`, `**/stepdefs/**`, `**/glue/**`, `**/definitions/**`; arquivos `*Steps.java`, `*StepDefs.java`, `*StepDefinitions.java` |
| 4 | **Steps importados do framework** | `package-info.java` com `@ImportStepDefinition(...)` → os steps da classe importada **também estão disponíveis** (ver `fiserv-automation-core`) |
| 5 | **Hooks e parameter types** | `@Before`, `@After`, `@BeforeStep`, `@AfterStep`, `@ParameterType`, `@DataTableType`, `@DefaultParameterTransformer`, `@CopyableHook`, `@CopyableParameterType` |
| 6 | **Infra reutilizável** | classes que estendem `BasePage` (web), `BaseScreen` (mobile), `PlaywrightHook`; serviços/clients do projeto; uso do `World` |
| 7 | **Uso real nas features** | grep nos `.feature` do projeto para ver qual step é efetivamente usado e com qual grafia |

> Em projeto grande, prefira buscas por regex de anotação e por convenção de pacote à leitura
> arquivo a arquivo; se o agente tiver subagente de exploração disponível, delegue a varredura e
> peça de volta apenas o catálogo consolidado.

### Passo 3 — Consolidar o catálogo

```
🔎 Glue configurado: com.fiserv (padrão do framework-common)
🔎 Fontes varridas: src/test/java/**, src/main/java/**

| Expressão do step                             | Tipo  | Classe             | Pacote                             | Parâmetros      |
|-----------------------------------------------|-------|--------------------|------------------------------------|-----------------|
| aplicar o filtro {string} no calendario atual | @And  | GenericSystemSteps | com.fiserv.qa.canais.steps.general | string          |
| base uri {string}                             | @Given| ImportedSteps_...  | com.fiserv.<projeto>.steps         | string (framework)|
```

Também registre:

```
🔎 Hooks: MeusHooks extends PlaywrightHook (screenshot/vídeo automáticos)
🔎 Page objects: LoginPage, HomePage (extends BasePage)
🔎 Parameter types: {cpf} -> CpfParameterTypes
🔎 Serviços: AuthService#getToken(), MassaService#novoCliente()
```

Se não houver nenhum step próprio, **declare explicitamente**:
`Nenhum step definition próprio encontrado — usando somente os steps do framework`.

---

## 2. Precedência na escolha do step

1. **Step do projeto** que expressa exatamente a intenção → **use-o**, com a expressão literal.
2. Não existe no projeto, mas existe no **framework** (`DefaultRestAssuredExprSteps`, via
   `@ImportStepDefinition`) → use o do framework.
3. Existe algo **parecido** mas não equivalente → não force. Avalie reutilizar com outros
   parâmetros; se não couber, trate como lacuna.
4. Não existe em nenhum dos dois → **NÃO invente step**. Registre em "Steps faltantes" e proponha
   a assinatura, pedindo confirmação antes de criar.

Regras de desempate:

- Entre dois steps parecidos, vence o que já é **usado nas features** do projeto.
- Entre step genérico do framework e step de negócio do projeto para a mesma intenção, vence o
  **do projeto** (carrega regra de negócio e evidência).
- Step marcado `@Deprecated` ou comentado como legado só deve ser usado se não houver substituto.

---

## 3. Fidelidade da expressão

Copie a expressão **exatamente** como está na anotação, trocando só os placeholders:

| Placeholder | No Gherkin |
|---|---|
| `{string}` | valor entre **aspas duplas** |
| `{int}`, `{long}`, `{double}`, `{float}`, `{bigdecimal}` | número **sem** aspas |
| `{word}` | palavra sem aspas e sem espaço |
| `{}` (anônimo) | valor conforme o tipo do parâmetro do método |
| `{nome}` customizado | respeitar o `@ParameterType` correspondente |

Outros cuidados:

- Cucumber Expressions com **opcional** `texto(s)` e **alternativa** `a/o` precisam ser respeitadas.
- Step definido por **regex** (`@Given("^...$")`): derive uma frase que case com o padrão e
  documente a derivação no mapeamento.
- **Idioma**: respeite o da feature (`#language: pt` → `Dado/Quando/Então/E`) e a palavra-chave
  correta. A palavra-chave do Gherkin (`Given`/`When`/`Then`/`And`) **não** precisa bater com a
  anotação Java — o Cucumber casa só o texto —, mas a leitura do cenário deve fazer sentido.
- Steps com **`DataTable`** ou **`DocString`**: inclua a tabela/docstring no formato que o método
  espera (número e nome de colunas, `List<Map<String,String>>` vs `List<List<String>>`).
- `Scenario Outline`: todo placeholder `<coluna>` precisa existir no bloco `Examples:`.

---

## 4. Propondo um step novo (lacuna)

Só proponha depois de confirmar que não existe equivalente. O formato:

```
🧩 Steps faltantes:
- Intenção: "validar que o extrato exibe o saldo consolidado"
  Expressão sugerida: @Then("o extrato deve exibir o saldo consolidado {string}")
  Classe sugerida:    ExtratoSteps (com.fiserv.<projeto>.steps.extrato)
  Infra disponível:   Page (bean @ScenarioScope), ExtratoPage extends BasePage
  Motivo:             nenhum step existente cobre essa asserção
```

Diretrizes para a assinatura proposta:

- Expressão em **linguagem de negócio**, no idioma da feature, sem detalhe técnico (sem seletor
  CSS, sem endpoint, sem nome de campo de API).
- Parâmetro onde o valor varia entre cenários; literal onde é fixo.
- Classe no pacote de steps do domínio, dentro do glue, `@ScenarioComponent` se guardar estado.
- Um step = uma intenção. Se a frase tem "e", provavelmente são dois steps.
- Asserção dentro do step do `Then`, nunca em `Given`/`When`.

---

## 5. Erros comuns detectados pela descoberta

| Sintoma | Causa | Correção |
|---|---|---|
| Step aparece no código mas fica `UNDEFINED` | classe fora do glue (`cucumber.glue`) | mover para o pacote do glue |
| Step do framework não existe no projeto | falta `@ImportStepDefinition` no `package-info.java` | criar e recompilar (`mvn test-compile`) |
| `DuplicateStepDefinition` | mesma expressão em duas classes / import repetido em dois pacotes | remover a duplicata ou usar `excludeMethods` |
| Step casa com o texto errado | expressão regex ampla demais | restringir a regex ou usar Cucumber Expression |
| `AMBIGUOUS` | duas expressões casam com a mesma frase | tornar uma delas mais específica |
| Step "existe" mas falha ao converter parâmetro | `{string}` usado sem aspas, ou `{int}` com aspas | corrigir o Gherkin conforme a tabela de placeholders |

---

## 6. Checklist da descoberta

- [ ] Glue efetivo identificado (cucumber.properties do projeto / runner / padrão do framework)
- [ ] Varredura por import, anotação, convenção de pacote e `package-info.java` concluída
- [ ] Catálogo consolidado com expressão literal, tipo, classe e pacote
- [ ] Hooks, parameter types, page objects/screens e serviços do projeto mapeados
- [ ] Uso real nas features conferido em caso de ambiguidade
- [ ] Precedência aplicada: projeto → framework → lacuna
- [ ] Lacunas listadas com assinatura proposta, sem criar sem aprovação
