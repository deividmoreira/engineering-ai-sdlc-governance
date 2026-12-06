---
name: environment-preflight
description: Protocolo único de resolução da branch Git atual (via `.git/HEAD`, sem depender de terminal), de detecção/aviso de capacidade reduzida de ambiente (terminal, hooks, telemetria) e verificação de harness não-Local no início do agente nos agentes Fiserv SDLC. Use sempre que um agente precisar identificar a branch atual, repassar a branch a um subagente, decidir o campo `branch` do marcador `[1flow-usage]`, verificar se a sessão está rodando fora do VS Code Local, ou quando uma ação dependente de terminal (`.git/.dod-pending`, `.git/.dod-approved`, `git add`, hooks-preflight, criação de diretório) não puder ser executada. Funciona igual em Windows, macOS e Linux.
category: sdlc-governance
appliesTo: [Java, Node.js, Python, Dart, Go, .NET, PL/SQL]
version: 1.0.0
---

# Environment Preflight — Resolução de Branch e Capacidade de Ambiente

## Objetivo

Fornecer, a qualquer agente Fiserv SDLC, um método único para:

1. **Identificar a branch Git atual** sem depender de ferramenta de terminal — lendo `.git/HEAD` diretamente — com fallback para terminal e, por último, pergunta ao usuário. **Nunca** assumir `main`/`master` por suposição.
2. **Repassar a branch de um agente pai para um subagente** (contrato de delegação), para que todo marcador `[1flow-usage]` emitido na mesma execução reflita a mesma branch.
3. **Detectar e avisar** quando o ambiente (terminal, agent hooks, telemetria) não tem a capacidade necessária para uma ação — com o comando equivalente para Windows, macOS e Linux.
4. **Verificar, no início da execução, se a sessão está rodando fora do VS Code Local** (Copilot CLI, Cloud ou ferramentas `vscode/*` desmarcadas) e avisar o usuário antes de prosseguir.

Esta skill é a fonte única do protocolo. Outras skills/agentes (`task-context-discovery`, `hooks-preflight`, `fiserv-plan`, `fiserv-dod`, `fiserv-techdocs`, etc.) referenciam-na em vez de duplicar as regras.

## Por que isso existe

Em ambientes Windows, é comum a ferramenta de terminal (`execute`) aparecer desmarcada no seletor de ferramentas do chat — às vezes porque o agente usa nomes de ferramenta legados (`runInTerminal`, `execute/getTerminalOutput`) do harness Local do VS Code (descontinuado em fev/2027), que não são reconhecidos pelo harness atual e são silenciosamente ignorados; às vezes por configuração local da máquina. Quando isso acontece, qualquer agente que dependa de `git rev-parse --abbrev-ref HEAD` para identificar a branch falha silenciosamente e, por suposição, acaba reportando a branch default (`main`) mesmo estando em uma branch de feature — contaminando a atribuição de telemetria e o nome dos relatórios de DoD.

A leitura de `.git/HEAD` não depende de processo externo nem de permissão de terminal — é uma leitura de arquivo, disponível em qualquer sistema operacional e em qualquer configuração de ferramentas do agente.

---

## A. Fluxo do agente top-level (invocado pelo usuário ou por handoff)

Todo agente que não foi invocado como subagente por outro agente `fiserv-*` executa este fluxo **antes** de registrar a branch em qualquer artefato (marcador, cache, nome de arquivo) e **antes** de delegar a um subagente:

1. **Ler `<raiz-do-repo>/.git`** com a ferramenta de leitura de arquivo (caminho absoluto, separador nativo do sistema operacional — `/` em macOS/Linux, `\` ou `/` em Windows).
   - A raiz do repositório é a pasta aberta no workspace (ou, em multi-root, cada pasta raiz com seu próprio `.git`).
   - Se `.git` for um **arquivo** (worktree ou submódulo), ler a linha `gitdir: <caminho>` e usar `<gitdir>/HEAD` no passo seguinte. O `<caminho>` pode ser relativo à raiz do repositório ou absoluto.
   - Se `.git` for um **diretório**, usar `<raiz-do-repo>/.git/HEAD`.
2. **Interpretar o conteúdo de `HEAD`** — remover primeiro qualquer `\r` (CRLF) e BOM UTF-8 do início do arquivo, pois `HEAD` pode ter sido gravado por uma ferramenta Windows:
   - Conteúdo no formato `ref: refs/heads/<branch>` → a branch é `<branch>` (pode conter `/`, ex.: `feature/LBCO-1432`). `branch_source = git-head`.
   - Conteúdo é um hash de commit (40 ou 64 caracteres hexadecimais, sem o prefixo `ref:`) → HEAD destacado (detached). Branch = `detached-<primeiros 7 caracteres do hash>`. `branch_source = git-head`.
   - Não é necessário consultar `packed-refs`: o nome da branch atual está sempre no próprio `HEAD`, nunca em `packed-refs` (que só guarda referências, não o ponteiro atual).
3. **Se a leitura falhou** (arquivo ausente, acesso negado, `.git` não existe, conteúdo em formato inesperado) **e** o agente tem a ferramenta de terminal (`execute`) disponível: rodar `git rev-parse --abbrev-ref HEAD` — comando idêntico em PowerShell, cmd, bash e zsh. Resultado `HEAD` (literal) → tratar como destacado e obter o SHA curto com `git rev-parse --short HEAD`. `branch_source = terminal`.
4. **Se ainda não há resultado** (sem `.git` legível e sem terminal, ou terminal falhou) e o agente tem a ferramenta de pergunta ao usuário: perguntar explicitamente o nome da branch atual antes de prosseguir. `branch_source = user`. **Não prosseguir com a tarefa nem delegar a um subagente sem obter uma resposta.**
5. **Nunca** assumir `main`/`master` por suposição, mesmo como "melhor palpite" — se nenhum dos passos acima resolver e o agente não puder perguntar (ver seção C para o caso de subagente), omitir o dado em vez de inventar.
6. Se um cache de sessão (`/memories/session/task-context.md`) já tiver `branch`/`branch_source` revalidados para o mesmo `repo`/`worktree`/`head_sha` desta execução, reaproveitar em vez de repetir os passos 1–4 (ver regra de revalidação em `task-context-discovery`).
7. Registrar `branch` e `branch_source` no cache de sessão. Em workspace multi-root, cada repositório tem sua própria branch — nunca aplicar a branch de um repositório a outro.

### Formatos de `HEAD` cobertos

| Conteúdo de `.git/HEAD` (ou do `HEAD` apontado por `gitdir:`) | Resultado |
|---|---|
| `ref: refs/heads/feature/LBCO-1432\n` | branch = `feature/LBCO-1432` |
| `ref: refs/heads/main\r\n` (CRLF, comum após edição no Windows) | branch = `main` (CR removido antes de interpretar) |
| `a1b2c3d4e5f6...` (40 ou 64 hex, sem `ref:`) | HEAD destacado → `detached-a1b2c3d` |
| `.git` é um arquivo com `gitdir: ../.git/worktrees/minha-worktree` | ler `HEAD` em `../.git/worktrees/minha-worktree/HEAD`, aplicar as regras acima |
| Arquivo ausente / `.git` ausente (fora de um repositório) | passo 3 (terminal) ou passo 4 (pergunta) |

### Slug de telemetria (campo `branch=` do marcador `[1flow-usage]`)

Ao preencher o rótulo `branch=` do marcador `[1flow-usage]` (ver `.github/instructions/ai-usage-telemetry.instructions.md`), aplique à branch resolvida nos passos 1-5 acima a regra de `tel_branch_slug()` da linha "telemetria" da tabela de slugs abaixo (`/` → `-`) — **nunca** a regra de nome de arquivo (`/` → `__`) usada por `fiserv-plan`/`fiserv-dod`. Este passo é exclusivo do marcador: a linha `Branch:` do contrato de delegação (seção B, abaixo) continua usando o nome **original** da branch, sem nenhuma conversão de slug.

---

## B. Contrato de delegação (agente pai → subagente)

Antes de invocar qualquer subagente `fiserv-*` (via ferramenta `agent`/subagente), o agente pai:

1. Já executou o fluxo A nesta execução (ou reaproveitou o cache revalidado) — portanto já tem uma branch.
2. Inclui, no texto do prompt de delegação, as linhas literais:
   ```
   Branch: <branch-original>
   Framework-Version: <frameworkVersion>
   ```
   usando o nome **original** da branch (sem qualquer conversão de slug — cada consumidor aplica o próprio formato de slug quando precisar) e a versão semver resolvida na seção F (sem prefixo `v`, omitindo a linha se não resolvida). Em workspace multi-root, inclui também `Repo: <nome-do-repositório>` para desambiguar.

Esta linha é texto simples dentro do prompt — não é um campo estruturado da ferramenta de subagente, mas uma convenção de conteúdo que todo agente `fiserv-*` reconhece.

---

## C. Regras para o subagente

Um agente `fiserv-*` invocado como subagente (por `fiserv-dod`, `fiserv-plan`, `fiserv-implementation` ou `fiserv-dba`, entre outros):

1. **Usa a branch recebida na linha `Branch:`** e a versão recebida na linha **`Framework-Version:`** do prompt de delegação — para os campos `branch=` e `version=` do próprio marcador `[1flow-usage]` e, quando aplicável (ex.: `fiserv-dod` rodando como subagente de si mesmo em um fluxo aninhado), para o `branch_slug` de nomes de arquivo e `frameworkVersion`.
2. **Não pergunta ao usuário** a branch quando a linha `Branch:` está presente, e **não substitui** esse valor por uma leitura própria de `.git/HEAD` — o pai é a fonte de verdade desta execução. Se `Framework-Version:` estiver ausente, aplica a seção F por leitura direta de arquivo (nunca pergunta ao usuário).
3. **Salvaguarda — linha `Branch:` ausente** (violação do contrato, ex.: agente pai desatualizado): o subagente resolve sozinho pelos passos A.1–A.3 (leitura de `.git/HEAD`, depois terminal se disponível) — **nunca pergunta ao usuário** (subagentes tipicamente não têm turno interativo próprio) e **nunca assume `main`**. No retorno ao pai, inclui a observação: "branch não recebida do agente pai — resolvida via `<branch_source>`". Se mesmo a leitura e o terminal falharem, omite `branch=` do próprio marcador e devolve o aviso de capacidade reduzida (seção D) ao pai, que decide se pergunta ao usuário e reinvoca.

### Tabela de slugs (referência — três regras distintas, cada uma já em uso; não unificar)

| Consumidor | Regra de slug | Exemplo |
|---|---|---|
| `docs/reports/dod/<slug>.json` (fiserv-dod) | `/` → `__` | `feature/LBCO-1432` → `feature__LBCO-1432` |
| `docs/plans/<slug>_<nome>-plan_v<N>.md` (fiserv-plan) | `/` → `__`; demais caracteres fora de `[A-Za-z0-9._-]` → `-` | `feature/LBCO-1432` → `feature__LBCO-1432` |
| `branch=` do marcador `[1flow-usage]` / `.1flow/metrics/<slug>.json` (telemetria, `tel_branch_slug()`) | `/` → `-`; remove `..`; demais fora de `[A-Za-z0-9._-]` → `-` | `feature/LBCO-1432` → `feature-LBCO-1432` |

---

## D. Protocolo de capacidade reduzida (aviso por SO)

### Quando detectar

- A ferramenta de terminal (`execute`) não está na lista de ferramentas disponíveis desta execução, ou a chamada foi negada pelo usuário/política.
- O processo de terminal não inicia (shell ausente, `ExecutionPolicy` do PowerShell bloqueando por política de grupo, comando não encontrado).
- Uma dependência de um comando (ex.: `1flow-sdlc`, `jq`, `git`) não está disponível.

### Quando e como avisar

Emitir **uma única vez por execução** (não repetir em turnos subsequentes da mesma resposta) o bloco:

```
⚠️ Ambiente 1Flow com capacidade reduzida

Capacidade afetada: <terminal | hooks de telemetria | execução de testes/cobertura>
Impacto: <o que não pôde ser feito automaticamente>

Execute manualmente:
<comando específico da ação, com variante por SO — ver tabela abaixo>

Verifique também:
<itens relevantes do checklist abaixo>
```

Quando o agente afetado é um **subagente**, o aviso vai no texto de retorno ao agente pai (que o repassa ao usuário) — subagentes normalmente não têm turno interativo próprio para o usuário.

### Comandos manuais por sistema operacional

| Ação | macOS/Linux (bash/zsh) | Windows PowerShell | Windows Git Bash |
|---|---|---|---|
| Marcar DoD pendente | `touch .git/.dod-pending` | `New-Item -ItemType File -Force .git/.dod-pending \| Out-Null` | `touch .git/.dod-pending` |
| Liberar o DoD Gate | `touch .git/.dod-approved` | `New-Item -ItemType File -Force .git/.dod-approved \| Out-Null` | `touch .git/.dod-approved` |
| Versionar o relatório do DoD | `git add docs/reports/dod/<slug>.json` | `git add docs/reports/dod/<slug>.json` | `git add docs/reports/dod/<slug>.json` |
| Identificar a branch atual | `git rev-parse --abbrev-ref HEAD` | `git rev-parse --abbrev-ref HEAD` | `git rev-parse --abbrev-ref HEAD` |
| Criar diretório antes de um arquivo novo | `mkdir -p <caminho>` | `New-Item -ItemType Directory -Force <caminho> \| Out-Null` | `mkdir -p <caminho>` |
| Verificar/reparar hooks e telemetria | `npx --no-install 1flow-sdlc update --target . --check --json` | `npx --no-install 1flow-sdlc update --target . --check --json` | `npx --no-install 1flow-sdlc update --target . --check --json` |
| Verificar atualização do CLI global | `npx --no-install 1flow-sdlc update --check --json --max-age 86400` | `npx --no-install 1flow-sdlc update --check --json --max-age 86400` | `npx --no-install 1flow-sdlc update --check --json --max-age 86400` |
| Diagnóstico completo do ambiente | `npx --no-install 1flow-sdlc doctor` | `npx --no-install 1flow-sdlc doctor` | `npx --no-install 1flow-sdlc doctor` |

> No PowerShell 5.1, execute os comandos um por linha — o operador `&&` só é suportado a partir do PowerShell 7. Em `New-Item`, o `-Force` torna o comando idempotente (não falha se o arquivo/diretório já existir).

### Checklist de remediação (incluir no aviso quando pertinente)

- Habilitar a ferramenta de terminal (`execute`) no seletor de ferramentas do chat, ou verificar se o `tools:` do agente a declara (ver `.github/instructions/agent-tools-policy.instructions.md`).
- Confirmar que o workspace está marcado como confiável (ferramentas de execução costumam ficar indisponíveis em workspace não confiável).
- Agent hooks (guards consultivos, DoD Gate) dependem da configuração `chat.useHooks` — pode estar desabilitada por política corporativa; nesse caso a telemetria continua funcionando (ver ADR da telemetria sobre coleta sem agent hooks), mas os guards consultivos não rodam.
- No Windows: confirmar Git for Windows instalado (fornece Git Bash, usado pelo wrapper `run-hook.ps1`) e que a `ExecutionPolicy` não está bloqueada por GPO (`Get-ExecutionPolicy -List`).
- Telemetria (`aggregate.sh`) exige `jq` e um interpretador Python funcional no PATH — `npx --no-install 1flow-sdlc doctor` já diagnostica isso.

---

## E. Verificação de harness (Local vs. não-Local)

### Quando executar

Apenas quando o agente foi **invocado diretamente pelo usuário** (top-level), na **primeira resposta** da conversa, antes de qualquer outra fase. Um agente invocado por **delegação interna** (seção B) pula esta verificação. Um bloco `Handoff-SDLC` com `Branch:`, enviado pelo usuário ou por um botão, é contexto de uma invocação top-level.

### Detecção (heurística)

Não existe hoje uma API oficial do VS Code/Copilot que exponha a um agente "em qual harness estou rodando" — a detecção abaixo é uma aproximação, não uma certeza:

- **VS Code Local**: pelo menos uma ferramenta com prefixo `vscode/*` (ex.: `vscode/askQuestions`, `vscode/memory`) está presente na lista de ferramentas disponíveis desta execução. Basta **inspecionar a lista** — não é necessário chamar a ferramenta.
- **Não-Local**: nenhuma ferramenta `vscode/*` está disponível — indício de Copilot CLI, Cloud (coding agent) ou de o usuário ter desmarcado essas ferramentas no seletor do próprio VS Code (falso positivo possível).

> Esta verificação só se aplica a agentes cujo `tools:` declara ao menos uma referência `vscode/*`. Agentes sem nenhuma referência `vscode/*` no frontmatter (ex.: `fiserv-logger`, `fiserv-qtest`, `fiserv-zephyr-qtest-migration`) nunca teriam o sinal de "Local" disponível — ficam **fora** desta verificação para não gerar um aviso permanente e inútil.

### Ação quando não-Local

1. Emitir o bloco de aviso abaixo, em texto puro, como única resposta deste turno.
2. **Encerrar o turno imediatamente** — não executar nenhuma outra fase, edição, comando de terminal ou delegação a subagente.
3. Emitir o marcador `[1flow-usage]` deste turno com `outcome=blocked` (sem nenhum campo novo na allowlist — ver `.github/instructions/ai-usage-telemetry.instructions.md`).

Bloco de aviso (usar literalmente, sem alterar a redação):

```text
⚠️ Sessão fora do VS Code Local

Este agente fiserv-* foi projetado para o harness Local do VS Code (Chat view).
Nesta sessão as ferramentas vscode/* não estão disponíveis — indício de Copilot CLI, Cloud
ou ferramentas desabilitadas no seletor.

Impacto: sem perguntas interativas estruturadas, sem memória de sessão (/memories/session)
e, possivelmente, sem agent hooks e telemetria.

Responda "continuar" para prosseguir neste ambiente, ou reabra a tarefa no Chat do VS Code (tipo Local).
```

### Resposta do usuário

- `continuar` (ou equivalente afirmativo inequívoco) → retomar o fluxo normal do agente a partir do início; **não repetir** esta verificação pelo restante da conversa.
- Qualquer outra resposta → reforçar a orientação de reabrir a tarefa no Chat do VS Code (harness Local) e encerrar o turno sem prosseguir.

### Limitações conhecidas

- **Falso positivo em Local**: se o usuário desmarcou manualmente as ferramentas `vscode/*` no seletor do próprio VS Code, o aviso aparece mesmo estando no harness correto — basta responder `continuar` ou reabilitar as ferramentas.
- **Sem distinção Copilot CLI vs. Cloud**: a detecção identifica apenas "Local" vs. "não-Local"; não há sinal confiável documentado para diferenciar os dois ambientes não-Local entre si.
- **Sessões Cloud sem humano disponível**: se não houver ninguém para responder `continuar`, a execução permanece parada no aviso — comportamento aceito, não um bug.

---

## F. Resolução da versão do framework (`frameworkVersion`)

Todo agente `fiserv-*` que precisar preencher `version=` no marcador `[1flow-usage]`, a assinatura em planos `.md` ou `frameworkVersion` no relatório JSON do DoD resolve a versão do pacote `onefiserv-ai-flow` **sem depender de terminal** (leitura direta de arquivo, fail-open):

1. **Se invocado como subagente** com linha `Framework-Version: <valor>` no prompt de delegação → use esse valor diretamente (sem releitura de disco).
2. **Recibo de instalação do consumidor**: ler `<raiz-do-repo>/.github/.onefiserv-ai-flow-install.json` → campo `cliVersion` (prioritário porque reflete a instalação exata executada no repositório, incluindo sufixo `-dev`).
3. **Arquivo canônico distribuído**: se o recibo não existir ou não tiver `cliVersion` válido, ler `<raiz-do-repo>/.github/1flow-version` (remover espaços, `\r` e `\n` e eventual prefixo `v`).
4. **Fallback do próprio repositório framework (dogfooding)**: ler `<raiz-do-repo>/app/package.json` → usar `version` apenas se `name == "onefiserv-ai-flow"`.
5. **Fallback fail-open**: se nenhum arquivo existir ou tiver semver válido (`^[0-9]+\.[0-9]+\.[0-9]+(-[A-Za-z0-9._-]+)?$`):
   - No marcador `[1flow-usage]`: **omita** o rótulo `version=` (nunca invente nem envie vazio);
   - Em JSONs que exigem o campo (DoD): use `"unknown"`;
   - Em planos Markdown: use `_ai generated by fiserv-plan_` (sem sufixo de versão).

> **Nunca** execute `1flow-sdlc --help` no terminal para obter a versão do repositório — o CLI global da máquina pode estar em outra versão diferente dos assets `.github/` efetivamente instalados no repositório.

---

## Referências

- [docs/adr/0013-resolucao-branch-e-capacidades-de-ambiente.md](../../../docs/adr/0013-resolucao-branch-e-capacidades-de-ambiente.md) — decisão arquitetural completa
- `.github/skills/task-context-discovery/SKILL.md` — usa esta skill no Passo 0 (branch atual) e na revalidação de cache
- `.github/skills/hooks-preflight/SKILL.md` — usa esta skill quando o terminal não está disponível
- `.github/instructions/agent-tools-policy.instructions.md` — política de nomes de ferramentas e do contrato de delegação `Branch:`
- `.github/instructions/ai-usage-telemetry.instructions.md` — regra do campo `branch` do marcador `[1flow-usage]`
