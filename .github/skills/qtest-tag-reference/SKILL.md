---
name: "qtest-tag-reference"
description: "Referência autoritativa e autocontida das tags Gherkin do qTest (@qTest:*, @Id, @TestCaseKey, @UserTestCaseID, @ignore) usadas pela qtest-cli — sintaxe, nível (Feature/Scenario), obrigatoriedade, herança, codificação de valores, valores permitidos, Scenario Outline/Parameters, regras de validação e mensagens de erro com correção. Use ao criar ou revisar a estrutura de tags de arquivos .feature, validar cenários antes do create-testcase, diagnosticar erros do validate-testcase ou explicar o que uma tag qTest faz."
---

# Referência de Tags qTest para arquivos `.feature`

Fonte única da verdade para estruturar e validar `.feature` consumidos pela `qtest-cli`.
Se outro documento divergir, este arquivo prevalece.

> **Escopo.** Esta skill cobre a **criação** de test cases pela `qtest-cli`. A **execução**
> (envio de resultados, evidências e data sets pelo `qtest-cucumber-plugin`, seu
> `qtest-cucumber-plugin.properties` e os erros de runtime) está em
> `.github/skills/qtest-plugin-reference/SKILL.md`. O plugin lê apenas `@qtest:ProjectKey`,
> `@TestCaseKey` e `@qtest:Folder`; as demais `@qTest:*` são ignoradas por ele.

## 1. Estrutura mínima válida

```gherkin
#language: en
@playwright @smoke
@qTest:ProjectKey=321
@qTest:Modules=/Demo/Playwright/Comprar_itens
@qTest:Priority=Medium
@qTest:Application=APM0003375
@qTest:Automated=Yes_-_Full
@qTest:Automation_Candidate=Yes_-_In_Release
@qTest:Automation_Tool=BRA_Framework-Web
Feature: Comprar itens

  Background:
    Given que o usuario esta autenticado

  @UserTestCaseID=CMP-001
  @qTest:Priority=High
  Scenario: Comprar um item com sucesso
    When adicionar o item "Mouse" ao carrinho
    Then o carrinho deve conter 1 item
```

## 2. Catálogo de tags

| Tag | Nível | Obrigatória | Formato | Destino no qTest |
|---|---|---|---|---|
| `@qTest:ProjectKey=<n>` | **somente Feature** | **sim** | inteiro (`321`) | projeto (`projectId`) |
| `@qTest:Modules=/A/B/C` | **somente Feature** | **sim** | caminho iniciado por `/` | hierarquia de módulos (criada se não existir) |
| `@qTest:Priority=<v>` | Feature ou Scenario | **sim** (efetiva em cada Scenario) | valor da lista | campo `Priority` |
| `@qTest:Status=<v>` | Feature ou Scenario | não (se presente, não pode ser vazia) | valor da lista | campo `Status` |
| `@qTest:Description=<txt>` | Feature ou Scenario | não | texto codificado | prefixo da `description` |
| `@qTest:Application=<v>[\|<v>]` | Feature ou Scenario | não | 1+ valores separados por `\|` | campo `Application` |
| `@qTest:Automated=<v>` | Feature ou Scenario | não (recomendada) | valor da lista | campo `Automated` |
| `@qTest:Automation_Candidate=<v>` | Feature ou Scenario | não (recomendada) | valor da lista | campo `Automation Candidate` |
| `@qTest:Automation_Tool=<v>` | Feature ou Scenario | não (recomendada) | valor da lista | campo `Automation Tool` |
| `@UserTestCaseID=<v>` | **somente Scenario** | não (recomendada) | identificador único no módulo | chave de idempotência |
| `@Id=<n>` | Scenario | — | inteiro | ID interno do test case — **gerada pela CLI** |
| `@TestCaseKey=<PID>` | Scenario | — | `TC-860` | PID público — **gerada pela CLI** |
| `@ignore` | Feature ou Scenario | não | sem valor | cenário ignorado |
| `@qTest:ProjectLabel=<v>` | somente Feature | não | — | **DEPRECATED** — usar `@UserTestCaseID` |

Regras do catálogo:

- Não existem outras tags `@qTest:*`. Não inventar tags (ex.: `@qTest:Owner`, `@qTest:Release`).
- Tags fora do namespace `@qTest:*` e das estruturais acima (ex.: `@playwright`, `@smoke`,
  `@regressivo`, `@env=hml`) são **permitidas e ignoradas** pela CLI. Preservá-las sempre.
- `@qTest:ProjectKey`, `@qTest:Modules` e `@qTest:ProjectLabel` no Scenario → **erro**.
- `@UserTestCaseID` só é lida no próprio Scenario (não é herdada da Feature).
- `@Id` e `@TestCaseKey` **nunca** devem ser criadas, alteradas ou removidas manualmente.
  São injetadas pelo `create-testcase`. `@Id` precisa ser numérica e existir no qTest.
- `@TestCaseKey`/`@Id` no formato `PROJ-T123` é formato legado inválido → remover a tag e,
  se o valor for um identificador do time, movê-lo para `@UserTestCaseID`.

## 3. Herança e precedência

- Tags de Feature valem para todos os Scenarios.
- Se a mesma tag `@qTest:*` existir na Feature e no Scenario, **o Scenario prevalece**.
- Boa prática: declarar na Feature o que é comum e sobrescrever no Scenario só o que difere
  (normalmente `@qTest:Priority`, `@qTest:Description`, `@qTest:Automated`).

## 4. Codificação de valores

- **Sem espaço cru em valores.** `_` representa espaço e é decodificado pela CLI em todas
  as tags `@qTest:*` e em `@UserTestCaseID`:
  `@qTest:Modules=/Root/Comprar_itens` → módulo `Comprar itens`.
- Consequência: não há como enviar `_` literal em valores de tags.
- Erro típico: `@qTest:Modules=/Root/Comprar itens` → o `itens` vira valor quebrado.
  Já `@qTest:Automated=Yes_-_Full @playwright` é válido (o token seguinte começa com `@`).
- **Múltiplos valores:** `|` (somente em campos que aceitam múltiplos, ex.: `Application`):
  `@qTest:Application=APM0003375|PS_Commercial_Center`.
- Cada tag é independente: valores não continuam na linha seguinte.
- Comparação com os valores do projeto é **case-insensitive** e após o decode de `_`.

## 5. Valores de referência

Os valores aceitos são os `allowed_values` do campo no **projeto qTest** (validados pela API
no `validate-testcase`). Os valores abaixo são o padrão dos projetos; não usar outros sem
confirmação do usuário.

| Tag | Valores (forma da tag) |
|---|---|
| `Priority` | `Critical`, `High`, `Medium`, `Low`, `Undecided` |
| `Status` | `Draft`, `Ready`, `Approved`, `Under_Review`, `Future` |
| `Automated` | `Yes_-_Full`, `Yes_-_Partial`, `No` |
| `Automation_Candidate` | `Yes_-_In_Release`, `Yes_-_Post_Release`, `No_-_Not_Automatable` |
| `Automation_Tool` | `BRA_Framework-Web`, `BRA_Framework-API`, `BRA_Framework-Mobile`, `other` |

Mapeamento do framework para `Automation_Tool`: web → `BRA_Framework-Web`, api →
`BRA_Framework-API`, mobile → `BRA_Framework-Mobile`, outro → `other`.

Coerência recomendada entre campos:

| Situação do cenário | `Automated` | `Automation_Candidate` |
|---|---|---|
| Automatizado por completo | `Yes_-_Full` | `Yes_-_In_Release` |
| Automação parcial / em andamento | `Yes_-_Partial` | `Yes_-_In_Release` |
| Será automatizado depois | `No` | `Yes_-_Post_Release` |
| Não automatizável | `No` | `No_-_Not_Automatable` |

`Application` não tem lista fixa: usar o código APM informado pelo usuário
(ex.: `APM0003375`), com espaços convertidos em `_`.

## 6. Mapeamento Gherkin → qTest

| Gherkin | qTest |
|---|---|
| `Scenario` / `Scenario Outline` (nome) | `name` do test case (único no módulo sem `@UserTestCaseID`) |
| `Background` | `precondition` |
| steps do Scenario | `test_steps` (cenário sem steps → erro) |
| `@qTest:Description` | início da `description`, seguido dos steps BDD |
| `Scenario Outline` + `Examples` | **1** test case parametrizado; colunas viram Parameters |

Idempotência: `projectId + módulo + @UserTestCaseID` (fallback: nome exato do Scenario).
Renomear um Scenario sem `@UserTestCaseID` e sem `@Id` cria um test case novo.

## 7. Scenario Outline e Parameters

- Placeholders `<nome>` permanecem no `.feature`; a CLI converte para `[~Nome]` só no envio.
- Só vira parâmetro o placeholder que é **coluna** de `Examples`.
- Placeholder sem coluna correspondente → WARN (não é convertido).
- A resolução no qTest é **case-sensitive**: se o parâmetro já existe com outra grafia
  (ex.: `Produto`), a CLI adota a grafia existente. Preferir nomes de coluna estáveis e
  consistentes entre features.
- Valores de `Examples` são enviados como valores do parâmetro (somente aditivo).
- `<texto>` em Scenario comum não é parâmetro.

## 8. Consistência Feature × Módulo

Com `validate-testcase -c`, o nome da Feature deve ser igual (case-insensitive) ao último
segmento de `@qTest:Modules` decodificado:

- `@qTest:Modules=/Demo/Comprar_itens` ↔ `Feature: Comprar itens` ✅
- `Feature: Comprar_itens` ❌ (no nome da Feature use espaço, não `_`)

## 9. Ordem canônica (determinismo)

Bloco de Feature:
1. tags sem prefixo `@qTest` existentes (ordem original preservada)
2. `@qTest:ProjectKey`
3. `@qTest:Modules`
4. `@qTest:Priority`
5. `@qTest:Status`
6. `@qTest:Description`
7. `@qTest:Application`
8. `@qTest:Automated`
9. `@qTest:Automation_Candidate`
10. `@qTest:Automation_Tool`
11. `@ignore`

Bloco de Scenario:
1. tags sem prefixo `@qTest` existentes (ordem original preservada)
2. `@Id`
3. `@TestCaseKey`
4. `@UserTestCaseID`
5. `@qTest:Priority`
6. `@qTest:Status`
7. `@qTest:Description`
8. `@qTest:Application`
9. `@qTest:Automated`
10. `@qTest:Automation_Candidate`
11. `@qTest:Automation_Tool`
12. `@ignore`

Uma tag `@qTest:*` por linha.

## 10. Codificação de arquivo

- Primeira linha: `#language: en` (manter se existir; adicionar em arquivo novo).
- Preservar o charset original ao salvar (UTF-8 com/sem BOM, Windows-1252, ISO-8859-1).
- Editar apenas linhas de tags, salvo pedido explícito do usuário.
- Se o arquivo já tiver mojibake (`Ã§`, `Ã£`, `â€“`, `â€™`), parar e perguntar antes de salvar.

## 11. Pipeline do `validate-testcase` e erros

Ordem das verificações (a primeira falha interrompe o cenário):

| # | Verificação | Mensagem (trecho) | Correção |
|---|---|---|---|
| 1 | Espaço cru em `@qTest:*` | `Valores @qTest nao podem conter espacos em branco` | trocar espaço por `_` |
| 2 | Tag de Feature no Scenario | `nao pode ser usada a nivel de Scenario` | mover `ProjectKey`/`Modules` para a Feature |
| 3 | Priority ausente | `Falta a tag obrigatoria @qTest:Priority` | adicionar na Feature ou no Scenario |
| 3 | Priority/Status vazia | `O valor da tag '@qTest:Priority' esta vazio` | preencher valor |
| 4 | ProjectKey ausente/vazia/não numérica | `Falta a tag '@qTest:ProjectKey=...'` / `nao e um numero valido` | `@qTest:ProjectKey=<inteiro>` na Feature |
| 4 | Modules ausente/vazia | `Falta a tag '@qTest:Modules=...'` | `@qTest:Modules=/Caminho` na Feature |
| 4 | Cenário sem steps | `Nao encontrou o passo-a-passo` | adicionar steps |
| 5 | `@Id` em formato legado `PROJ-T123` | `formato legado` | remover; usar `@UserTestCaseID` se necessário |
| 6 | `@Id` não numérica | `deve ser um numero valido` | remover a tag (a CLI recria) |
| 6 | `@Id` inexistente no qTest | `nao foi encontrado no qTest Manager` | conferir ID ou remover `@Id`/`@TestCaseKey` |
| 7 | Campo inexistente no projeto | `Campo customizado nao encontrado no projeto` | remover a tag ou ajustar o projeto |
| 7 | Valor fora da lista | `Valor(es) invalido(s) para '<campo>'` | usar valor permitido do projeto |
| 7 | Múltiplos valores em campo simples | `nao aceita multiplos valores` | manter um único valor |
| 8 | Feature ≠ último módulo (`-c`) | `Feature e modulo divergentes` | alinhar nome da Feature e `Modules` |

Efeitos colaterais do `validate-testcase` (requer `QTEST_TOKEN` e rede): resolve/cria
módulos de `@qTest:Modules` e move um test case com `@Id` para o módulo declarado.

## 12. Comandos da CLI

| Comando | Uso | Opções |
|---|---|---|
| `qtest validate-testcase` | valida `.feature` | `-f` caminho, `-g` glob, `-c` compara Feature×Módulo, `-e` stacktrace, `-t` timeout |
| `qtest create-testcase` | cria/atualiza test cases e injeta `@Id`/`@TestCaseKey` | `-f`, `-g`, `-n` dir de saída, `-p` exige Parameters, `-l` placeholders offline |
| `qtest sync-parameters` | cria/atualiza Parameters de Scenario Outline | `-f`, `-g`, `-d` dry-run |
| `qtest create-module` | cria a hierarquia de módulos | `-f`, `-g` |

Ordem recomendada: `validate-testcase` → `sync-parameters` → `create-testcase`.

## 13. Checklist antes de salvar

- `#language: en` na primeira linha; charset preservado; sem mojibake introduzido.
- `@qTest:ProjectKey` (numérica) e `@qTest:Modules` (inicia com `/`) na Feature.
- `@qTest:Priority` efetiva em todos os Scenarios.
- Nenhuma `ProjectKey`/`Modules`/`ProjectLabel` em Scenario.
- Nenhuma tag `@qTest:*` fora do catálogo; nenhum valor fora das listas sem confirmação.
- Nenhum espaço cru em valores; `|` só em campos multivalor.
- `@Id`/`@TestCaseKey` intocadas; nenhuma criada manualmente.
- `@UserTestCaseID` única dentro do módulo.
- Tags sem prefixo `@qTest` preservadas e posicionadas antes das `@qTest:*`.
- Nome da Feature igual ao último segmento de `@qTest:Modules` (com espaço, não `_`).
- Scenario Outline: placeholders `<nome>` correspondem a colunas de `Examples`.
