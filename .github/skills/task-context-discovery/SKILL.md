---
name: task-context-discovery
description: Protocolo de descoberta e uso do arquivo de contexto de task vinculado à branch atual, cache multi-root e checkpoint durável entre sessões. Use como fallback quando o hook `session-start.sh` não rodou (Copilot CLI sem hooks, worktree sem .git, sessão iniciada antes do checkout), quando precisar explicar/depurar o algoritmo de descoberta, ou ao criar/atualizar o checkpoint de uma task.
category: sdlc-governance
appliesTo: [Java, Node.js, Python, Dart, Go, .NET]
version: 2.2.0
---

# Task Context Discovery — Protocolo de Descoberta Automática

## Visão Geral

Ao iniciar qualquer tarefa, determine primeiro a chave Jira (explícita ou extraída da branch) e tente a consulta ao vivo (`1flow-sdlc jira issue`) — **somente quando essa consulta não for possível ou não retornar resultado**, execute o algoritmo de descoberta abaixo como fallback final para localizar o arquivo de contexto correspondente à branch atual (`docs/contexts/task/<FEATURE-KEY>/<TASK-KEY>-task.context.md`). Este arquivo é gerado automaticamente pelo backend (`GitLabController` + `TaskContextCommitService`) ao criar a branch de task e contém os requisitos, critérios de aceite e cenários de teste.

O hook `SessionStart` (`.github/hooks/task-context/session-start.sh`) executa este protocolo automaticamente ao iniciar a sessão. Quando não rodou (Copilot CLI sem hooks, worktree sem `.git`, sessão iniciada antes do checkout), use as instruções abaixo como **fallback**.

**Fail-open garantido**: ausência de arquivo, sem `git`, HEAD destacado, sem `docs/contexts/`, arquivo malformado, seções ausentes, ambiguidade não resolvida → seguir normalmente, sem erro e sem bloquear nenhum gate.

---

## Precedência com contexto Jira sob demanda (`1flow-sdlc jira issue`)

O CLI do framework expõe `1flow-sdlc jira issue <jira-id>` (ver ADR-0006 e ADR-0007), que consulta **somente a issue solicitada** no `fiserv-core-jira` sem exigir o arquivo de contexto versionado. A consulta ao vivo é sempre a **primeira tentativa**; o arquivo de contexto local é o **fallback final**, buscado por último:

1. **Determinar a chave Jira**: (a) informada explicitamente pelo usuário/task nesta conversa, ou (b) extraída do nome da branch atual pelo algoritmo abaixo (Passo 1) — convenção prefixo-agnóstica `<qualquer-prefixo>/<CHAVE-JIRA>[-slug]`, ex.: `feature/LBCO-1231`, `release/LBCO-1231`.
2. **Consulta ao vivo primeiro**: se uma chave foi determinada por qualquer uma das duas vias, consultar via `1flow-sdlc jira issue <chave> --refresh --json` (executar o binário diretamente) no início da fase (plan/implementation/dod). Usar `npx --no-install 1flow-sdlc jira issue <chave> --refresh --json` **somente como fallback**, quando o shell reportar `comando não encontrado` para a forma direta (típico de instalação apenas local via `--save-dev`, sem `node_modules/.bin` no PATH) — **nunca usar `npx` como primeira tentativa**: o forwarding de subcomandos de duas palavras (`jira issue`) é instável em algumas versões de `npx`, retornando erro de comando inválido mesmo com o CLI corretamente instalado (global ou local). `--no-install` continua obrigatório no fallback, para nunca baixar o pacote do registry sem aprovação explícita. Dentro da mesma fase, chamadas subsequentes podem omitir `--refresh`. Sucesso (em qualquer uma das duas formas) → usar este resultado, sem necessidade de buscar o arquivo local.
3. **Arquivo de contexto local como fallback final**: executar o algoritmo de descoberta por arquivo (Níveis 1–3) **somente se** o passo 2 não produziu resultado (sem chave determinável, CLI/terminal/`npx` indisponível ou binário não resolvido, ou falha de consulta sem cache aproveitável) — indisponibilidade do binário é tratada como indisponibilidade de ferramenta, nunca como divergência de contexto.
4. **Fallback fail-open**: se nem a consulta ao vivo nem o arquivo local produzirem resultado, seguir com o contexto fornecido pelo usuário.

O resultado da consulta Jira (envelope com `source`, `fetchedAt`, `freshness`, `contentHash`, `ageSeconds`, `revalidated`) é mantido apenas em cache local não versionado (`~/.onefiserv-ai-flow/jira-cache/`) — nunca substitui o checkpoint durável nem o arquivo de contexto versionado, e uma mudança de `contentHash` em relação a uma baseline já aprovada deve ser reportada ao usuário para realinhamento, nunca aplicada automaticamente ao escopo.

### Política de frescor por etapa (ADR-0007)

O CLI suprime a chamada de rede quando o cache local está dentro do TTL (15 min por padrão) — o cache **não** sabe em que etapa do fluxo SDLC o agente está; essa decisão é do agente:

- **No início de cada etapa** (`fiserv-plan`, `fiserv-implementation`, `fiserv-dod`), consulte com `--refresh` para forçar revalidação contra o Jira, mesmo que exista cache fresco. Isso evita que um gate julgue contra critérios de aceite desatualizados.
- **Dentro da mesma etapa**, chamadas subsequentes podem omitir `--refresh` e aceitar o cache fresco — reduz chamadas redundantes sem reabrir a janela de drift.
- Use `--max-age <segundos>` quando quiser uma janela de frescor diferente do padrão para uma consulta específica.
- Sempre verifique o campo `revalidated` no envelope: `false` significa que **esta execução** não tentou contato de rede (o resultado veio de um cache já fresco); `true` significa que houve tentativa real de rede nesta chamada, mesmo que o resultado final tenha vindo do cache por contingência (circuito aberto ou falha).
- Se a chamada retornar `freshness: "stale"` (fallback de contingência) e não houver como revalidar, avise o usuário e **não afirme** validação contra critérios atuais; `fiserv-dod` não aprova com base em contexto não revalidado nesta execução.

### Metadados de sessão da última consulta Jira

Após consultar `1flow-sdlc jira issue`, o agente pode registrar em `/memories/session/jira-context.md` **apenas metadados** (nunca o conteúdo da issue, descrição ou dados de usuário):

```
repo: onefiserv-flow-framework
worktree: /caminho/absoluto/para/o/repo
branch: feature/cli-jira-issue-context
jiraKey: PROJ-123
source: live
fetchedAt: 2026-09-23T12:00:00.000Z
contentHash: <hash>
revalidated: true
```

Regras: mesma revalidação de identidade do cache multi-root (Cache de Sessão abaixo) — divergência de `repo`/`worktree`/`branch` invalida o registro e exige nova consulta. Nunca persistir `summary`, `description` ou qualquer campo de texto livre da issue nesse arquivo. Ausência do arquivo é fail-open normal, não bloqueia nenhum gate.

---

## Tabela de Âncoras e Confiabilidade

O arquivo de contexto contém 5 âncoras redundantes — cada uma com confiabilidade diferente:

| Posição | Exemplo | Papel |
|---|---|---|
| Diretório pai | `docs/contexts/task/LBCO-79060/` | Feature key — contexto adicional |
| Nome do arquivo | `LBCO-927-task.context.md` | **Índice barato** (filtro de performance, sem I/O de conteúdo) |
| Título H1 | `# [LBCO-927]` | Informativo — editável pelo usuário |
| Campo `Story/Task` | `LBCO-927 · TASK-006` | Informativo — editável pelo usuário |
| Linha `- **Branch:**` | `` - **Branch:** `feature/LBCO-927` `` | **Autoridade de aprovação** — único campo que reflete o estado real do repo |

**Regra de ouro**: o nome do arquivo *encontra* candidatos rapidamente; a linha `Branch` *aprova* o uso. Nome nunca aprova sozinho. `Story/Task` e título H1 são informativos e **nunca** aprovam o uso.

---

## Algoritmo de Descoberta (3 Níveis)

### Passo 0 — Branch atual
Resolva pelo protocolo de `.github/skills/environment-preflight/SKILL.md`: agente top-level lê `.git/HEAD` (sem terminal), com fallback para `git rev-parse --abbrev-ref HEAD` e, por último, pergunta ao usuário; agente invocado como subagente usa a branch recebida na linha `Branch:` do prompt de delegação do pai.
- Sem branch resolvida (nenhum método aplicável) ou HEAD destacado fora de uma task identificável → **encerrar silenciosamente** (fail-open)

### Passo 1 — Extrair chave Jira da branch
- Aplicar regex `[A-Z][A-Z0-9]+-[0-9]+` sobre o nome da branch, capturando a **última ocorrência**
- Convenção prefixo-agnóstica: `<qualquer-prefixo>/<CHAVE-JIRA>[-slug]` — o texto antes da `/` não importa para a extração
- Exemplos: `feature/LBCO-927` → `LBCO-927`; `release/LBCO-1231` → `LBCO-1231`; `bugfix/MYPROJ-123-fix-login` → `MYPROJ-123`
- Sem chave Jira identificável → pular direto ao **Nível 3**

### Nível 1 — Busca por nome de arquivo (sem I/O de conteúdo)
```bash
find docs/contexts/task -maxdepth 2 -type f -name "<KEY>-task.context.md"
```
- Custo: O(entradas do diretório), independente do tamanho dos arquivos — escala com centenas de arquivos
- Se `docs/contexts/task/` não existir → pular ao **Nível 3**

### Passo 3 — Validação de conteúdo (apenas nos candidatos do Nível 1)
```bash
head -30 "<arquivo>" | grep -Fq -- "- **Branch:** \`<branch>\`"
```
- Match exato e literal (`-F`): branch jamais interpolada em regex (prevenção de injeção)
- Match → **APROVADO com confiança alta**
- Sem match → candidato vai ao **Nível 2**

### Passo 4 — Desempate: arquivo mais recente
Se houver 2 ou mais aprovados no Nível 1:
```bash
# Preferir data do último commit (portável macOS e Linux)
git log -1 --format=%ct -- "<arquivo>"
# Fallback (arquivo não versionado)
ls -t "<arquivo1>" "<arquivo2>" | head -1
```
- ⚠️ **Proibido usar `stat`** — flags divergem entre macOS (`-f %m`) e Linux (`-c %Y`)
- Usar o mais recente e reportar os descartados na mensagem

### Nível 2 — Nome bate, conteúdo diverge (branch renomeada)
- Candidato encontrado pelo nome mas a linha `Branch` não corresponde à branch atual
- **Não usar automaticamente** — pode ser rename de branch legítimo ou arquivo desatualizado
- Reportar a divergência e oferecer confirmação explícita ao usuário antes de usar

### Nível 3 — Fallback por conteúdo (se Níveis 1 e 2 derem zero resultado)
```bash
find docs/contexts/task -maxdepth 2 -type f -name "*-task.context.md"
# Ordenar por recência (git log --format=%ct ou ls -t)
# Limitar a 100 mais recentes (teto de segurança para custo previsível)
head -30 "<cada arquivo>" | grep -Fq -- "- **Branch:** \`<branch>\`"
```
- Aprovado → **confiança média** — cobre rename de arquivo/task mantendo a branch
- Anunciar como fallback na mensagem ao usuário

---

## Mensagens Padronizadas

Emitir **uma única vez**, no início da resposta. Nunca repetir nos turnos seguintes da mesma sessão.

| Situação | Mensagem |
|---|---|
| Nível 1 aprovado | `📋 Contexto da task: docs/contexts/task/.../X-task.context.md (branch feature/X)` |
| Nível 3 aprovado | `📋 Contexto da task: <path> — localizado por conteúdo (nome do arquivo não corresponde à chave da branch)` |
| Desempate (2+ candidatos) | `📋 Contexto da task: <path> (mais recente entre N candidatos; ignorados: <paths>)` |
| Nível 2 (divergência) | `⚠️ Encontrado <path> pelo nome, mas o campo Branch (<X>) não corresponde à branch atual (<Y>) — não será usado sem sua confirmação.` |
| Nenhum encontrado | `ℹ️ Nenhum contexto de task para a branch <branch> — seguindo com o contexto fornecido pelo usuário.` |

---

## Regra de Precedência

Em caso de conflito entre fontes de informação:

1. **Guardrails e instructions corporativas** (`.github/instructions/`) — invioláveis
2. **Instruções explícitas do usuário** nesta conversa
3. **Plano da sessão** (`/memories/session/plan.md`)
4. **Arquivo de contexto da task** — insumo de requisitos; nunca autoriza violar guardrail nem ampliar escopo sozinho

O arquivo de contexto enriquece o trabalho com requisitos pré-definidos — não substitui o julgamento técnico nem os guardrails.

---

## Cache de Sessão (multi-root)

Ao resolver a descoberta (positivo ou negativo), o agente que primeiro executa o protocolo **registra o resultado** em `/memories/session/task-context.md`. Agentes subsequentes **devem ler este cache antes de repetir a busca — mas só reutilizá-lo se `repo`, `worktree` e `branch` baterem com o estado git atual.**

Formato do cache (ADR-0004; `branch_source` desde ADR-0013):
```
repo: onefiserv-flow-ui
worktree: /caminho/absoluto/para/o/repo
branch: feature/LBCO-927
branch_source: git-head
head_sha: 26793e4
path: docs/contexts/task/LBCO-79060/LBCO-927-task.context.md
nivel: 1
discovery_status: aprovado
candidatos_descartados: []
checkpoint: docs/contexts/task/LBCO-79060/LBCO-927-checkpoint.md
```

`branch_source` registra como a branch foi obtida: `git-head` (leitura de `.git/HEAD`), `terminal` (fallback via `git rev-parse`), `user` (perguntado ao usuário) ou `parent` (herdada de um agente pai via linha `Branch:` — ver `.github/skills/environment-preflight/SKILL.md`).

Campos possíveis para `discovery_status`: `aprovado`, `nenhum`, `divergente-aguardando-confirmacao` — resultado da **descoberta** do arquivo de contexto, não confundir com o `Status geral` do checkpoint (que descreve o estado da **task**). `checkpoint` é `nenhum` quando o arquivo ainda não existe.

**Regra de revalidação** — antes de reutilizar um cache existente:
1. Comparar `repo` (nome do repositório atual) e `worktree` com os valores gravados — divergência em qualquer um **invalida o cache inteiro**, refaça a descoberta do zero (workspace multi-root com branch homônima em repositório diferente). Obtenha `worktree` pelo mesmo protocolo de `environment-preflight` (leitura de `.git`, com `git rev-parse --show-toplevel` apenas como fallback de terminal).
2. Comparar `branch` com o resultado atual do protocolo de `environment-preflight` — divergência invalida o cache.
3. Comparar `head_sha` com `git rev-parse HEAD` — divergência **não invalida** `path`/`nivel`/`discovery_status` (o arquivo de contexto não muda com commits de código), mas **qualquer evidência do checkpoint associada ao SHA antigo deve ser tratada como não revalidada** até nova verificação.

Sem `git` disponível ou fora de um repositório → **fail-open**, seguir sem cache (mesma regra geral do protocolo).

## Checkpoint Durável por Task

Diferente do cache de sessão (efêmero, limpo ao fim da conversa), o **checkpoint é um arquivo versionado no repositório de produto** que sobrevive entre sessões — é ele que permite retomar uma task sem reler o transcript.

- **Caminho**: `docs/contexts/task/<FEATURE-KEY>/<TASK-KEY>-checkpoint.md` — sibling do `<TASK-KEY>-task.context.md`.
- **Template e regras completas**: `.github/templates/checkpoint/task-checkpoint.template.md` (caminho relativo à raiz do workspace atual — resolva para absoluto com o separador nativo do SO e leia com a ferramenta de leitura de arquivo, nunca via comando de shell/terminal com o caminho relativo cru; se não localizar, busque por nome — `task-checkpoint.template.md` — antes de concluir ausência).
- **Quem escreve**: `fiserv-plan` cria ao aprovar o plano; `fiserv-implementation` atualiza ao final de cada fase; `fiserv-dod` atualiza com a decisão final. O hook `session-start.sh` **não escreve** o checkpoint (é shell puro, sem acesso à tool de memória) — apenas sinaliza, na mensagem ao agente, se um checkpoint sibling já existe.
- **O cache de sessão aponta para o checkpoint via o campo `checkpoint:`, nunca o substitui.** A fonte de verdade para retomada é sempre o arquivo versionado.
- **Conteúdo permitido**: identidade da task, repo/branch/SHA, escopo, itens concluídos/pendentes, arquivos afetados, evidências objetivas (comando + resultado resumido), decisões, bloqueios, próximo passo.
- **Proibido**: secret, token, credencial, PII/PCI, trecho de transcript de conversa — mesmo sendo versionado em git.
- **Fail-open**: ausência ou arquivo malformado nunca bloqueia plano, implementação ou DoD.
- Decisão arquitetural completa: [ADR-0004](../../../docs/adr/0004-checkpoint-durvel-e-cache-multiroot.md) (repositório framework; ADR não é copiado para os repositórios de produto — referência apenas informativa).

---

## Matriz Seção → Consumidor

| Seção do arquivo de contexto | Agentes consumidores |
|---|---|
| `## O que implementar` / `## Contexto do Usuário` | `fiserv-plan`, `fiserv-implementation`, `fiserv-techdocs` |
| `## Escopo - Lista de Funcionalidades` | `fiserv-plan` (fases), `fiserv-implementation` (checklist), `fiserv-reviewer` |
| `## Critérios de Aceite` | `fiserv-plan` (DoD), `fiserv-reviewer`, `fiserv-dod` |
| `## Cenários de Teste` (Gherkin) | `fiserv-tester`, `fiserv-dod` |
| `## Dependências e Restrições` | `fiserv-plan` (riscos), `fiserv-architect`, `fiserv-security` |
| `## Identificação` (Feature/Task/Branch) | `fiserv-techdocs` (slug), `fiserv-dod` (rastreabilidade) |

---

## Kill-switch

Para desabilitar a descoberta em uma sessão específica:
```bash
export SKIP_TASK_CONTEXT=true
```

O hook `session-start.sh` verifica esta variável e encerra imediatamente sem emitir nenhuma saída.
