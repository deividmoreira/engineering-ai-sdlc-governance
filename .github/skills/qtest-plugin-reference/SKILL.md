---
name: "qtest-plugin-reference"
description: "Referência autoritativa e autocontida do qtest-cucumber-plugin (com.fiserv.qabrazil:qtest-cucumber-plugin) — instalação, registro no cucumber.properties, arquivo qtest-cucumber-plugin.properties, tags @qtest:ProjectKey/@TestCaseKey/@qtest:Folder, flags de upload, evidências, negociação de status por projeto, Scenario Outline (Parameters, data sets, placeholders [~nome]), modos localPlaceholders/requireParameters/linkParametersToTestRuns, regras que bloqueiam o envio e diagnóstico de erros do runtime. Use ao configurar o plugin em um projeto de teste, montar o .properties, escolher a receita de execução, ou diagnosticar erro/log do plugin (401, 404, 400 Read Only test-run, Parameters have not been assigned values, repositório com pendências, cenário ignorado)."
---

# Referência do `qtest-cucumber-plugin`

Fonte única da verdade para **configurar e diagnosticar** o plugin Cucumber que envia
resultados ao qTest Manager. Se outro documento divergir, este arquivo prevalece.

> **Escopo.** Esta skill cobre a **execução** (runtime do Cucumber: Test Runs, Test Logs,
> evidências, data sets). A criação/estruturação de test cases a partir de `.feature` é da
> `qtest-tag-reference` (qtest-cli). As duas usam **tags diferentes** — ver §2.

Identificação:

- Artefato: `com.fiserv.qabrazil:qtest-cucumber-plugin`
- Classe do plugin: `com.fiserv.automation.framework.qtest.plugins.QTestPlugin`
- Arquivo de configuração: `src/test/resources/qtest-cucumber-plugin.properties`
- Código-fonte no monorepo: `cucumber-plugins/qtest-cucumber-plugin`

---

## 1. O que o plugin faz

Escuta os eventos do Cucumber e, em `TestRunFinished`:

1. Verifica se está habilitado (`uploadResultsToQTest` / `uploadAttachmentsToQTest` /
   `uploadAttachmentsToOneDrive` / `localPlaceholders`).
2. Verifica o estado do repositório Git (nada pendente em `features/`, nada sem push).
3. Coleta os cenários com `@qtest:ProjectKey` **e** `@TestCaseKey`.
4. Para cada cenário, chama a API do qTest Manager v3:

```
GET  /api/v3/projects/{projectId}/test-cases/{PID}              -> id interno do Test Case
GET  /api/v3/projects/{projectId}/settings/test-cases/fields
PUT  /api/v3/projects/{projectId}/test-cases/{testCaseId}       -> Automation=Yes + Automation Content
GET  /api/v3/projects/{projectId}/settings/test-runs/fields     -> status validos do projeto
POST /api/v3/projects/{projectId}/test-runs?parentType=test-cycle&parentId={id}
POST /api/v3/projects/{projectId}/test-runs/{runId}/auto-test-logs
POST /api/v3/projects/{projectId}/test-logs/{logId}/blob-handles -> evidencias
```

Caches por execução: Test Case buscado/marcado uma vez; Test Run reaproveitado entre cenários
com o mesmo `@TestCaseKey`; status válidos consultados uma vez por projeto.

**O plugin não cria Test Case.** Ele só atualiza o que já existe no qTest (criado pela
`qtest-cli` ou manualmente).

---

## 2. Tags lidas pelo plugin

| Tag | Obrigatória | Nível | Exemplo |
|---|---|---|---|
| `@qtest:ProjectKey=<id>` | **sim** | Feature ou Scenario | `@qtest:ProjectKey=321` |
| `@TestCaseKey=<PID>` | **sim** | Scenario | `@TestCaseKey=TC-301` |
| `@qtest:Folder=<caminho>` | não | Feature | `@qtest:Folder=/Demo/RestAssured` |

- Leitura **case-insensitive**: `@QTest:ProjectKey` = `@qtest:projectkey`.
- O valor é o que vem **depois do primeiro `=`**; evitar `=` dentro do valor.
- `@qtest:ProjectKey` é o **ID numérico** do projeto (o `321` da URL `/p/321/`), não a sigla.
- `@TestCaseKey` é o **PID** do Test Case (`TC-301`), exatamente como aparece no qTest.
  É a tag injetada pelo `qtest create-testcase`.
- `@qtest:Folder` serve **apenas** para montar a pasta das evidências no OneDrive/SharePoint
  (normalizado: minúsculas, sem acentos, máx. 120 caracteres por nível).
- Cenário sem `@qtest:ProjectKey` **ou** sem `@TestCaseKey` é **ignorado**, sem quebrar a suíte.

### Plugin × CLI — não confundir

| Assunto | `qtest-cli` (criação) | plugin (execução) |
|---|---|---|
| Projeto | `@qTest:ProjectKey=321` | `@qtest:ProjectKey=321` (a mesma tag; leitura case-insensitive) |
| Local no qTest | `@qTest:Modules=/A/B` (cria módulos) | `@qtest:Folder=/A/B` (só pasta de evidência) |
| Test case | `@UserTestCaseID` + `@Id`/`@TestCaseKey` gerados | consome `@TestCaseKey` |
| Demais `@qTest:*` (`Priority`, `Automated`…) | usadas | **ignoradas** |

Fluxo completo: `qtest validate-testcase` → `qtest create-testcase` (injeta `@TestCaseKey`) →
`mvn test -Dupload.results.qtest=true` (plugin envia o resultado).

---

## 3. Instalação

### 3.1 Dependência

```xml
<dependency>
    <groupId>com.fiserv.qabrazil</groupId>
    <artifactId>qtest-cucumber-plugin</artifactId>
</dependency>
```

### 3.2 Registro no Cucumber

Em `src/test/resources/cucumber.properties`, ao final de `cucumber.plugin`:

```properties
cucumber.plugin=pretty,html:target/cucumber-report.html,com.fiserv.automation.framework.qtest.plugins.QTestPlugin
```

> Construtor sem argumentos (`ConcurrentEventListener`): **não** passar parâmetros após o nome
> da classe (nada de `QTestPlugin:algo`).

### 3.3 `src/test/resources/qtest-cucumber-plugin.properties`

Mínimo viável:

```properties
qtestToken=${qtest.token:-${QTEST_TOKEN}}
qtestTestCycleToUploadResults=236866
uploadResultsToQTest=${upload.results.qtest:-false}
uploadAttachmentsToQTest=${upload.results.qtest.attachments:-true}
```

### 3.4 Token

`https://qtest.fiserv.one/p/{projectId}/portal/project#tab=resource` → aba **API & SDK** →
Bearer Token. Fornecer por env var `QTEST_TOKEN` ou system property `-Dqtest.token=...`.
**Nunca** commitar o token no `.properties`.

---

## 4. Arquivo de propriedades

O arquivo **precisa** se chamar `qtest-cucumber-plugin.properties` e estar no classpath de
teste. Ausente → `PropertiesFileNotFoundException` (falha a inicialização).

### 4.1 Interpolação

Todo valor aceita `${chave}` e `${chave:-padrao}`, resolvidos nesta ordem:
**system property** (`-Dchave=valor`) → **variável de ambiente** → valor padrão após `:-`.

### 4.2 Obrigatórias

| Propriedade | Regra |
|---|---|
| `qtestToken` | não pode ser vazio (`@NotBlank`) |
| `qtestTestCycleToUploadResults` e/ou `qtestTestSuiteToUploadResults` | pelo menos um preenchido quando há upload. Dispensado com `localPlaceholders=true` |

### 4.3 Catálogo completo (nome → padrão → efeito)

| Propriedade | Padrão | Efeito |
|---|---|---|
| `qtestToken` | — | Bearer token da API |
| `qtestTestCycleToUploadResults` | — | ID numérico do Test Cycle de destino |
| `qtestTestSuiteToUploadResults` | — | ID numérico do Test Suite de destino |
| `uploadResultsToQTest` | `false` | liga o envio de resultados |
| `uploadAttachmentsToQTest` | `true` | anexa evidências no Test Log; **exige `uploadResultsToQTest=true`** |
| `uploadAttachmentsToOneDrive` | `false` | cópia local + links SharePoint no comentário |
| `attachmentsPath` | `${user.home}\OneDrive - Fiserv Corp\APP Dev Acquiring Brazil - Evidence - Documents` | obrigatório se OneDrive ligado |
| `sharepointBaseUrl` | `https://fiservcorp.sharepoint.com/:i:/r/sites/APPDevAcquiringBrazil-Evidence/Shared Documents` | obrigatório se OneDrive ligado |
| `qtestHttpScheme` | `https` | conexão com o Manager |
| `qtestHttpHost` | `qtest.fiserv.one` | conexão com o Manager |
| `qtestHttpPort` | `443` | conexão com o Manager |
| `qtestStatusPass` | `pass` | 1ª tentativa de status; negociado por projeto |
| `qtestStatusFail` | `fail` | idem |
| `qtestStatusSkip` | `incomplete` | idem |
| `syncOutlineParameters` | `false` | liga o módulo Parameters / data sets |
| `requireParameters` | `false` | cria parâmetros/valores faltantes e **falha** se faltar; exige `syncOutlineParameters=true` |
| `createMissingParameters` | herda `requireParameters` ou `localPlaceholders` | cria parâmetro/valor |
| `updateTestCaseStepPlaceholders` | herda `requireParameters` ou `localPlaceholders` | reescreve o BDD para `[~Identifier]` |
| `linkParametersToTestRuns` | `false` | cria test runs parametrizados (1 por linha do `Examples:`); exige `syncOutlineParameters=true` |
| `localPlaceholders` | `false` | modo preparação; exige `syncOutlineParameters=true` |
| `parametersHttpScheme` | `https` | serviço Parameters (host/porta **diferentes** do Manager) |
| `parametersHttpHost` | `qtest-parameters.fiserv.one` | idem |
| `parametersHttpPort` | `5443` | idem |
| `dataSetNamePattern` | `{testCasePid} - {scenarioName}` | nome do data set |
| `parametersPageSize` | `100` | paginação dos endpoints `/query` |

> `{scenarioName}` é preenchido com o **nome do Test Case no qTest**, não com o nome do cenário
> do `.feature` (fallback para o nome do cenário quando o qTest não responde).

### 4.4 Test Cycle × Test Suite

A única diferença é o par `parentType`/`parentId` do `POST /test-runs`.

| Cycle | Suite | Resultado |
|---|---|---|
| preenchido | vazio | Test Runs no **Test Cycle** (padrão) |
| vazio | preenchido | Test Runs no **Test Suite** |
| preenchido | preenchido | **nos dois** — Test Runs/Logs **duplicados**, anexos enviados 2x (WARN no log) |
| vazio | vazio | erro de validação na inicialização |

Um id de suite colocado na propriedade de ciclo (ou vice-versa) causa **404/400**.

---

## 5. Receitas

### 5.1 Desenvolvimento local (nada é enviado)

```properties
uploadResultsToQTest=false
uploadAttachmentsToQTest=false
uploadAttachmentsToOneDrive=false
```

Log: `qtest-cucumber-plugin desativado. ...`

### 5.2 Envio completo (caso mais comum)

```properties
qtestToken=${qtest.token:-${QTEST_TOKEN}}
qtestTestCycleToUploadResults=236866
uploadResultsToQTest=true
uploadAttachmentsToQTest=true
```

### 5.3 Resultado no qTest, evidência no OneDrive/SharePoint

```properties
uploadResultsToQTest=true
uploadAttachmentsToQTest=false
uploadAttachmentsToOneDrive=true
attachmentsPath=${user.home}\\OneDrive - Fiserv Corp\\APP Dev Acquiring Brazil - Evidence - Documents
sharepointBaseUrl=https://fiservcorp.sharepoint.com/:i:/r/sites/APPDevAcquiringBrazil-Evidence/Shared Documents
```

### 5.4 Controlado pela pipeline

```properties
qtestTestCycleToUploadResults=${qtest.cycle:-236866}
uploadResultsToQTest=${upload.results.qtest:-false}
```

```powershell
mvn test "-Dupload.results.qtest=true" "-Dqtest.cycle=240001" "-Dqtest.token=$env:QTEST_TOKEN"
```

### 5.5 Preparar Test Case parametrizado (`localPlaceholders`)

```properties
syncOutlineParameters=true
localPlaceholders=${local.placeholders:-false}
```

```powershell
mvn test "-Dlocal.placeholders=true"
```

Faz: cria/atualiza parâmetros e data sets **e** converte o BDD dos test steps
(`<nome>` → `[~Identifier]`). Não faz: test run parametrizado, resultado, anexo, checagem de Git.
Enquanto ligado, `linkParametersToTestRuns` é **forçado para `false`**,
`createMissingParameters`/`updateTestCaseStepPlaceholders` passam a `true` por padrão e os
destinos (ciclo/suite) deixam de ser obrigatórios.

### 5.6 Execução parametrizada completa

```properties
syncOutlineParameters=true
requireParameters=true
linkParametersToTestRuns=true
uploadResultsToQTest=true
```

> Parametrizar os steps **sem** `linkParametersToTestRuns=true` e com upload ligado →
> `400 Cannot submit test-log for Read Only test-run` (§8).

### 5.7 Comandos

```powershell
mvn test                                                     # nada e enviado
$env:QTEST_TOKEN = "..."; mvn test "-Dupload.results.qtest=true"
mvn test "-Dcucumber.filter.tags=@TestCaseKey" "-Dupload.results.qtest=true"
```

---

## 6. Evidências (anexos)

O plugin coleta **todos os attachments emitidos pelo Cucumber** (`scenario.attach(...)`).

```java
@After
public void anexarEvidencia(Scenario scenario) {
    byte[] png = ((TakesScreenshot) driver).getScreenshotAs(OutputType.BYTES);
    scenario.attach(png, "image/png", "evidencia-final.png");
}
```

O **nome do arquivo** (3º argumento) é obrigatório; sem ele:
`Pulando upload de anexo no qTest para o testcase 'TC-301' porque o anexo nao possui nome de arquivo.`

| Configuração | Destino | Comentário (`note`) do Test Log |
|---|---|---|
| `uploadAttachmentsToQTest=true` | aba **Attachments** do Test Log | `Evidências anexadas diretamente no qTest (aba Attachments).` |
| `uploadAttachmentsToOneDrive=true` | disco + link SharePoint | lista de `<a href="...">arquivo.png</a>` |
| sem anexo | — | `Sem evidências nesta execução.` |

Estrutura no OneDrive/SharePoint (timestamp em **UTC**, fim do cenário):

```
{attachmentsPath}\{projectId}\{yyyy-MM-dd HH-mm-ss}\{folder}\{TestCaseKey}\{arquivo}
```

---

## 7. Status: mapeamento e negociação por projeto

| Cucumber (cenário) | Slug interno |
|---|---|
| `PASSED` | `qtestStatusPass` (`pass`) |
| `SKIPPED`, `PENDING` | `qtestStatusSkip` (`incomplete`) |
| `FAILED`, `UNKNOWN`, demais | `qtestStatusFail` (`fail`) |

Nos **steps** o mapeamento é binário: `PASSED` → `pass`, qualquer outro → `fail`.

A API `auto-test-logs` espera o **nome** do status, que muda de projeto para projeto. O plugin:

1. lê os status válidos em `GET /settings/test-runs/fields` (fallback `/settings/test-logs/fields`);
2. monta candidatos em ordem: slug configurado → label do projeto (`Incomplete Run`) → label em
   minúsculas → sinônimos do projeto (`Unexecuted`, `Blocked`, `Not Run`) → id numérico (`603`);
3. se a API responder `The mapping status is not correct, given status is: X`, tenta o próximo e
   **memoriza o que funcionou** para os demais cenários do projeto.

> **Não sobrescrever `qtestStatus*` sem necessidade.** A negociação é **por projeto**; fixar o
> valor exato de um projeto atrapalha os outros da mesma suíte. Só alterar se o log disser
> `o status 'X' nao corresponde a nenhum status do projeto NNN`.

---

## 8. Scenario Outline: Parameters, data sets e placeholders

Desligado por padrão. Liga com `syncOutlineParameters=true`. O módulo **Parameters** é um
serviço separado (`https://qtest-parameters.fiserv.one:5443`).

### 8.1 Elegibilidade do cenário

1. `Scenario Outline` com bloco `Examples:`;
2. `@qtest:ProjectKey=<id numérico>`;
3. `@TestCaseKey=<PID>`;
4. `syncOutlineParameters=true`;
5. serviço Parameters respondendo em `/version`;
6. **Test Case já existente no qTest**.

### 8.2 Quem cria o quê

| Objeto | Quem cria |
|---|---|
| Parâmetro e valores | `qtest-cli` **ou** o plugin (`requireParameters=true` / `localPlaceholders=true`) |
| Placeholder `[~Identifier]` no BDD do Test Case | o plugin (`updateTestCaseStepPlaceholders`) |
| Data set | o plugin |
| arquivo `.feature` | **ninguém** — nunca é reescrito; a conversão existe só no payload |

### 8.3 Ordem das operações

```
1. Parameters: procura / cria / adota  ->  releitura: coluna -> identifier canonico
2. BDD do Test Case: <nome> -> [~Identifier]   (so agora, com a grafia certa)
3. Data set: espelha exatamente o Examples:
4. Test Runs parametrizados (linkParametersToTestRuns=true), 1 por linha
5. Upload dos resultados NOS RUNS DO PASSO 4
```

### 8.4 Grafia: busca insensitive, resolução sensitive

A busca no módulo Parameters é case-**insensitive**, mas a resolução de `[~nome]` no Manager é
case-**sensitive**. Com o parâmetro cadastrado como `Produto`: `[~Produto]` → 200;
`[~produto]`/`[~PRODUTO]` → `404 Parameters : [...] not found.`. Por isso a conversão usa o
`identifier` devolvido pela **releitura**, nunca o nome da coluna do `.feature`. Log:

```
qTest: a coluna 'produto' do Examples esta cadastrada no qTest como 'Produto'.
       O .feature continua com <produto> (isso e esperado); o test step usara [~Produto].
```

A conversão é idempotente (steps já em `[~nome]` não geram `PUT`), só converte tokens que casam
com coluna do `Examples:` (`<p>`, `<br/>`, `< 10` ficam intactos) e reescreve cada Test Case
uma única vez.

### 8.5 `identifier` é global — `409` não é erro

O nome do parâmetro é único no serviço inteiro. Em `409 "Parameter 'cep' already exists."`:

```
POST /parameters/query  { "identifier":"cep", "exactly":true }   <- SEM project_ids (global)
GET  /parameters/{id}                                            <- le os project_ids ATUAIS
PUT  /parameters/{id}   { "project_ids": [100, 200, 321] }       <- ATUAIS + o novo
```

O `PUT` **substitui** a lista — por isso ela é relida e o projeto é **acrescentado**. Operação
aditiva e idempotente.

### 8.6 Vínculo com os Test Runs

**Estratégia 1 (preferida)** — amarra o Data Set, igual à UI:

```
POST /api/v3/projects/{projectId}/test-runs/assign-parameter-values/dataset
     ?parentId={cicloOuSuite}&parentType=test-cycle
{ "test_case": {"id": 4762020}, "dataset_id": "1158", "from_row": 1, "number_of_rows": 2 }
```

Regras: data set **Active** e com todos os parâmetros dos steps; `from_row` base **1**;
`number_of_rows` ≤ `(total - from_row) + 1` e < 100; `dataset_id` é **string**.
A amarração TC → Data Set só acontece **no ato da criação do Test Run**.

**Estratégia 2 (fallback)** — `assign-parameter-values/manually` com os valores linha a linha
(`description_parameter_values`/`expected_parameter_values` são listas **posicionais**).

O que a API **não** suporta: rota `assign-parameter-values/automatically`; fixar valores pelo
body (`value_id`, `param_id`, `data_set_id` são ignorados); `data_set`/`parameter_values` em
`POST /test-runs`. Por isso o plugin **renomeia** cada run com a linha do `Examples:`
(`"2.0# GET com CEP invalido [cep=12344]"`) — única forma de auditar o pareamento.

### 8.7 Ordem das linhas do data set

As linhas saem **na ordem do `Examples:`** do arquivo, não na ordem de execução (relevante em
execução paralela, porque `from_row`/`number_of_rows` são posicionais). Log:

```
qTest: [TC-238] os cenarios do Examples executaram fora da ordem do .feature
(ordem de execucao=[2, 0, 1]). O data set sera gravado na ordem do Examples=[0, 1, 2].
```

Data sets criados antes dessa correção continuam embaralhados: rodar de novo com
`syncOutlineParameters=true` que a reconciliação regrava na ordem certa.

### 8.8 Por que o upload reaproveita os runs do passo 4

Test Case parametrizado só aceita test log em run que **nasceu com valores**. Run criado
"vazio" pelo `POST /test-runs` é **Read Only** →
`400 Bad Request: Cannot submit test-log for Read Only test-run`.
O pareamento usa o `rowId` da linha (`astNodeIds[1]` do pickle), sem heurística por nome.
Se o pareamento falhar, o plugin volta a criar run próprio e registra o motivo.

### 8.9 Diagnóstico esperado no log

```
qTest: servico de Parameters disponivel em https://qtest-parameters.fiserv.one:5443.
qTest: Scenario Outline detectado - projeto=321, testCase=TC-1025, cenario='...', colunas=[cep], linhas=2
qTest Parameters: o parametro 'CEP' ja existia (id=3561) e foi adotado para o projeto 321.
qTest: [TC-1025] step 59412083 convertido para a notacao de parametro do qTest.
qTest: sincronizacao de data sets - 1 data set(s), 2 linha(s) gravada(s), ...
```

Nenhuma dessas linhas no log → a feature não chegou a rodar: conferir
`syncOutlineParameters` e as tags.

---

## 9. Regras que impedem o envio

| Situação | Comportamento | Suíte falha? |
|---|---|---|
| Todas as flags de upload `false` | plugin não faz nada e loga que está desativado | não |
| `features/` com alteração não commitada ou commit sem push | upload **pulado**, arquivos bloqueantes listados | não |
| Cenário sem `@qtest:ProjectKey` ou sem `@TestCaseKey` | cenário ignorado | não |
| Cenário com `@TestCaseKey` e status `UNDEFINED`/`AMBIGUOUS` | cenário **não enviado** (`NonAutomatedScenarioException`) | não |
| Test Case não encontrado (404) | warning e segue para o próximo | não |
| Erro de API em um cenário (ex.: 400) | erro logado, cenário pulado, demais continuam | não |
| Token inválido/expirado (401/403) | erro logado, **lote interrompido** | não |
| Propriedade obrigatória ausente/inválida | `InvalidPropertiesException` na inicialização | **sim** |
| `.properties` ausente | `PropertiesFileNotFoundException` | **sim** |

Regra do Git: só bloqueiam alterações dentro de `features/`
(`src/test/resources/qtest-cucumber-plugin.properties` é ignorado de propósito). A verificação
roda quando `uploadResultsToQTest=true` ou `uploadAttachmentsToOneDrive=true` — e **não** roda
em `localPlaceholders=true`.

---

## 10. Diagnóstico: mensagem → causa → correção

### 10.1 Inicialização / configuração (quebram a suíte)

| Mensagem | Causa | Correção |
|---|---|---|
| `Arquivo de propriedades nao encontrado...` | falta `src/test/resources/qtest-cucumber-plugin.properties` | criar o arquivo (nome exato, no classpath de teste) |
| `qtestToken nao deve ser nulo ou vazio...` | token não resolvido | definir `QTEST_TOKEN` ou `-Dqtest.token=...` |
| `Informe qtestTestCycleToUploadResults e/ou qtestTestSuiteToUploadResults ...` | nenhum destino configurado | preencher ao menos uma |
| `uploadResultsToQTest deve ser true quando uploadAttachmentsToQTest estiver habilitado` | combinação inválida | ligar `uploadResultsToQTest` ou desligar `uploadAttachmentsToQTest` |
| `attachmentsPath nao deve ser nulo ou vazio...` / `sharepointBaseUrl ...` | OneDrive ligado sem caminho/URL | informar as duas |
| `O caminho configurado em attachmentsPath nao existe` | biblioteca do OneDrive não sincronizada | sincronizar ou corrigir o caminho |
| `syncOutlineParameters deve ser true quando localPlaceholders estiver habilitado` | `localPlaceholders` sozinho | `syncOutlineParameters=true` ou remover `localPlaceholders` |
| `syncOutlineParameters deve ser true quando linkParametersToTestRuns estiver habilitado` | idem | `syncOutlineParameters=true` |
| `syncOutlineParameters deve ser true quando requireParameters estiver habilitado` | idem | `syncOutlineParameters=true` |

### 10.2 Execução

| Mensagem | Causa | Correção |
|---|---|---|
| `qtest-cucumber-plugin desativado.` | todas as flags `false` | ligar a flag desejada |
| `O repositorio atual possui pendencias. Arquivos bloqueantes: ...` | `features/` sujo ou sem push | commit + push |
| `Nenhum cenario automatizado com tags do qTest foi encontrado.` | faltam as tags | adicionar `@qtest:ProjectKey` e `@TestCaseKey` |
| `Cenario '...' sem automacao valida (status=UNDEFINED)` | step sem implementação / ambíguo | implementar ou desambiguar o step definition |
| `ID TC-301 nao encontrado no qtest` | PID ou projeto errado | conferir `@TestCaseKey` e `@qtest:ProjectKey` |
| `Falha de autenticacao ao enviar dados para o qTest (status 401)` | token inválido/expirado | gerar novo token na aba API & SDK |
| `qTest retornou 404 para o endpoint ...` | TC, ciclo, suite ou log inexistente | conferir PID e `qtestTestCycle...`/`qtestTestSuite...` (id de suite na propriedade de ciclo também dá 404/400) |
| `qTest: os resultados serao enviados para 2 destinos (ciclo X e suite Y)...` | as duas propriedades preenchidas | deixar só uma se a duplicação não for intencional |
| `N resultado(s) de cenario nao foram enviados ao qTest.` | resumo das falhas | ver os erros acima no log |

### 10.3 Status

| Mensagem | Ação |
|---|---|
| `qTest: status validos do projeto 284: [...]` | informativo |
| `qTest: status do projeto NNN serao enviados como {...} (alternativas por status: {...})` | informativo |
| `qTest: o projeto NNN recusou o status 'X'. Tentando novamente com 'Y'...` | normal; só conferir se `Y` é o status desejado |
| `qTest: o status 'X' nao corresponde a nenhum status do projeto NNN. Valores validos: [...]` | ajustar `qtestStatus*` para um dos valores listados |
| `qTest: nao foi possivel descobrir os status validos do projeto NNN` | conferir permissões do token; os slugs serão enviados sem tradução |
| `-> status do Cucumber: X \| status enviado ao qTest: 'Y' \| status validos ...` | comparar `Y` com a lista e ajustar o mapeamento |

### 10.4 Parâmetros e data sets

| Mensagem / erro da API | Causa | Correção |
|---|---|---|
| `sincronizacao de data sets de Scenario Outline DESATIVADA (syncOutlineParameters=false)` | flag desligada | `syncOutlineParameters=true` |
| `400 Cannot submit test-log for Read Only test-run` | steps parametrizados + upload **sem** `linkParametersToTestRuns=true` | ligar `linkParametersToTestRuns=true` (ou usar `localPlaceholders` quando não houver upload) |
| `Parameters have not been assigned values or have been deleted` | run criado sem valores (comportamento antigo) | garantir `syncOutlineParameters` + `linkParametersToTestRuns` e rodar de novo |
| `400 TestCase should have at least one parameter` | steps do Test Case não referenciam parâmetro | converter o BDD (`updateTestCaseStepPlaceholders=true` / `localPlaceholders=true`) ou editar os steps no qTest |
| `404 Parameters : [produto] not found.` | grafia divergente (resolução case-sensitive) | deixar o plugin usar o `identifier` canônico; não forçar a grafia do `.feature` |
| `409 Parameter 'cep' already exists.` | identifier é global | **não é erro**: o plugin adota e associa o projeto |
| data set embaralhado no qTest | criado antes da correção de ordenação | rodar novamente com `syncOutlineParameters=true` |

---

## 11. Perguntas frequentes

- **O plugin quebra a suíte se o qTest cair?** Não. Erros de API são logados; só problemas de
  configuração impedem a inicialização.
- **Preciso criar o Test Run manualmente?** Não — o plugin cria a cada execução no destino
  configurado.
- **Preciso marcar o Test Case como automatizado?** Não — o plugin define `Automation=Yes` e
  preenche `Automation Content` com o PID.
- **Dois cenários com o mesmo `@TestCaseKey`?** Compartilham o Test Run (cache
  `projectId|testCaseId`), cada um com seu Test Log.
- **Dá para usar sem Git?** Com `uploadResultsToQTest=true` ou
  `uploadAttachmentsToOneDrive=true`, o projeto precisa de repositório com histórico, branch
  remota e `features/` sem pendências; caso contrário o envio é pulado.
- **Como testar sem sujar o ciclo oficial?** Apontar `qtestTestCycleToUploadResults` para um
  ciclo de sandbox.
- **Onde vejo o resultado?** `Test Execution` → ciclo/suite → Test Run com o nome do cenário →
  aba `Test Log` e aba `Attachments`.

---

## 12. Testes do próprio módulo

```powershell
mvn test                       # unitarios; sem rede e sem token
$env:QTEST_TOKEN = '...'
$env:QTEST_IT    = 'true'
mvn -P integration-tests test  # bate na API real (QTestParameterizedTestRunIT)
```

Sem `QTEST_IT=true` os ITs são pulados. Alvos ajustáveis: `QTEST_IT_PROJECT`,
`QTEST_IT_TEST_CASE_PID`, `QTEST_IT_CYCLE`.

---

## 13. Checklist antes de subir resultados

- [ ] dependência no `pom.xml`
- [ ] `QTestPlugin` em `cucumber.plugin` (sem argumentos)
- [ ] `qtest-cucumber-plugin.properties` em `src/test/resources`
- [ ] `QTEST_TOKEN` ou `-Dqtest.token` definido (token fora do repositório)
- [ ] `qtestTestCycleToUploadResults` e/ou `qtestTestSuiteToUploadResults` corretos (um só, salvo duplicação intencional)
- [ ] features com `@qtest:ProjectKey`, cenários com `@TestCaseKey`
- [ ] nenhum step `UNDEFINED`/`AMBIGUOUS`
- [ ] alterações em `features/` commitadas e com push
- [ ] `uploadResultsToQTest=true` na execução
- [ ] Scenario Outline: `syncOutlineParameters=true` e, havendo steps parametrizados com upload, `linkParametersToTestRuns=true`
