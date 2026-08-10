---
name: "zephyr-qtest-tag-reference"
description: "Referência autoritativa e autocontida das regras das tags Gherkin do Zephyr (@Zephyr:*) e do qTest (@qTest:*) — sintaxe, obrigatoriedade, nível (Feature/Scenario), codificação, regras de validação e mensagens de erro. Use ao migrar tags legadas do Zephyr em arquivos .feature para tags do qTest, ou ao explicar o que uma tag @Zephyr/@qTest faz. Este arquivo NÃO depende de nenhum outro arquivo deste ou de qualquer outro repositório — trate-o como a fonte única da verdade."
---

# Referência de Tags Gherkin do Zephyr & qTest

Este documento é uma base de conhecimento autônoma e autocontida sobre as regras das tags Gherkin
do Zephyr e do qTest. Deve ser utilizável **sem acesso a nenhum outro arquivo** — tudo que é
necessário está aqui.


## Regras globais (ambos os sistemas)

- Guardrail operacional desta skill: usar este conteúdo apenas para orientar migração e edição de tags em arquivos `.feature`; não executar comandos de terminal/prompt/CLI (ex.: `mvn`, `gradle`, `npm`, `qtest-cli`, `zephyr-cli`, `validate-testcase`).
- As tags diferenciam maiúsculas/minúsculas e seguem o padrão `@Prefixo:Chave=Valor` (um único `=`, sem espaços ao redor).
- **Regra de ouro de codificação:** em qualquer *valor* de tag, cada espaço em branco deve ser substituído por `_` (underscore). Exemplo obrigatório: `APM0007377 | VIRTUALIZACAO DE SERVICOS` -> `APM0007377_|_VIRTUALIZACAO_DE_SERVICOS`. Exemplo adicional: `@qTest:Automated=Yes_-_Full` → valor `Yes - Full`.
  Isso **não** se aplica aos nomes das tags, a `ProjectKey`, `TestCaseKey`, nem às chaves de issues do Jira.
- A CLI do qTest valida explicitamente que os valores de tag não contenham espaços em branco crus (erro: *"Tag invalida...
  Valores @qTest nao podem conter espacos em branco; use '_' para representar espacos."*). A CLI do Zephyr
  não impõe isso de forma tão rígida, mas a mesma convenção é usada na prática em todos os casos.
- `#language: en` deve permanecer como a primeira linha do arquivo `.feature` para ambas as CLIs.
- Ambas as CLIs suportam **herança** de tags: tags declaradas no nível de `Feature` se aplicam a todo `Scenario`
  do arquivo, a menos que um `Scenario` redeclare a mesma tag com um valor diferente (override).
  - CLI do qTest: a extração de cenários sempre roda com `inheritTags=true` (ver
    `GherkinReaderService.extractScenariosFromGherkinFile`), então tags `@qTest:*` no nível de Feature são
    herdadas por todo Scenario — por isso tags como `@qTest:Priority` são comumente colocadas uma vez
    no nível de Feature em vez de repetidas em cada Scenario.
  - CLI do Zephyr: `Status`, `Priority`, `CustomFields` herdam de Feature → Rule → Scenario (com override);
    `IssueLinks` é **cumulativo** (união dos valores de Feature + Rule + Scenario, não um override).
    `ProjectKey` e `Folder` só fazem sentido no nível de Feature.

## Tags do Zephyr (legado)

| Tag | Nível | Obrigatória | Descrição |
|---|---|---|---|
| `@Zephyr:ProjectKey=LBT` | Feature | Sim (exatamente 1) | Chave do projeto (string) no Zephyr. Regex usada pela CLI: `Zephyr:ProjectKey=(?<projectKey>[\w/]+)`. |
| `@Zephyr:Folder=/Sistema/Capacidade/Func` | Feature | Sim (exatamente 1) | Caminho da pasta no Zephyr; deve começar com `/`; `_` vira espaço; o **último segmento do caminho deve corresponder ao nome da Feature** (sem diferenciar maiúsculas/minúsculas, ignorando `_`↔espaço). Regex: `Zephyr:Folder=/(?<folders>[\w/\-]+)`. |
| `@Zephyr:Status=Approved` | Feature/Scenario/Rule (herdado, sobrescrevível) | Sim | Status do caso de teste; validado contra a lista de status configurados no projeto Zephyr (obtida em tempo real via API do Zephyr). |
| `@Zephyr:Priority=High` | Feature/Scenario/Rule (herdado, sobrescrevível) | Sim | Prioridade do caso de teste; validada contra os valores de prioridade configurados no projeto. |
| `@Zephyr:CustomFields=Chave1=v1;Chave2=v2` | Feature/Scenario/Rule (herdado, sobrescrevível) | Não | Campos customizados: pares `chave=valor` separados por `;`; múltiplos valores para uma mesma chave separados por `,`; `_` vira espaço. Nomes/tipos de campo são validados contra a configuração de campos customizados do projeto Zephyr. Tipos suportados: `SINGLE_CHOICE_SELECT_LIST`, `MULTI_CHOICE_SELECT_LIST` (separado por vírgula, cada valor validado), `CHECKBOX` (`true`/`false`), `DATE` (`yyyy-MM-dd'T'HH:mm:ss.SSS'Z'`), `NUMBER`, `DECIMAL`, `SINGLE_LINE_TEXT`/`MULTI_LINE_TEXT`. `USER_LIST` **não é suportado**. Quando a chave `Automation=<valor>` existir, ela pode ser derivada para tags qTest específicas na migração. |
| `@Zephyr:IssueLinks=LBT-1,LBT-2` | Scenario/Rule/Feature (cumulativo) | Não | Issues do Jira vinculadas, separadas por vírgula; cada uma deve existir no Jira. Os valores de Feature/Rule/Scenario são mesclados (união), não sobrescritos. |
| `@TestCaseKey=LBT-T1745` | Scenario | Gerenciado automaticamente | Chave de idempotência adicionada automaticamente pelo `create-testcase`. **Nunca** editar manualmente. Deve ser único entre todos os cenários do conjunto de entrada; duplicatas geram erro de validação. Sem validação de formato além da unicidade. |

## Tags do qTest (novo)

| Tag | Nível | Obrigatória | Descrição |
|---|---|---|---|
| `@qTest:ProjectKey=321` | Feature (herdado) | Sim | ID **numérico** do projeto no qTest (não é uma string como o ProjectKey do Zephyr). Deve poder ser convertido para um número válido. |
| `@qTest:ProjectLabel=LBBCT` | Feature (herdado) | Sim | Rótulo textual do projeto no qTest. Nesta migração, substitui o `@Zephyr:ProjectKey`. |
| `@qTest:Modules=/A2/Playwright/Comprar_itens` | Feature (herdado) | Sim | Caminho do módulo na árvore de Design do qTest. Nesta migração, substitui o `@Zephyr:Folder`; o valor do caminho é preservado. |
| `@qTest:Description=Texto` | Feature/Scenario (herdado) | Não | Descrição do caso de teste. Se ausente, a CLI a gera automaticamente a partir dos passos BDD (para `Scenario Outline`, o outline completo + tabela de `Examples` é preservado). Se presente, o valor da tag é usado e os passos BDD são anexados abaixo dele. Sem equivalente no Zephyr. |
| `@qTest:Application=APM0007377_|_VIRTUALIZACAO_DE_SERVICOS_|_Virtualizacao` | Feature/Scenario (herdado) | **Sim (nesta migração)** | Campo customizado "Application". Nesta migração, o valor deve ser perguntado ao usuário (número do APM) e aplicado preferencialmente no nível de `Feature` para herança. Na pergunta ao usuário, aceite valor com espaços (ex.: `APM0007377 | VIRTUALIZACAO DE SERVICOS | Virtualizacao`); a normalização (` ` -> `_`) é responsabilidade do agent. Se o usuário não tiver APM, a migração deve ser interrompida até validação com o QA Lead da squad. |
| `@qTest:Automated=Yes_-_Partial` | Feature/Scenario (herdado) | Não | Campo customizado "Automated" (status de automação), ex.: `Yes_-_Full`, `Yes_-_Partial`, `No`, `Undefined`. Sem equivalente no Zephyr. |
| `@qTest:Automation_Candidate=Yes_-_In_Release` | Feature/Scenario (herdado) | Não | Campo customizado "Automation Candidate", ex.: `Yes_-_In_Release`, `No_-_Not_Automatable`. Sem equivalente no Zephyr. |
| `@qTest:Automation_Tool=BRA_Framework-API` | Feature/Scenario (herdado) | Não | Campo customizado "Automation Tool" (ex.: `Karate`, `Selenium`, `Playwright`, `BRA Framework-API`). Sem equivalente no Zephyr. |
| `@qTest:Priority=Medium` | Feature/Scenario (herdado) | **Sim** | Campo customizado "Priority"; equivalente conceitual ao `@Zephyr:Priority`; continua obrigatório — a validação falha sem ele em todo cenário (após a herança ser aplicada). Valores válidos no qTest: `Low`, `Medium`, `High`, `Urgent`, `Critical`, `Undecided`. |
| `@UserTestCaseID=LBT-T1745` | Scenario | Não | Identificador funcional do caso legado para rastreabilidade na migração. Quando existir `@TestCaseKey` legado no Zephyr, remover a tag legada e criar `@UserTestCaseID` com o mesmo valor no Scenario. |
| `@TestCaseKey=1493` | Scenario | Não | Chave de idempotência para atualizações no qTest quando aplicável ao fluxo da CLI. Não usar para copiar o valor legado Zephyr no formato `PROJ-T123`; nesse caso use `@UserTestCaseID`. |

**Regra de codificação comum:** espaços em valores de tag são escritos com `_` em ambas as ferramentas (ex.: `Muito_Alta`).

## Tabela de migração (Zephyr → qTest)

| Zephyr | qTest | Observações |
|---|---|---|
| `@Zephyr:ProjectKey=LBT` | `@qTest:ProjectLabel=LBT` | Nesta migração, o valor textual do projeto é preservado e o prefixo muda para `@qTest:ProjectLabel`. |
| `@Zephyr:Folder=/A/B` | `@qTest:Modules=/A/B` | Apenas o prefixo da tag muda; o valor do caminho é preservado. |
| `@Zephyr:Status=X` | removida | A tag `@qTest:Status` não existe mais no qTest; remova a tag `@Zephyr:Status` sem criar equivalente. |
| `@Zephyr:Priority=X` | `@qTest:Priority=X` | O valor final deve ser normalizado para um valor válido do qTest: `Low`, `Medium`, `High`, `Urgent`, `Critical`, `Undecided`. Se o valor Zephyr não estiver exatamente nessa lista, use o valor mais condizente. |
| `@Zephyr:CustomFields=...` | derivada / parcialmente removida | Se contiver `Automation=<valor>`, derive `@qTest:Automated` e `@qTest:Automation_Candidate` conforme a tabela abaixo; os demais pares sem regra continuam sem mapeamento direto. |
| `@Zephyr:IssueLinks=...` | removida | Não há mapeamento direto nesta migração; descarte a tag. |
| `@TestCaseKey=LBT-T1745` (Zephyr) | `@UserTestCaseID=LBT-T1745` | Remova `@TestCaseKey` legado e crie `@UserTestCaseID` no mesmo Scenario com o valor idêntico. |
| (sem origem) | `@qTest:Application=<APM_informado>` | Tag exclusiva do qTest e **obrigatória nesta migração**; sempre perguntar ao usuário (número do APM), aceitando entrada com espaços (ex.: `APM0007377 | VIRTUALIZACAO DE SERVICOS | Virtualizacao`), e adicionar no nível de `Feature` para herança após normalização automática pelo agent. |
| (sem origem) | `@qTest:Automated=Undefined` | Default obrigatório nesta migração quando não houver derivação por `Automation=<valor>` no Zephyr. |
| (sem origem) | `@qTest:Automation_Candidate=Yes_-_In_Release` | Default obrigatório nesta migração quando não houver derivação por `Automation=<valor>` no Zephyr. |
| (sem origem) | `@qTest:Automation_Tool=BRA_Framework-API|BRA_Framework-Web|BRA_Framework-Mobile` | Se ausente, perguntar ao usuário se o projeto é api/web/mobile e aplicar o valor correspondente. |

### Derivação de `Automation` a partir de `@Zephyr:CustomFields`

| Automation no Zephyr | `@qTest:Automated` | `@qTest:Automation_Candidate` |
|---|---|---|
| `Pending` | `Yes_-_Partial` | `Yes_-_In_Release` |
| `Fuzzing` | `Yes_-_Partial` | `Yes_-_In_Release` |
| `Automated` | `Yes_-_Full` | `Yes_-_In_Release` |
| `Non-Automatable` | `No` | `No_-_Not_Automatable` |
| `Undefined` | `Undefined` | `No_-_Not_Automatable` |

Se o valor de `Automation` for diferente dos itens acima, não invente um novo valor: aplique os defaults `@qTest:Automated=Undefined` e `@qTest:Automation_Candidate=Yes_-_In_Release`.

### Normalização de prioridade (Zephyr -> qTest)

- Regra: `@qTest:Priority` deve terminar sempre em um destes valores: `Low`, `Medium`, `High`, `Urgent`, `Critical`, `Undecided`.
- Se `@Zephyr:Priority` já vier com um desses valores (ignorando maiúsculas/minúsculas), preserve o equivalente canônico com a capitalização acima.
- Se vier fora da lista, escolha o valor mais condizente semanticamente. Exemplos práticos:
  - `Muito_Alta`, `Very_High`, `P1`, `Blocker` -> `Critical`
  - `Alta`, `High` -> `High`
  - `Media`, `Média`, `Normal`, `P3` -> `Medium`
  - `Baixa`, `Low`, `P4` -> `Low`
  - `Urgente`, `Urgent`, `P2` -> `Urgent`
  - `Nao_Definida`, `Não_Definida`, `Undefined`, `N/A` -> `Undecided`

## Comportamento de validação relevante ao migrar

- A tag `@qTest:Status` não existe mais no qTest; na migração, remova a tag `@Zephyr:Status` sem criar um equivalente.
- A CLI do Zephyr valida os valores de `Status`/`Priority`/`CustomFields` contra a lista ao vivo configurada
  no projeto Zephyr (via API); ela pode rejeitar valores que "parecem corretos" mas não estão na lista
  configurada daquele projeto. Ao migrar, não assuma que um valor do Zephyr é automaticamente válido no qTest.
- A migração deste projeto substitui `@Zephyr:ProjectKey` por `@qTest:ProjectLabel` e `@Zephyr:Folder` por `@qTest:Modules`.
- Para `@qTest:Priority`, os únicos valores aceitos são `Low`, `Medium`, `High`, `Urgent`, `Critical`, `Undecided`; normalize valores Zephyr fora desse conjunto para o equivalente mais condizente.
- Regra obrigatória desta migração: sempre perguntar ao usuário e incluir `@qTest:Application=<APM_informado>` em toda feature migrada (preferencialmente no nível de `Feature`, usando herança para os cenários), aceitando entrada com espaços e aplicando a normalização automaticamente no agent.
- Regra obrigatória desta migração: sempre perguntar ao usuário e incluir `@qTest:ProjectKey=<id_numerico_informado>` no nível de `Feature`.
- Regra de codificação obrigatória (regra de ouro): quando o valor de qualquer tag tiver espaços, substitua cada espaço por `_` (incluindo espaços ao redor de `|`, que viram `_|_`).
- Regra obrigatória desta migração: na ausência de derivação por `Automation=<valor>`, usar `@qTest:Automated=Undefined` e `@qTest:Automation_Candidate=Yes_-_In_Release`.
- Regra obrigatória desta migração: quando `@qTest:Automation_Tool` estiver ausente, perguntar api/web/mobile e preencher `BRA_Framework-API`, `BRA_Framework-Web` ou `BRA_Framework-Mobile`.
- Tags do Zephyr sem equivalência direta (`@Zephyr:Status`, `@Zephyr:IssueLinks`) são removidas do arquivo migrado. `@Zephyr:CustomFields` só gera efeito quando contém `Automation=<valor>` com mapeamento conhecido.
- A CLI do qTest rejeita valores legados de `@TestCaseKey` no formato `PROJETO-T123` — não copie esses valores
  para `@TestCaseKey`; em vez disso, migre para `@UserTestCaseID` no mesmo Scenario (ver tabela de migração acima).

## Exemplos completos

### Zephyr (antes)
```gherkin
#language: en
@Zephyr:ProjectKey=PAY
@Zephyr:Folder=/Payments/Credit_Card
@Zephyr:Status=Approved
@Zephyr:Priority=High
Feature: Credit Card

  @TestCaseKey=PAY-T5001
  Scenario: Process valid credit card
    Given a valid Visa credit card
    When the user submits the payment
    Then the payment is processed successfully
```

### qTest (depois da migração)
```gherkin
#language: en
@qTest:ProjectLabel=PAY
@qTest:Modules=/Payments/Credit_Card
@qTest:ProjectKey=321
@qTest:Application=APM0007377_|_VIRTUALIZACAO_DE_SERVICOS_|_Virtualizacao
@qTest:Priority=High
Feature: Credit Card

  @UserTestCaseID=PAY-T5001
  Scenario: Process valid credit card
    Given a valid Visa credit card
    When the user submits the payment
    Then the payment is processed successfully
```
