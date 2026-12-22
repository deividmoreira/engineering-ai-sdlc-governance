# 1Flow Usage Telemetry

> Feature: `1flow-usage-telemetry` · Data: 2026-08-21 (atualizado 2026-09-03) · Autor: AI SDLC · ADRs: [0001](adr/0001-1flow-ai-usage-telemetry.md) (proposta original), [0002](adr/0002-telemetria-sem-agent-hooks.md) (arquitetura sem agent hooks), [0003](adr/0003-schema-metricas-1flow-v2.md) (histórico — schema 2.0, superada por 0011), [0004](adr/0004-layout-portavel-self-contained.md) (layout portável self-contained), [0005](adr/0005-telemetria-habilitada-por-padrao.md) (coleta habilitada por padrão), [0006](adr/0006-correlacao-marcador-turno-por-requestid.md) (join exato marcador↔turno), [0007](adr/0007-metricas-granulares-por-commit.md) (histórico — schema 3.0, superada por 0011), [0008](adr/0008-fidelidade-marcador-e-turnos-incompletos.md) (turnos incompletos, resolução por modeInfo, featureKeySource), [0009](adr/0009-atribuicao-por-nascimento-de-branch.md) (nascimento real da branch, veto por branch/repo, posse de marcador por requestId, reparo do ledger), [0010](adr/0010-blocos-incrementais-por-commit.md) (blocks[] incrementais com identidade interna estável, sem carimbo de post-commit), [0011](adr/0011-consolidacao-schema-1-0.md) (schema 1.0 — reinício do contrato sem migração, árvore de execução, remoção do fluxo post-commit/stamp morto), [0012](adr/0012-suporte-windows-e-lib-compartilhada.md) (suporte a Windows e biblioteca compartilhada), [0013](adr/0013-canonicalizacao-branch-marcador-e-estado-via-arquivo.md) (estado do extrator via arquivo no Windows e canonicalização tolerante de `branch=`)

## Este diretório é autocontido (self-contained)

Para instalar a telemetria em outro repositório, copie o diretório completo `.github/hooks/usage-telemetry/`, incluindo `lib/metrics.sh`, e siga [Portar para outro repositório](#portar-para-outro-repositório). A coleta está habilitada por padrão. Você pode [escolher onde gravar as métricas](#onde-os-dados-ficam) por clone.

## ⚠️ Coleta habilitada por padrão

Nos modos `git` e `local`, a telemetria roda automaticamente no pre-commit de qualquer repositório onde o hook estiver instalado (`install.sh`) — **não é necessário nenhum opt-in**. Ver [ADR-0005](adr/0005-telemetria-habilitada-por-padrao.md) para a justificativa da mudança em relação à versão anterior (opt-in).

**O que é coletado**: tokens, tempo, modelo, créditos Copilot e o marcador semântico dos agentes 1Flow — nunca prompt, resposta, código ou caminho de arquivo de negócio (ver seções abaixo).

**Como desativar**:
```bash
# Permanente, nesta máquina (todos os repositórios):
mkdir -p ~/.1flow/telemetry && touch ~/.1flow/telemetry/disabled

# Pontual, em um único commit:
SKIP_USAGE_TELEMETRY=true git commit -m "..."
```

## Propósito

Dar visibilidade do uso real de IA no 1Flow Framework — quantos tokens, quanto tempo, quais modelos e quais etapas do fluxo SDLC estão sendo usados — para entender comportamento, obter insights e identificar pontos de melhoria. Os dados são coletados localmente na máquina do desenvolvedor e materializados em um arquivo JSON por branch.

## Aviso importante: esta coleta NÃO usa agent hooks

Em ambientes Fiserv, o VS Code força `chat.useHooks=false` por uma policy corporativa (`ChatHooks`) sempre que a organização do Copilot tem preview features desabilitadas — e não há workaround local (`disallowConfigurationDefault: true`). Por isso, a coleta **lê diretamente os transcripts de chat locais do VS Code** (`chatSessions/<sessionId>.jsonl`) no momento do `git commit`, em vez de depender de hooks disparados durante a conversa. Ver [ADR-0002](adr/0002-telemetria-sem-agent-hooks.md) para o diagnóstico completo e a decisão.

## Monitor SQLite

No modo `sqlite`, o pre-commit consulta a configuração e retorna imediatamente. O monitor acompanha a branch ativa da worktree. A interface de linha de comando requer Python 3.9+ com sqlite3, Git, Bash e jq.

1. Atualize o pacote e os hooks. Execute `1flow-sdlc metrics enable` no clone. O SQLite fica em `<git-dir>/oneflow/metrics.sqlite3`. A configuração do Git é compartilhada pelas worktrees do clone e cada worktree tem seu banco e seu próprio monitor.
2. Se já houver um histórico da branch, revise o JSON bruto 1.0 e use `1flow-sdlc metrics import .1flow/metrics/feature-exemplo.json` antes da primeira coleta e do vínculo. O arquivo inteiro pode ser enviado após o vínculo. Arquivos anteriores permanecem intocados.
3. Para enviar, defina `ONEFLOW_API_URL` com a raiz HTTPS do backend e `ONEFLOW_API_TOKEN` com o token de acesso do workflow. Use `1flow-sdlc metrics bind --project 42 --executor "$EXECUTOR_ID" --feature "$FEATURE_ID" --task "$TASK_ID"` por branch. O destino e a tarefa ficam vinculados ao histórico. O token fica no ambiente. Para manter a coleta privada, pule o vínculo.
4. Mantenha `1flow-sdlc metrics watch` em outro terminal ou em um supervisor. O monitor verifica o HEAD a cada 15 segundos e tenta enviar pendências de todas as branches vinculadas da worktree. Use Ctrl+C para encerrar. Reinicie o monitor ao renovar a credencial.
5. Para operação manual, `metrics collect` reavalia o HEAD, `metrics export` imprime o JSON da branch atual, `metrics sync` antecipa os envios e `metrics status` exibe o caminho, a revisão, a confirmação e a última falha por branch. Todos são subcomandos de `1flow-sdlc`.

### Garantias e limites

- O banco usa WAL e uma transação por atualização. Cada revisão contém o histórico cumulativo, substituindo a pendência anterior. A confirmação só vale para a revisão e o SHA enviados. O servidor deduplica pelo conteúdo. Cursores e atribuições de turnos continuam compartilhados em `~/.1flow/telemetry/`.
- A coleta usa o diff do commit concluído. Vários commits lineares entre verificações geram um único diff líquido. Na primeira coleta, após rebase ou sem o ancestral disponível, usa o último commit. A atribuição de novos blocos no servidor usa o HEAD verificado como aproximação. Se trocar de branch antes da verificação, volte a ela e rode `metrics collect`. Use o mesmo comando para turnos que chegaram tarde ao transcript.
- Sem rede, a revisão continua pendente. O intervalo de nova tentativa dobra de 15 segundos até uma hora. HTTP 409 pode indicar push pendente ou histórico incompatível. Confira a branch, o SHA do GitLab e o JSON exportado. HTTP 403 indica permissão ou vínculo de tarefa, e HTTP 422 pode indicar um token GitLab ausente ou dados inválidos. A API aceita snapshots de até 8 MiB por padrão.
- Para suspender a coleta e os envios use o arquivo `~/.1flow/telemetry/disabled` ou inicie o monitor com `SKIP_USAGE_TELEMETRY=true`. Uma variável passada só ao comando `git commit` não alcança o monitor independente.
- Para voltar à gravação pelo hook, encerre o monitor e execute `git config --local oneflow.metricsMode git`. O SQLite permanece na worktree e não é mesclado automaticamente. No painel, um escopo que já recebeu dados por sincronização continua priorizando essa fonte para impedir que um JSON antigo substitua o histórico.

## Como funciona o pre-commit nos modos git e local

```
git commit
  └─ pre-commit-dispatcher.sh
     └─ 10-usage-telemetry.sh
        └─ aggregate.sh --stage (falhas de coleta permitem o commit)
           │
           ├─ 1. Resolve workspaceStorage/<hash> deste repositório
           │      (workspace.json → pasta única ou multi-root)
           │
           ├─ 2. chatSessions/<id>.jsonl → extract-usage.sh
           │      (cursor incremental, tokens/modelo/tempo)
           │
           ├─ 3. Marcadores [1flow-usage] agent=... outcome=... do transcript
           │      (outcome, skills, agente — emitidos pelos próprios agentes)
           │
           ├─ 4. Ledger de posse (claims.jq): reivindica cada turno/marcador
           │      NOVO para o repo+branch vigentes neste commit
           │
           └─ 5. aggregate.jq filtra os turnos e combina os dados com o histórico.
                  lib/metrics.sh publica o JSON se o conteúdo mudou.
```

> **Modelo atual**: um único hook de `pre-commit`. O bloco é identificado por `blockId`/`sequence` e não depende de `commitSha` dentro do artefato para ser navegável no frontend.

Os transcripts entregam os **números** (tokens, tempo, modelo). Os próprios agentes `fiserv-*` entregam o **significado** (qual etapa do SDLC, qual desfecho, quais skills) via o marcador semântico padronizado. A junção das duas fontes é o que produz um dado com insight acionável.

## O que é coletado

- Contagem de tokens de prompt e completion, por turno, modelo e agente
- Tempo de execução (wall-clock), tempo até a primeira resposta (TTFT)
- Modelo usado, família, janela de contexto e utilização percentual
- Créditos Copilot consumidos (custo), total, por modelo e **por agente 1Flow** (`byAgent[].copilotCredits`)
- Nome do agente 1Flow ativo (`fiserv-plan`, `fiserv-dod` etc.), versão do framework (`version=<semver>` → `executions[].frameworkVersion`), desfecho (`approved`/`blocked`/`error`) e skills aplicadas, via marcador semântico
- Versão instalada do framework (`frameworkVersion`) no topo do arquivo e em cada novo bloco incremental (`blocks[].frameworkVersion`), resolvida via `.github/.onefiserv-ai-flow-install.json` → `.github/1flow-version` → `app/package.json`
- **Estado de conclusão de cada turno** (`turnState`: `completed`/`cancelled`/`error` — schema 3.1, ver [ADR-0008](adr/0008-fidelidade-marcador-e-turnos-incompletos.md)): turnos cancelados pelo usuário ou que falharam após consumir tokens/créditos deixaram de ser descartados e passam a compor `totals`/`totals.byTurnState`
- **Uso de modos nativos do VS Code** (Agent/Ask/Plan, sem exigir um agente `fiserv-*`), resolvido a partir de `modeInfo` quando nenhum marcador correlaciona o turno (schema 3.1) — `byAgent[].agentKind`
- Escopo: repositório, branch, chave Jira extraída da branch, chave de feature (`docs/contexts/task/<FEATURE-KEY>/`) **com motivo explícito quando ausente** (`scope.featureKeySource`, schema 3.1), commit base
- Identidade pseudonimizada: hash SHA-256 do e-mail git + domínio em claro

### Como os créditos são atribuídos a um agente específico

O transcript do VS Code **nunca expõe o nome do modo customizado por turno** — o campo bruto `agent.name` do transcript é sempre o literal genérico `"agent"` (o agente embutido do Copilot Chat), não `fiserv-plan`/`fiserv-dod`/etc. O único lugar onde o nome real do agente aparece é no **marcador semântico de texto** emitido ao final da resposta.

Para viabilizar `byAgent[].copilotCredits`, `aggregate.jq` faz um **join exato por `requestId`** entre turnos e marcadores (ver [ADR-0006](adr/0006-correlacao-marcador-turno-por-requestid.md), que emenda a heurística original da [ADR-0003](adr/0003-schema-metricas-1flow-v2.md)): `tel_extract_markers_all` reconstrói, a partir do próprio delta log do transcript, o `requestId` do request que gerou cada marcador. Por sessão, se **todos** os marcadores resolverem a um `requestId` válido, aplica-se uma **atribuição por span de execução**: o marcador no índice `idx_j` reivindica todo turno no intervalo `(idx_{j-1}, idx_j]`. Isso cobre corretamente:

- **continuação de resposta** (N turnos, 1 marcador — o caso mais comum na prática): todos os turnos do span são atribuídos ao mesmo agente;
- **subagentes** (1 turno, N marcadores no mesmo índice): o marcador emitido **por último** (o agente pai, "ao final da resposta") reivindica o turno;
- **turno sem nenhum marcador**: permanece honestamente em `unknown`.

**Fallback**: se qualquer marcador da sessão não tiver `requestId` resolvível (ex.: marcador reivindicado pelo ledger antes da adoção do join exato, e cujo transcript local já não existe mais para reextração), a sessão inteira volta à heurística de contagem original da ADR-0003 (turnos == marcadores em quantidade exata). Nunca há adivinhação parcial: o método efetivamente usado fica visível em `quality.agentAttribution` (`exact`/`positional`/`none`) e em `byAgent[].attributionSource` (`turns`/`marker-only`).

### Quando não há nenhum marcador na sessão (modos nativos do VS Code)

Sessões que usam os modos nativos do VS Code (Agent/Ask/Plan) ou agentes `fiserv-*` cujo marcador não foi correlacionado por `requestId` **nunca** emitem o marcador semântico — mas o transcript ainda carrega `modeInfo.modeInstructions.uri` por request (caminho do arquivo de instruções, nunca o conteúdo). A partir do schema 3.1 (ver [ADR-0008](adr/0008-fidelidade-marcador-e-turnos-incompletos.md)), `aggregate.jq` usa esse caminho como **fallback** — nunca sobrepondo uma resolução já feita por marcador: modos nativos viram `vscode:<modo>` (`byAgent[].agentKind = "vscode-native"`), agentes `fiserv-*` sem marcador correlacionado mantêm o próprio slug (`agentKind = "fiserv"`), ambos com `attributionSource = "mode"` (distinto de `"turns"`, que exige uma correlação exata por marcador). Deliberadamente **não** usa `modeInfo.telemetryModeName`, que o VS Code entrega hasheado/anonimizado para modos custom não reconhecidos.

## Proveniência de código assistido por IA (marcador AIP)

Todo código **criado ou alterado** por um agente 1Flow deve carregar, por unidade relevante (função/método/classe), um comentário na sintaxe da linguagem do arquivo:

```
AIP-<identificador-unico> | generated by <modelo>
```

Exemplo em TypeScript: `// AIP-550e8400 | generated by claude-sonnet-5`. Regras completas de quando/como aplicar: `.github/instructions/ai-usage-telemetry.instructions.md`.

No `pre-commit`, `tel_scan_ai_provenance_markers` (`lib/common.sh`) varre o **mesmo** `git diff --cached` já usado para `blocks[].totals.filesTouched`/`linesAdded`/`linesRemoved`, procurando esse marcador em linhas adicionadas — em qualquer linguagem, pois o regex casa apenas o texto do marcador, nunca o prefixo de comentário (`//`, `#`, `/* */`, etc.). Cada ocorrência vira uma entrada em `blocks[].codeContributions[]` (e, agregado/deduplicado por `id`, em `codeContributions[]` no topo do arquivo) — **reaproveitando este mesmo artefato**, nunca um arquivo próprio por contribuição.

### O que é registrado — e o que deliberadamente não é

| Campo | Conteúdo |
|---|---|
| `id` | O identificador citado no comentário, truncado a 64 caracteres |
| `operation` | `"created"` ou `"modified"` — **heurística por hunk** do diff unificado (hunk que só adiciona linhas = `created`; hunk que também remove = `modified`). Nunca é prova de autoria de linha |
| `modelDeclared` | Texto literal após `generated by`, truncado a 80 caracteres — **auto-declarado pelo agente/modelo que escreveu a linha**, nunca observado estruturalmente |
| `evidenceStatus` | Classifica a confiabilidade de `modelDeclared` comparando-o com os `modelId` OBSERVADOS estruturalmente nas execuções do mesmo bloco (nunca com o modelo configurado no agente) — ver tabela abaixo |
| `detectedAt` | Timestamp da rodada do coletor em que o marcador foi detectado |

**Deliberadamente NUNCA incluído**: caminho de arquivo, conteúdo da linha, ou qualquer trecho de código — mesma garantia de privacidade da seção "O que NUNCA é coletado" abaixo. O identificador já está fisicamente no arquivo; localizar o código a partir do `id` é responsabilidade de quem investiga, via busca literal no próprio repositório (`git grep -n "AIP-<id>"`), nunca do artefato de telemetria.

### `evidenceStatus` — tabela de valores

| Valor | Significado |
|---|---|
| `unavailable` | Nenhum modelo declarado, ou declarado literalmente como `unknown` |
| `agent-declared` | Declarado, mas nenhuma execução foi observada no mesmo bloco para comparar (ex.: commit com código gerado por IA antes de qualquer turno de chat ser reivindicado pelo ledger) |
| `agent-declared-corroborated` | O texto declarado bate (normalizado, comparação de substring) com pelo menos um `modelId` observado estruturalmente nas execuções do bloco |
| `agent-declared-uncorroborated` | Há execuções observadas no bloco, mas nenhuma bate com o texto declarado — **sinal de possível divergência a investigar**, nunca uma correção automática |

Um commit contendo marcadores AIP **sempre** gera um bloco em `blocks[]`, mesmo quando `$stagedTurns` está vazio (nenhum turno de chat ainda reivindicado para a branch) — a regra "sem turnos pendentes, nenhum bloco é emitido" (ver seção de blocos incrementais) passou a considerar também `codeContributions`, para nunca descartar silenciosamente a única evidência de um marcador.

## O que NUNCA é coletado

- Conteúdo de prompts, respostas ou código (com uma exceção estritamente controlada — ver abaixo)
- Caminhos de arquivo específicos de negócio
- E-mail em claro (apenas o hash)
- Qualquer segredo, token de API ou credencial

Isso é garantido estruturalmente: `extract-usage.jq` (tokens/modelo/tempo) nunca lê os campos `message`/`response` do transcript. A **única** rotina que toca texto de resposta é `tel_extract_markers_all` (localizar o marcador semântico) — e mesmo essa aplica uma allowlist rígida de campos antes de persistir qualquer coisa (`.github/instructions/ai-usage-telemetry.instructions.md`). `tel_scan_ai_provenance_markers` (marcador AIP, ver seção acima) toca conteúdo do diff staged, mas extrai **apenas** `id`/`modelDeclared`/`operation` — nunca o caminho do arquivo nem o conteúdo da linha além do próprio marcador. Um teste automatizado (`test-aggregate.sh`, cenário de privacidade) garante que conteúdo fora dessa allowlist nunca chega ao arquivo versionado.

## Onde os dados ficam

| Local | Conteúdo | Versionado? |
|---|---|---|
| `~/.1flow/telemetry/turns/`, `cursors/` | Turnos distilados (tokens/modelo/tempo) e cursores de extração incremental, por sessão | Não — fora do repositório, local à máquina |
| `~/.1flow/telemetry/scan-cache/` | Cache de varredura por sessão (`<sessionId>.sig` + `<sessionId>.markers.ndjson`) — ver "Desempenho do pre-commit" abaixo | Não — fora do repositório, local à máquina |
| `~/.1flow/telemetry/claims.json` | Ledger de posse (atribuição de turnos/marcadores a repo+branch) | Não — local à máquina |
| `.1flow/metrics/<branch-slug>.json` | Histórico da branch no modo `git` (padrão) | Sim, quando houver atualização |
| `<git-dir>/oneflow/metrics/<hash-da-branch>.json` | Histórico da branch no modo `local`, separado por worktree | Não |

Para manter as próximas gravações fora do Git neste clone, execute na raiz do projeto em Bash ou Git Bash.

```bash
git config --local oneflow.metricsMode local
bash .github/hooks/usage-telemetry/aggregate.sh --path
```

O segundo comando mostra o destino da branch atual, mesmo antes da primeira gravação. O modo `local` preserva os arquivos já versionados e deixa de atualizar o painel que lê o GitLab. A remoção de uma worktree pode apagar seu histórico local.

Para voltar a enviar atualizações no commit, use `git config --local oneflow.metricsMode git`. Cada modo mantém seu próprio arquivo, sem migração automática dos blocos. Ambos usam os mesmos turnos e atribuições locais. Assim, ao reativar o modo `git`, turnos coletados no modo `local` podem entrar no próximo commit. Para suspender a coleta, use [o opt-out](#instalação-e-opt-out).

### Quando uma gravação falha

O coletor valida o histórico e a branch antes de substituir o arquivo por uma cópia completa no mesmo diretório. Se outra coleta estiver em curso, a segunda libera o commit sem esperar. Se o Git recusar o `git add`, o coletor tenta restaurar o estado anterior. O diagnóstico fica em `~/.1flow/telemetry/collector.log`.

1. Confira `git status` e o destino com `aggregate.sh --path`. O hook preserva arquivos preexistentes não rastreados, edições fora do índice, exclusões e conflitos. Revise as alterações antes de adicioná-las ao índice.
2. Para JSON inválido, salve uma cópia e recupere uma versão válida da mesma branch. Se duas branches gerarem o mesmo nome, como `feature/a` e `feature-a`, use o modo `local` para separar as gravações. Evite editar `scope.branch` para reaproveitar o histórico de outra branch.
3. Confira os arquivos preparados para o commit e rode `bash .github/hooks/usage-telemetry/aggregate.sh --stage` para tentar de novo. A coleta usa o diff que estiver no índice naquele momento. Sem `--stage`, a execução manual grava apenas no disco e exige revisão e `git add` manual no modo `git`.

## Desempenho do pre-commit

- **Gravação somente quando há mudança**. Alterações isoladas de horário, HEAD ou estatísticas do diff não regravam o JSON. Esses campos refletem a última atualização das métricas. O hook só prepara o arquivo de métricas para commit quando publica uma nova versão no modo `git`.
- **Sessões em cache**. O coletor usa tamanho, data de modificação e versão para evitar reextrair sessões inalteradas. Se o arquivo de turnos estiver ausente ou vazio, volta a processar o transcript.
- **Leitura em lotes**. A agregação usa o identificador de sessão registrado nas novas atribuições da branch. Para atribuições antigas sem esse campo, o coletor ainda percorre os arquivos de turnos locais.
- **Diff preparado para o commit**. A busca por marcadores AIP processa o diff em fluxo e exclui `.1flow/metrics/` da leitura e das estatísticas de código.

**Diagnóstico**: cada rodada registra o tempo de cada etapa em `collector.log`, via `event.action=collector.timing` (nunca inclui caminho, `sessionId` ou qualquer dado sensível — apenas `stage=<nome>`, `seconds=<n>` e contadores como `sessions=`/`skipped=`):

```bash
grep 'collector.timing' ~/.1flow/telemetry/collector.log | tail -20
```

Etapas registradas: `resolve_storage`, `sort`, `extract` (com `sessions=`/`skipped=`), `claims`, `aggregate`, `total`.

**Limpar o cache manualmente** (nunca necessário em uso normal — o cache é autoinvalidado por assinatura, e uma troca de versão do coletor invalida tudo automaticamente):

```bash
rm -rf ~/.1flow/telemetry/scan-cache
```

Os arquivos `turns/*.json` e `claims.json` continuam compartilhados pelos repositórios da máquina e crescem sem limpeza automática. O tamanho do histórico da branch e do arquivo de atribuições ainda influencia o tempo de coleta.

## Instalação e opt-out

A coleta é **habilitada por padrão** assim que o hook de pre-commit está instalado — ver [ADR-0005](adr/0005-telemetria-habilitada-por-padrao.md).

**Instalar os hooks de git** (uma vez por clone — são hooks de **git**, não de agente, e não são afetados pela policy `ChatHooks`). O instalador é idempotente e instala o `pre-commit`:
```bash
bash .github/hooks/usage-telemetry/install.sh
```

**Desabilitar permanentemente** (nesta máquina, para todos os repositórios):
```bash
mkdir -p ~/.1flow/telemetry && touch ~/.1flow/telemetry/disabled
```

**Desabilitar pontualmente** (um único commit):
```bash
SKIP_USAGE_TELEMETRY=true git commit -m "..."
```

**Requisitos**: `jq` (obrigatório) e um interpretador Python funcional — `python3`, `python` ou o launcher `py -3` no Windows (resolvido por `onef_python` em `hooks/lib/platform.sh`, usado para resolver `workspaceStorage` multi-root e para extrair marcadores semânticos — sem nenhum interpretador funcional, a coleta degrada graciosamente e registra o motivo em `collector.log`). No Windows, ver a seção "Suporte a Windows" abaixo.

## Portar para outro repositório

Este diretório foi desenhado para ser copiado tal como está para qualquer outro repositório, junto com 3 pequenos arquivos/pastas de wiring que ficam fora dele: o dispatcher genérico de pre-commit, o step da telemetria, e a biblioteca de portabilidade compartilhada (ver [ADR-0012](adr/0012-suporte-windows-e-lib-compartilhada.md), que amenda o [ADR-0004](adr/0004-layout-portavel-self-contained.md)):

```bash
# A partir da raiz do repositório de origem:
cp -R .github/hooks/usage-telemetry <repo-destino>/.github/hooks/usage-telemetry
cp -R .github/hooks/lib <repo-destino>/.github/hooks/lib
cp .github/hooks/pre-commit-dispatcher.sh <repo-destino>/.github/hooks/pre-commit-dispatcher.sh
mkdir -p <repo-destino>/.github/hooks/pre-commit.d
cp .github/hooks/pre-commit.d/10-usage-telemetry.sh <repo-destino>/.github/hooks/pre-commit.d/10-usage-telemetry.sh

# No repositório de destino:
cd <repo-destino> && bash .github/hooks/usage-telemetry/install.sh
```

Não há dependência de Node/npm, de nomes de repositório específicos, nem de caminho absoluto — os requisitos são `git`, `jq` e um interpretador Python funcional (com degradação graciosa se ausente). As únicas convenções assumidas pelo coletor (não bloqueantes, fail-open se ausentes): a lista de branches base para estatísticas de diff (`ONEFLOW_BASE_BRANCHES`, default `develop main master`) e, opcionalmente, `docs/contexts/task/<FEATURE-KEY>/<TASK-KEY>-task.context.md` para resolver `scope.featureKey` (convenção do 1Flow SDLC — sem esse diretório, o campo permanece `null`).

## Suporte a Windows (Git Bash)

Ver [ADR-0012](adr/0012-suporte-windows-e-lib-compartilhada.md) para o detalhamento completo. Resumo:

- **Instalação**: `.git/hooks/pre-commit` é um **shim gerenciado** (script `sh` simples), não mais um symlink — no Git Bash/MSYS sem modo desenvolvedor, `ln -s` é silenciosamente convertido numa cópia do dispatcher, o que quebrava a instalação. `install.sh` reconhece e migra automaticamente symlinks e cópias legadas.
- **`jq`**: o Git for Windows não o empacota — instale com `winget install jqlang.jq`. Quando instalado sem suporte a `-b`/`--binary`, `hooks/lib/platform.sh` filtra o CRLF que ele emite.
- **Python**: instale com `winget install Python.Python.3.12`. A resolução aceita `python3`, `python` ou `py -3`, rejeitando o stub quebrado da Microsoft Store.
- **Diagnóstico**: `1flow-sdlc doctor --target .` reporta o estado de todos os pré-requisitos acima, incluindo o wrapper `run-hook.ps1` dos agent hooks e a resolução do Git Bash pelo CLI (nunca o bash do WSL).
- **Sintoma: `claims.json` com `turns` sempre vazio e nenhuma métrica gerada, sem nenhum erro em `collector.log`**. Causa: o `python.exe` nativo do Windows traduz `\n` para CRLF no stdout redirecionado — mesmo dentro do Git Bash — o que corrompia a lista de transcripts ordenados por data de modificação com um `\r` residual no final de cada caminho; a checagem de existência do arquivo falhava silenciosamente para todas as sessões. Um segundo ponto relacionado: a resolução de `workspaceStorage` convertia apenas o caminho do repositório para a forma mista do Windows (`C:/Users/...`), mas não a raiz de armazenamento do VS Code, uma assimetria que também podia impedir a resolução do hash em certos layouts de caminho. Corrigido (ver [ADR-0012, adendo](adr/0012-suporte-windows-e-lib-compartilhada.md#adendo-2026-11-lbco-1432)): todo script Python cuja saída é lida pelo bash agora desativa a tradução de newline (`sys.stdout.reconfigure(newline='\n', encoding='utf-8')`) e todo caminho repassado ao Python nativo é convertido de forma simétrica. Se mesmo assim a suspeita persistir, rode `1flow-sdlc update --target .` para garantir a versão mais recente dos hooks e verifique `~/.1flow/telemetry/collector.log` — uma falha na ordenação por data passou a ser registrada lá (`ordenacao por mtime falhou`), em vez de silenciosa.
- **Sintoma: sessões longas/com muitos subagentes (típico do `fiserv-plan`) nunca aparecem em `byAgent[]`/`byModel[]`, mesmo em máquina sem nenhum dos sintomas acima**. Causa (ver [ADR-0013](adr/0013-canonicalizacao-branch-marcador-e-estado-via-arquivo.md)): antes desta correção, `extract-usage.sh` repassava o estado acumulado da sessão (tokens, chamadas de subagente) como argumento de linha de comando (`--argjson`) ao `jq` — no Windows esse limite é de ~32 KB (bem menor que o `ARG_MAX` do Linux/macOS), e sessões grandes excediam o limite silenciosamente. Pior: o cursor da sessão era avançado ANTES de os turnos serem materializados, então a sessão nunca mais era reprocessada. Diagnóstico em `~/.1flow/telemetry/collector.log`: `extract-usage.jq falhou (exit ...)` ou `nao foi possivel montar turns/<sessionId>.json`. Corrigido: o estado passa a trafegar por arquivo temporário (`--slurpfile`) e o cursor só avança após os turnos serem gravados com sucesso; uma sessão cujo cursor avançou sem o arquivo de turnos correspondente (efeito residual de versões anteriores a esta correção) é detectada e reprocessada do zero automaticamente, sem ação manual.
- **Sintoma: para sessões muito grandes (centenas de turnos acumulados), `extract-usage.sh` trava por vários minutos sem erro em `collector.log`, mesmo após a correção acima**. Causa (ver [ADR-0013](adr/0013-canonicalizacao-branch-marcador-e-estado-via-arquivo.md)): `tel_atomic_write`/`tel_read_json_file` sanitizavam BOM/CR em memória via *parameter expansion* do bash (`onef_sanitize_string`), que tem comportamento quadrático observado para strings grandes (centenas de KB+) com muitos caracteres estruturais de JSON — especialmente quando a string atravessa múltiplos escopos `local` aninhados entre funções. Corrigido: a sanitização passa a ocorrer sempre no **arquivo** (via `onef_strip_bom_cr`/`tail`+`tr`, externos, sempre O(n)), nunca sobre a string em memória.

## Atribuição de subagentes embutidos (ver [ADR-0014](adr/0014-atribuicao-por-origem-de-marcador-e-subagentes-embutidos.md))

- **Sintoma: um agente que invoca subagentes (ex.: `fiserv-dod` → `fiserv-tester`/`fiserv-security`/
  `fiserv-reviewer`/`fiserv-techdocs`) não aparece em `executions[]`/`executionSummary` do bloco
  correspondente — só os agentes invocados diretamente pelo usuário aparecem, e as skills dos
  subagentes somem; ou pior, o turno do agente pai aparece atribuído ao nome de um dos
  subagentes.** Causa: seis causas-raiz independentes no coletor (nunca no agente nem no
  formato do artefato) — ver ADR-0014 para o detalhamento completo (RC1-RC6): regex de
  `modelName` rejeitava o nome de exibição do modelo e descartava `subagentCalls` inteiro; um
  ramo de streaming (`kind:2` em `response`) não era reconhecido pelo extrator de marcadores,
  deixando o `requestId` não resolvido; a regra "maior `ordinal` vence" podia eleger um
  subagente (serializado depois do pai na reconstrução final do turno) como dono do turno
  inteiro; o conteúdo do **prompt** do usuário (`renderedUserMessage`) era varrido em busca de
  marcador; o mesmo marcador de subagente gravado em pontos não consecutivos do transcript
  inflava `byAgent[].outcomes`; e um subagente já reconciliado via `turn.subagentCalls`
  continuava sendo contado também pelo caminho estrutural separado. Corrigido em
  `usage-telemetry@v14` — nenhuma migração de dado é necessária (ledgers locais sem o campo
  interno `origin` continuam funcionando, fail-open). **Limitação permanente**: blocos já
  commitados (`blocks[]`) são imutáveis (ADR-0010) — esta correção nunca reprocessa
  retroativamente um bloco já gravado antes do upgrade; apenas o topo cumulativo do arquivo e os
  próximos blocos novos refletem a atribuição correta.

## Canonicalização de `branch=` no marcador `[1flow-usage]`

Ver [ADR-0013](adr/0013-canonicalizacao-branch-marcador-e-estado-via-arquivo.md) para o racional completo. O contrato (`ai-usage-telemetry.instructions.md`) exige que todo agente emita `branch=` já na forma de `tel_branch_slug()` (`/` → `-`). Como defesa em profundidade — nunca como um contrato alternativo —, o coletor tolera formatos equivalentes da MESMA branch emitidos antes desta correção ou por terceiros:

- Prefixo `refs/heads/` é removido antes de normalizar.
- `/` e demais caracteres fora de `[A-Za-z0-9._-]` viram `-` (equivalente a `tel_branch_slug()`), e `__` é tratado como equivalente a `-` na comparação (cobre o slug de nome de arquivo usado por `fiserv-plan`/`fiserv-dod`).
- A comparação de branch é case-insensitive e também aceita a chave Jira isolada da branch atual (ex.: `LBCO-1033` para a branch `feature/LBCO-1033`).
- Valores sem significado de branch (`none`, `null`, `unknown`, `undefined`, `n/a`, `-`, `HEAD`, `detached-<sha>`) são tratados como **ausentes**, nunca como uma branch divergente — cobre marcadores emitidos por subagentes genéricos (ex.: Explore) que não seguem o protocolo de `environment-preflight`.
- Branch **realmente** diferente (incluindo a branch base `main`/`develop`/`master`) continua divergindo e vetando a reivindicação do turno (ADR-0009, mantida sem alteração) — esta tolerância só amplia a igualdade entre formas equivalentes da mesma branch.
- Quando um turno tem mais de um marcador correlacionado (agente pai + subagentes embutidos no mesmo `requestId`), apenas o de **maior `ordinal`** (o último emitido, por contrato o do agente pai) decide o veto — um subagente cujo `branch=` não segue o protocolo não veta mais o turno inteiro do agente pai.

A partir da [ADR-0009](../../../docs/adr/0009-instalacao-verificavel-de-hooks.md), `install.sh` também suporta um modo somente leitura que verifica (sem jamais escrever) se a cadeia inteira está instalada, resolvendo o caminho real que o Git executa — honra `core.hooksPath` customizado (recusa alterar, nunca finge sucesso) e worktrees (hooks compartilhados, não por worktree):

```bash
# Somente verifica — nunca escreve. Exit 0 = cadeia instalada e executável; exit 1 = problema encontrado.
bash .github/hooks/usage-telemetry/install.sh --check

# Instala/repara de forma idempotente (preserva hooks de terceiros e core.hooksPath customizado).
bash .github/hooks/usage-telemetry/install.sh
```

O CLI `1flow-sdlc` consome este mesmo script (sem reimplementar a lógica): `1flow-sdlc doctor` reporta o status real do hook (não apenas a contagem de arquivos de `.github/hooks`), `1flow-sdlc doctor --fix` repara, `1flow-sdlc init` falha explicitamente se a telemetria for aplicável e o hook não puder ser instalado, e `1flow-sdlc update --target <repo>` reconcilia hooks localmente (separado da atualização global do pacote npm). Ver `docs/hooks-telemetry-assurance/README.md` na raiz do framework para a visão completa da garantia de instalação.

**Suíte de testes do instalador** (cenários de conflito, migração, `core.hooksPath`, worktree):
```bash
bash .github/hooks/usage-telemetry/test-install.sh
```



**Suíte automatizada** (fixtures sintéticos, isolada em `mktemp -d`, nunca toca a máquina real):
```bash
bash .github/hooks/usage-telemetry/test-aggregate.sh
```

**Diagnóstico manual**:
```bash
# Motivo de uma agregação vazia ou de um erro:
tail -20 ~/.1flow/telemetry/collector.log

# Estado do ledger de posse (watermark e quantos turnos/marcadores já foram
# reivindicados):
jq '{watermark, nTurns: (.turns|length), nMarkers: (.markers|length)}' ~/.1flow/telemetry/claims.json

# Conferir o arquivo de métricas da branch atual:
jq '{branch: .scope.branch, totals, byModel: [.byModel[].modelId], byAgent: [.byAgent[].agentName]}' \
  "$(bash .github/hooks/usage-telemetry/aggregate.sh --path)"
```

**Validar isolamento entre branches** (nenhum turno deve aparecer em dois arquivos):
```bash
comm -12 <(jq -r '.blocks[].sessions[].turns[].requestId // empty' .1flow/metrics/feature-a.json | sort -u) \
         <(jq -r '.blocks[].sessions[].turns[].requestId // empty' .1flow/metrics/feature-b.json | sort -u)
# saída vazia = correto
```

## Reparo do ledger de posse (repair-claims.sh)

Se um artefato de métricas de uma branch reportar valores muito acima do custo real observado no painel do GitHub Copilot, o ledger global (`~/.1flow/telemetry/claims.json`) pode conter turnos reivindicados incorretamente por execuções **anteriores** à [ADR-0009](adr/0009-atribuicao-por-nascimento-de-branch.md) (janela merge-base sem teto de lookback, sem veto por `branch=`/`repo=`). A correção de código sozinha não desfaz turnos já gravados no ledger — use `repair-claims.sh` para isso:

```bash
# 1. Sempre rodar em dry-run primeiro (nenhuma escrita) e revisar a saída:
.github/hooks/usage-telemetry/repair-claims.sh --repo <nome-do-repo> --branch <branch>

# 2. Se a contagem reportada fizer sentido, aplicar (cria backup automatico
#    do ledger antes de escrever):
.github/hooks/usage-telemetry/repair-claims.sh --repo <nome-do-repo> --branch <branch> --apply

# 3. Gerar um novo commit (ou 'git commit --allow-empty') na branch afetada
#    para que aggregate.sh regenere .1flow/metrics/<branch-slug>.json com os
#    totais corrigidos.
```

Entradas reparadas viram **tombstone** (`{tombstone:true, branch:null, ...}`) — nunca são removidas nem reabertas para reivindicação por nenhuma branch. O script nunca roda automaticamente no pre-commit; e sempre idempotente (rodar `--apply` de novo sem mudança no estado local reporta 0 itens reparados). Ver `repair-claims.jq` para os critérios exatos de reparo.

## Dicionário de campos (`.1flow/metrics/<branch-slug>.json`, schema 1.0)

> **Schema 1.0 é um reinício deliberado do contrato** (ver `adr/0011-consolidacao-schema-1-0.md`): não há migração automática de nenhum schema anterior (2.x/3.x/4.0/5.0). Um artefato commitado com `schemaVersion` diferente de `"1.0"` faz `aggregate.jq` abortar (fail-open — o arquivo existente permanece intocado, o erro fica em `collector.log`). Apague/regenere o artefato para adotar o schema atual.

| Campo | Descrição |
|---|---|
| `identity.userHash` | SHA-256 do e-mail git (minúsculas) — pseudônimo, nunca reversível para relatórios amplos |
| `identity.userDomain` | Domínio do e-mail em claro (ex.: `fiserv.com`) |
| `scope.repository`/`branch`/`jiraKey` | Escopo da métrica |
| `scope.featureKey` | Diretório de feature em `docs/contexts/task/<FEATURE-KEY>/` cuja linha `Branch` corresponde à branch atual — `null` quando não há contexto de task (fail-open) |
| `scope.featureKeySource` | Motivo pelo qual `featureKey` foi (ou não) resolvido: `resolved`/`no-branch`/`no-jira-key`/`no-repo-root`/`no-contexts-dir`/`no-candidate-matched` (schema 3.1, [ADR-0008](adr/0008-fidelidade-marcador-e-turnos-incompletos.md)) — nunca deriva/inventa o valor |
| `scope.branchStartMs`/`scope.branchStartSource` | Epoch ms do nascimento real da branch nesta máquina e a etapa da cascata que o produziu (`reflog`/`first-commit`/`merge-base`/`lookback-cap`/`none`) — janela de elegibilidade do ledger de posse (schema 3.2, [ADR-0009](adr/0009-atribuicao-por-nascimento-de-branch.md)) |
| `totals.promptTokens`/`completionTokens`/`totalTokens` | Tokens consumidos (a partir do schema 3.1, inclui turnos `cancelled`/`error`) |
| `totals.copilotCredits` | Custo total em créditos Copilot da branch/task (a partir do schema 3.1, inclui custo real de turnos que falharam) |
| `totals.wallClockMs` | Tempo total de execução dos turnos |
| `totals.ttftMsP50`/`ttftMsP95` | Tempo até a primeira resposta (mediana/p95) |
| `totals.byTurnState[]` | Discrimina turnos/tokens/créditos por `turnState` (`completed`/`cancelled`/`error`/`unknown`) — schema 3.1, [ADR-0008](adr/0008-fidelidade-marcador-e-turnos-incompletos.md) |
| `window.activeDays` | Dias UTC distintos com atividade, recomputado a cada execução a partir dos turnos |
| `byModel[]` | Tokens, custo e utilização de janela de contexto por modelo |
| `byAgent[]` | Invocações, tokens, duração, desfechos, skills **e créditos Copilot** por agente 1Flow ou modo nativo do VS Code. `agentName` é resolvido por join exato turno↔marcador via `requestId` (ver ADR-0006) com fallback por `modeInfo` (ver ADR-0008) — turnos não atribuíveis por nenhum dos dois somam em um item `agentName: "unknown"` |
| `byAgent[].agentKind` | `"fiserv"` (prefixo `fiserv-`), `"vscode-native"` (`vscode:*` e o subagente `explore`) ou `"unknown"`. Derivado por **allowlist explicita**, nunca por exclusao |
| `byAgent[].attributionSource` | `"turns"` quando há ao menos 1 turno com correlação exata por marcador; `"mode"` (schema 3.1) quando há turnos reais mas **nenhum** correlacionado por marcador (resolvidos via `modeInfo`); `"marker-only"` quando o item existe apenas por citação em marcador, sem turno correlacionado |
| `sessions[].turns[].agentName` | Nome do agente/modo RESOLVIDO por join/span ou fallback de `modeInfo` — `null` quando nenhum dos dois resolveu |
| `sessions[].turns[].turnState` | Estado terminal do turno: `completed`/`cancelled`/`error`/`unknown` (este último também cobre turnos persistidos por coletores anteriores ao schema 3.1) |
| `sessions[].turns[].modeInfo` | Metadados estruturais do modo/agente ativo neste turno (`uriPath`/`uriScheme`/`isBuiltin`/`telemetryModeId`) — nunca conteúdo de instrução |
| `sessions[].endedAt` | Timestamp do último turno da sessão (`completedAt` mais recente), normalizado para ISO 8601 |
| `contextProfile.avgPromptTokenDetailsPct` | Composição média do prompt (instruções de sistema, definições de ferramentas, histórico, anexos) — indicador de desperdício de contexto |
| `sdlc.dodRuns`/`dodApproved`/`gateBlocks` | Adesão ao fluxo de Definition of Done, a partir dos marcadores semânticos |
| `quality.completeness` | `full`, `partial` ou `degraded` — **sempre verificar antes de tirar conclusões** |
| `quality.agentAttribution` | Método predominante de atribuição turno↔agente nesta agregação: `"exact"` (join por `requestId`), `"positional"` (fallback por contagem — ADR-0003), `"none"` (nenhum turno atribuível) |
| `quality.branchMarkerMismatches` | Contagem de marcadores **sem requestId resolvido** cujo `branch=`/`repo=` auto-declarado diverge da agregação atual — residual a partir do schema 3.2 (marcadores com requestId resolvido que divergem são VETADOS antes de chegar aqui, ver `quality.vetoedTurns`/`vetoedMarkers`) |
| `quality.vetoedTurns`/`quality.vetoedMarkers` | Contagem, apenas desta rodada (não cumulativa), de turnos/marcadores excluidos do ledger por um marcador correlacionado declarar `branch=`/`repo=` diferente do atual (schema 3.2, [ADR-0009](adr/0009-atribuicao-por-nascimento-de-branch.md)) |
| `quality.limitationCodes[]` | Limitações conhecidas como **identificadores curtos** — ver a tabela abaixo |
| `blocks[]` | Histórico granular da branch em blocos incrementais ([ADR-0010](adr/0010-blocos-incrementais-por-commit.md)). O coletor **nunca** grava `commitSha`/`committedAt`/`pushedAt` no bloco (não pode conhecer o SHA do próprio commit ainda não criado) — essa vinculação é feita pelo backend ao ler o arquivo de um commit real do GitLab (ver `adr/0011-consolidacao-schema-1-0.md`) |
| `blocks[].blockId`/`sequence` | Identidade estável do bloco (`blk-` + 6 dígitos) e posição monotônica na branch, nunca reutilizada. Chave natural para persistência: `(scope.repository, scope.branch, sequence)` |
| `blocks[].blockOrigin` | Sempre `"collector"` — todo bloco nasce deste gerador, não há mais origem migrada de schema anterior |
| `blocks[].totals.filesTouched`/`linesAdded`/`linesRemoved` | Estatísticas de git **do próprio bloco** via `git diff --cached` no pre-commit |
| `blocks[].contextProfile`/`sdlc` | Perfil de contexto e adesão ao DoD **do bloco**. Antes existiam só no topo, o que fazia o painel exibir o dado da branch inteira mesmo com um commit selecionado |
| `blocks[].codeContributions[]`/`codeContributions[]` | Marcadores AIP (`AIP-<id> \| generated by <modelo>`) detectados no bloco — ver seção "Proveniência de código assistido por IA" acima. `codeContributions[]` no topo é o agregado deduplicado por `id` de todos os blocos |

### Códigos de `quality.limitationCodes[]`

| Código | Significado |
|---|---|
| `no-agent-hooks` | Agent hooks do VS Code desabilitados por policy corporativa — a coleta lê o transcript local, não eventos em tempo real ([ADR-0002](adr/0002-telemetria-sem-agent-hooks.md)) |
| `transcript-unstable` | O formato do transcript de chat não é API estável do VS Code |
| `marker-span-attribution` | Atribuição turno↔agente por span de marcador; trechos ambíguos ficam em `unknown` em vez de adivinhados ([ADR-0007](adr/0007-metricas-granulares-por-commit.md)) |
| `ledger-branch-ownership` | Posse por ledger ancorado no nascimento da branch ([ADR-0009](adr/0009-atribuicao-por-nascimento-de-branch.md)) |
| `multiroot-first-claim` | Em workspace multi-root, o primeiro commit reivindica o turno disputado |
| `max-sessions-cap` | `MAX_SESSIONS` limita quantos transcripts são varridos por rodada |
| `marker-veto-only` | `branch=`/`repo=` no marcador apenas **vetam** posse, nunca a concedem ([ADR-0009](adr/0009-atribuicao-por-nascimento-de-branch.md)) |
| `turn-state-includes-failed` | `totals.*` inclui turnos cancelados/com erro ([ADR-0008](adr/0008-fidelidade-marcador-e-turnos-incompletos.md)) |
| `context-utilization-overflow` | **Condicional** — ao menos um modelo reportou utilização de contexto acima de 100% (`byModel[].contextOverflow`) |

**Schema 1.0 é o único contrato aceito** (`adr/0011-consolidacao-schema-1-0.md`) — não existe migração de `commits[]`/`pending`/`sessions[]` no topo nem de qualquer schema histórico (2.x/3.x/4.0/5.0). Um artefato commitado com `schemaVersion` diferente de `"1.0"` faz a agregação abortar em vez de converter silenciosamente.

Schema completo: `.github/hooks/usage-telemetry/schema/1flow-usage-metrics.schema.json`.

## Limitações conhecidas

- **Agent hooks do VS Code estão desabilitados por policy corporativa** (`ChatHooks` → `chat.useHooks=false`) em ambientes Fiserv — por isso não são usados; ver [ADR-0002](adr/0002-telemetria-sem-agent-hooks.md). A partir do schema 2.0, os campos que dependiam deles foram **removidos** (não mantidos zerados) — ver [ADR-0003](adr/0003-schema-metricas-1flow-v2.md)
- **`byAgent[].copilotCredits` e `sessions[].turns[].agentName` usam join exato por `requestId` com atribuição por span** (ver [ADR-0006](adr/0006-correlacao-marcador-turno-por-requestid.md), que emenda a heurística posicional original da ADR-0003). Um marcador reivindicado antes da adoção do join exato e cujo transcript local já não existe mais para reextração faz a sessão inteira cair no fallback por contagem (`quality.agentAttribution="positional"`). Turnos sem nenhum marcador correlacionável ficam em `agentName: "unknown"` — o dado nunca é adivinhado (o total em `totals.copilotCredits` permanece correto e completo em qualquer caso)
- O formato do transcript de chat do VS Code (`chatSessions/<id>.jsonl`) **não é uma API estável** — pode mudar em atualizações futuras; o coletor degrada graciosamente (`quality.completeness`) quando o formato não é reconhecido
- **Sessões sem transcript local não são corrigidas retroativamente**: a reextração de `requestId` (item de retroatividade da ADR-0006) só é possível enquanto o arquivo `chatSessions/<id>.jsonl` ainda existir na máquina do desenvolvedor — se ele já foi rotacionado/apagado pelo VS Code, o marcador permanece sem `requestId` e a sessão usa o fallback posicional indefinidamente
- **Atribuição por ledger de posse**: turnos/marcadores anteriores ao primeiro commit após a adoção desta versão não são atribuídos retroativamente a nenhuma branch (proteção anti-retroativo — evita despejar meses de histórico local na primeira branch que commitar)
- **Multi-root**: uma sessão de chat que toca mais de um repositório do workspace tem seus turnos atribuídos ao repositório cujo commit reivindicar primeiro; se o marcador semântico declarar `repo=` (schema 3.1), esse rótulo pode desempatar por `requestId` — sem ele, o comportamento é o mesmo de antes
- **Copilot CLI** tem cobertura parcial — não testado nesta iteração (ver alternativas na ADR-0002)
- Requer `jq` e, para resolução de workspace multi-root e extração de marcadores, um interpretador Python funcional (`python3`/`python`/`py -3` no Windows) — sem eles, a coleta degrada graciosamente
- **`totals.*` inclui, a partir do schema 3.1, o custo de turnos `cancelled`/`error`** (ver [ADR-0008](adr/0008-fidelidade-marcador-e-turnos-incompletos.md)) — não é diretamente comparável, numericamente, com artefatos commitados antes desta versão. Turnos persistidos por coletores anteriores não têm `turnState`/`modeInfo` e caem em `"unknown"`, sem correção retroativa possível
- **Janela de nascimento da branch (`scope.branchStartMs`/`branchStartSource`) usa uma cascata desde o schema 3.2** (reflog local -> primeiro commit exclusivo -> merge-base -> teto de lookback `ONEFLOW_CLAIM_MAX_LOOKBACK_H`, default 48h — ver [ADR-0009](adr/0009-atribuicao-por-nascimento-de-branch.md)), substituindo a âncora anterior (apenas a data do commit do merge-base), que podia superatribuir turnos de dias/semanas antes do trabalho real começar
- **`branch=`/`repo=` do marcador passam a VETAR (nunca conceder) a posse de um turno específico** quando divergem do branch/repo atuais, desde o schema 3.2 — um marcador sem `requestId` que declara outra branch ou repositório é ignorado, sem descartar os demais turnos da sessão
- **Ledgers contaminados por versões anteriores à ADR-0009 não são corrigidos automaticamente** — requer execução manual de `repair-claims.sh` (ver seção "Reparo do ledger de posse" acima)

## Referências

- [ADR-0001 — Telemetria de Uso de IA no 1Flow Framework](adr/0001-1flow-ai-usage-telemetry.md) (proposta original, mecanismo de coleta superseded)
- [ADR-0002 — Telemetria sem Agent Hooks](adr/0002-telemetria-sem-agent-hooks.md) (arquitetura atual)
- [ADR-0003 — Schema de Métricas 1Flow v2](adr/0003-schema-metricas-1flow-v2.md) (créditos por agente, correlação turno↔marcador e limpeza de campos mortos)
- [ADR-0004 — Layout Portável Self-Contained](adr/0004-layout-portavel-self-contained.md) (consolidação de código, doc e ADRs sob este diretório)
- [ADR-0005 — Telemetria Habilitada por Padrão](adr/0005-telemetria-habilitada-por-padrao.md) (inversão opt-in → opt-out)
- [ADR-0006 — Correlação Turno↔Marcador por requestId](adr/0006-correlacao-marcador-turno-por-requestid.md) (emenda à ADR-0003: join exato por requestId + atribuição por span)
- [ADR-0007 — Métricas Granulares por Commit](adr/0007-metricas-granulares-por-commit.md) (schema 3.0: `commits[]`/`pending`, janela merge-base no ledger de posse)
- [ADR-0008 — Fidelidade do Marcador Semântico e Captura de Turnos Incompletos](adr/0008-fidelidade-marcador-e-turnos-incompletos.md) (schema 3.1: `branch=`/`repo=` no marcador, `turnState`/`totals.byTurnState`, resolução de agente/modo via `modeInfo`, `scope.featureKeySource`)
- [ADR-0009 — Nascimento Real da Branch e Veto por Branch/Repo no Ledger de Posse](adr/0009-atribuicao-por-nascimento-de-branch.md) (schema 3.2: cascata reflog/first-commit/merge-base/teto de lookback, veto por `branch=`/`repo=`, posse de marcador por `requestId`, `repair-claims.sh`)
- `.github/instructions/ai-usage-telemetry.instructions.md` — protocolo do marcador semântico
- `.github/skills/ai-usage-analysis/SKILL.md` — como analisar os dados coletados
- `.github/hooks/usage-telemetry/` — implementação dos coletores (`aggregate.sh`, `extract-usage.sh`, `claims.jq`, `pre-commit-step.sh`)
- `.github/hooks/usage-telemetry/test-aggregate.sh` — suíte de testes de regressão
