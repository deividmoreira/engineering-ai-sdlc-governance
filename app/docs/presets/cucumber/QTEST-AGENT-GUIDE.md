# Guia de Uso — Agent "fiserv-qtest"

Este projeto possui um custom agent do GitHub Copilot Chat dedicado a auxiliar na migração de tags legadas do
**Zephyr** (`@Zephyr:*`) para o novo formato de tags do **qTest** (`@qTest:*`) em arquivos `.feature` (Gherkin),
fazendo a alteração diretamente no arquivo original.

Arquivo do agent: [`.github/agents/fiserv-qtest.agent.md`](.github/agents/fiserv-qtest.agent.md)

## Como acionar o agent

No chat do GitHub Copilot (VS Code), abra o seletor de agents e escolha **"fiserv-qtest"**, ou peça
para o agent atual delegar a tarefa — ele é descoberto automaticamente por frases-gatilho como:

- "migração de tags zephyr para qtest"
- "migrar .feature do zephyr"
- "converter tags @Zephyr para @qTest"
- "o que significa a tag @Zephyr/@qTest"

## O que o agent faz

- Conhece em detalhe todas as tags do Zephyr e do qTest: nível (`Feature`/`Scenario`), obrigatoriedade e o que cada
  uma faz.
- Migra arquivos `.feature` legados do Zephyr para o formato qTest no próprio arquivo original, aplicando a tabela de
  mapeamento correta (troca de prefixo, conversão do `@TestCaseKey` legado em `@UserTestCaseID`, remoção de tags sem equivalente).
- Nunca inventa valores que exigem informação externa; quando não há mapeamento direto, a tag é removida da migração.
- Converte `@TestCaseKey=LBT-T1745` (formato legado Zephyr) em `@UserTestCaseID=LBT-T1745` no mesmo `Scenario`; nunca
  copia valores no formato `PROJETO-T123` para `@TestCaseKey` do qTest.
- Remove tags do Zephyr sem equivalente direto no qTest (`@Zephyr:Status`, `@Zephyr:CustomFields`, `@Zephyr:IssueLinks`).
- Sempre adiciona `@qTest:Application=APM0007377_|_VIRTUALIZACAO_DE_SERVICOS` no nível de `Feature` (obrigatório nesta
  migração).
- Pode rodar `validate-testcase` do `qtest-cli`/`zephyr-cli` no terminal para conferir se a migração passou na
  validação.

## Tabela de referência rápida das tags

### Zephyr (legado)

| Tag | Nível | Obrigatório | Descrição |
|---|---|---|---|
| `@Zephyr:ProjectKey=LBT` | Feature | Sim | Chave (string) do projeto no Zephyr. |
| `@Zephyr:Folder=/Sistema/Capacidade/Func` | Feature | Sim | Caminho da pasta no Zephyr; deve começar com `/`; `_` vira espaço; o último segmento deve corresponder ao nome da Feature. |
| `@Zephyr:Status=Approved` | Feature/Scenario (herdado) | Sim | Status do caso de teste. **Não possui equivalente no qTest — remover na migração.** |
| `@Zephyr:Priority=High` | Feature/Scenario (herdado) | Sim | Prioridade do teste; normalizar para valores válidos do qTest na migração. |
| `@Zephyr:CustomFields=Chave1=v1;Chave2=v2` | Feature/Scenario (herdado) | Não | Campos customizados (`;` entre pares). **Sem equivalente — remover na migração.** |
| `@Zephyr:IssueLinks=LBT-1,LBT-2` | Scenario (cumulativo) | Não | Issues/bugs vinculados. **Sem equivalente — remover na migração.** |
| `@TestCaseKey=LBT-T1745` | Scenario | Automático | Chave de idempotência gerada pelo `zephyr-cli`. **Migra para `@UserTestCaseID` — nunca copiar para `@TestCaseKey` do qTest.** |

### qTest (novo)

| Tag | Nível | Obrigatório | Descrição |
|---|---|---|---|
| `@qTest:ProjectKey=321` | Feature (herdado) | Sim | ID **numérico** do projeto no qTest (não é string). |
| `@qTest:Modules=/A2/Playwright/Comprar_itens` | Feature (herdado) | Sim | Caminho do módulo na Design Tree; equivale ao `@Zephyr:Folder`. |
| `@qTest:ProjectLabel=LBBCT` | Feature (herdado) | Sim | Rótulo textual do projeto; substitui `@Zephyr:ProjectKey` na migração. |
| `@qTest:Description=Texto` | Feature/Scenario (herdado) | Não | Descrição do teste. Se ausente, a CLI gera automaticamente a partir dos passos BDD. |
| `@qTest:Application=APM0007377_\|_VIRTUALIZACAO_DE_SERVICOS` | Feature (herdado) | **Sim (nesta migração)** | Campo customizado "Application". Valor fixo obrigatório nesta migração; adicionar sempre no nível de `Feature`. |
| `@qTest:Automated=Yes_-_Partial` | Feature/Scenario (herdado) | Não | Campo customizado de status de automação (ex.: `Yes_-_Full`, `Yes_-_Partial`, `No`). |
| `@qTest:Automation_Candidate=Yes_Post_Release` | Feature/Scenario (herdado) | Não | Campo customizado "Automation Candidate" (ex.: `Yes_Post_Release`, `Yes`, `No`). |
| `@qTest:Automation_Tool=BRA_Framework-API` | Feature/Scenario (herdado) | Não | Ferramenta de automação (ex.: `Karate`, `Selenium`, `Playwright`, `BRA_Framework-API`). |
| `@qTest:Priority=Medium` | Feature/Scenario (herdado) | Sim | Campo customizado "Priority"; equivale ao `@Zephyr:Priority`. Valores válidos: `Low`, `Medium`, `High`, `Urgent`, `Critical`, `Undecided`. |
| `@UserTestCaseID=LBT-T1745` | Scenario | Não | Identificador funcional legado para rastreabilidade. Criado a partir do `@TestCaseKey` do Zephyr; preserva o valor original (ex.: `LBT-T1745`). |
| `@TestCaseKey=1493` | Scenario | Não | Chave de idempotência do qTest para atualizações. **Nunca** usar para copiar o valor legado do Zephyr (`PROJ-T123`) — nesse caso use `@UserTestCaseID`. |

> **Nota:** A tag `@qTest:Status` **não existe** no qTest. O `@Zephyr:Status` deve ser **removido** sem criar
> equivalente.

## Tabela de migração (Zephyr → qTest)

| Tag Zephyr | Tag qTest | Observações |
|---|---|---|
| `@Zephyr:ProjectKey=LBT` | `@qTest:ProjectLabel=LBT` | O valor textual é preservado; o prefixo muda para `@qTest:ProjectLabel`. |
| `@Zephyr:Folder=/A/B` | `@qTest:Modules=/A/B` | Apenas o prefixo muda; o valor do caminho é preservado. |
| `@Zephyr:Status=X` | *(removida)* | Não existe `@qTest:Status`; remover sem criar equivalente. |
| `@Zephyr:Priority=X` | `@qTest:Priority=X` | Normalizar para: `Low`, `Medium`, `High`, `Urgent`, `Critical`, `Undecided`. |
| `@Zephyr:CustomFields=...` | *(removida)* | Sem mapeamento direto nesta migração. |
| `@Zephyr:IssueLinks=...` | *(removida)* | Sem mapeamento direto nesta migração. |
| `@TestCaseKey=LBT-T1745` | `@UserTestCaseID=LBT-T1745` | Remover `@TestCaseKey` legado e criar `@UserTestCaseID` com o mesmo valor no mesmo `Scenario`. |
| *(sem origem)* | `@qTest:Application=APM0007377_\|_VIRTUALIZACAO_DE_SERVICOS` | **Obrigatória nesta migração**; adicionar sempre no nível de `Feature`. |
| *(sem origem)* | `@qTest:Description`, `@qTest:Automated`, `@qTest:Automation_Candidate`, `@qTest:Automation_Tool` | Exclusivas do qTest; nunca preencher com valores inventados — perguntar ao usuário ou omitir. |

### Normalização de prioridade (Zephyr → qTest)

O valor de `@qTest:Priority` deve ser sempre um dos valores canônicos: `Low`, `Medium`, `High`, `Urgent`, `Critical`, `Undecided`.

| Exemplos de valores Zephyr | Valor qTest normalizado |
|---|---|
| `Muito_Alta`, `Very_High`, `P1`, `Blocker` | `Critical` |
| `Alta`, `High` | `High` |
| `Media`, `Média`, `Normal`, `P3` | `Medium` |
| `Baixa`, `Low`, `P4` | `Low` |
| `Urgente`, `Urgent`, `P2` | `Urgent` |
| `Nao_Definida`, `Não_Definida`, `Undefined`, `N/A` | `Undecided` |

## Exemplos de uso

### 1. Migrar um arquivo específico

Prompt:

> Migre o arquivo `docs/features/Comprar itens.feature` de tags Zephyr para qTest

O agent lê o arquivo, identifica as tags `@Zephyr:*`, monta o mapeamento para `@qTest:*`, converte os `@TestCaseKey`
legados em `@UserTestCaseID` e grava o resultado no próprio arquivo original.

### 2. Migrar uma pasta inteira e validar

Prompt:

> Migre todos os `.feature` da pasta `qtest-cli/qtest-test/features` para tags qTest e valide o resultado com o
> qtest-cli no final

O agent processa arquivo a arquivo (usando lista de tarefas para acompanhar o progresso) e, ao final, roda
`validate-testcase` do `qtest-cli` para conferir se passou na validação.

### 3. Tirar dúvida sobre uma tag específica

Prompt:

> O que a tag `@Zephyr:CustomFields` faz e para onde ela vai no qTest?

O agent explica o propósito da tag, sua obrigatoriedade, nível e para onde ela deveria migrar (ou que não há
equivalente direto e por isso deve ser tratada caso a caso).

### 4. Perguntar sobre uma tag exclusiva do qTest

Prompt:

> Para que serve a tag `@qTest:Automation_Candidate`?

O agent responde com a descrição, nível e obrigatoriedade da tag, deixando claro que é exclusiva do qTest (sem
equivalente no Zephyr).

### 5. Entender o que acontece com o `@TestCaseKey` legado

Prompt:

> O que acontece com `@TestCaseKey=LBT-T1745` na migração?

O agent explica que o valor legado é movido para `@UserTestCaseID=LBT-T1745` no mesmo `Scenario` e que o
`@TestCaseKey` do qTest é uma chave numérica gerada pela CLI — nunca o valor `PROJ-T123` do Zephyr.

## Observações importantes

- O agent **nunca** altera os passos Gherkin (`Given/When/Then/And/But`, `Scenario Outline`, `Examples`) — só o
  bloco de tags é modificado.
- A primeira linha do arquivo (`# language: en`) é sempre preservada.
- `@qTest:Status` **não existe** no qTest; `@Zephyr:Status` é removido sem criar equivalente.
- `@qTest:Application=APM0007377_|_VIRTUALIZACAO_DE_SERVICOS` é **obrigatória** nesta migração e deve ser adicionada
  no nível de `Feature` caso ainda não exista.
- `@UserTestCaseID` preserva o valor legado (`PROJ-T1234`) para rastreabilidade; `@TestCaseKey` do qTest é sempre
  um ID numérico gerado pela CLI.
- Tags sem equivalência direta no qTest (`@Zephyr:CustomFields`, `@Zephyr:IssueLinks`) são removidas da migração
  para evitar suposições.
- Espaços em valores de tag são escritos com `_` (underscore) em ambas as ferramentas.
