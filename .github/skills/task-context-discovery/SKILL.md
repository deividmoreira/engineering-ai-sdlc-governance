---
name: task-context-discovery
description: Protocolo de descoberta e uso do arquivo de contexto de task vinculado à branch atual, cache multi-root e checkpoint durável entre sessões. Use como fallback quando o hook `session-start.sh` não rodou (Copilot CLI sem hooks, worktree sem .git, sessão iniciada antes do checkout), quando precisar explicar/depurar o algoritmo de descoberta, ou ao criar/atualizar o checkpoint de uma task.
category: sdlc-governance
appliesTo: [Java, Node.js, Python, Dart, Go, .NET]
version: 2.3.0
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
head_sha: <SHA completo>
path: docs/contexts/task/LBCO-79060/LBCO-927-task.context.md
nivel: 1
discovery_status: aprovado
candidatos_descartados: []
checkpoint: docs/contexts/task/LBCO-79060/LBCO-927-checkpoint.md
```

`branch_source` registra como a branch foi obtida: `git-head` (leitura de `.git/HEAD`), `terminal` (fallback via `git rev-parse`), `user` (perguntado ao usuário) ou `parent` (herdada de um agente pai via linha `Branch:` — ver `.github/skills/environment-preflight/SKILL.md`).

Campos possíveis para `discovery_status`: `aprovado`, `nenhum`, `divergente-aguardando-confirmacao` — resultado da **descoberta** do arquivo de contexto, não confundir com o `Status geral` do checkpoint (que descreve o estado da **task**). `checkpoint` guarda um caminho relativo verificado ou `nenhum`. É uma sugestão de descoberta. Confira se o arquivo existe antes de usar a indicação, inclusive depois de uma gravação nesta etapa.

**Regra de revalidação** — antes de reutilizar um cache existente:
1. Comparar `repo` (nome do repositório atual) e `worktree` com os valores gravados — divergência em qualquer um **invalida o cache inteiro**, refaça a descoberta do zero (workspace multi-root com branch homônima em repositório diferente). Obtenha `worktree` pelo mesmo protocolo de `environment-preflight` (leitura de `.git`, com `git rev-parse --show-toplevel` apenas como fallback de terminal).
2. Comparar `branch` com o resultado atual do protocolo de `environment-preflight` — divergência invalida o cache.
3. Comparar `head_sha` com `git rev-parse HEAD`. Se mudou, confirme que o arquivo de contexto ainda existe e declara a mesma branch. Uma descoberta negativa deve ser refeita, pois o arquivo pode ter aparecido. Evidências seguem a validação própria abaixo.

Sem `git` disponível ou fora de um repositório → **fail-open**, seguir sem cache (mesma regra geral do protocolo).

## Checkpoint Durável por Task

O checkpoint é versionado no repositório de produto. A memória de sessão funciona como cache. Use o [template de checkpoint](../../templates/checkpoint/task-checkpoint.template.md) em `.github/templates/checkpoint/task-checkpoint.template.md`, resolvido na raiz que contém os assets 1Flow.

### Localizar e validar

1. Resolva o repositório alvo e a branch Git **nesse worktree**. Compare o escopo registrado no cache e no handoff. Em multi-root, uma branch homônima ou um nome de pasta igual não é prova de identidade. Ignore referências que não combinem com a tarefa e o repositório atuais.
2. Procure nesta ordem: caminho explícito do handoff, caminho do cache revalidado, sibling `<TASK-KEY>-checkpoint.md` de um contexto local validado, e busca exata por `<TASK-KEY>-checkpoint.md` sob `docs/contexts/task/`. A retomada independe de a consulta Jira ter encontrado requisitos. Use a chave explícita, do contexto validado ou da branch, nessa ordem. Se houver mais de um candidato compatível, use apenas o caminho explícito validado; peça desambiguação antes de escolher pelo nome.
3. Limite as leituras a caminhos relativos resolvidos dentro da raiz Git alvo. Verifique que o checkpoint declara a mesma task, branch e `Repo ID`. Se houver redirecionamento por link simbólico, divergência ou identidade não verificável, descarte como fonte de retomada. Checkpoints anteriores a este formato podem orientar uma migração após confirmação do escopo, mas as evidências são apenas históricas.
4. Use a versão exata indicada em `Plano aprovado` ou a referência explicitamente aprovada recebida no handoff. Confira que o arquivo em `docs/plans/` pertence à tarefa e à branch. Em conflito entre checkpoint, handoff e cache de memória, confirme a versão aprovada antes de aplicar as alterações de escopo; nunca escolha automaticamente pelo maior `vN`. Sem checkpoint, use o plano autorizado ou as instruções diretas. Só reaproveite um plano da memória após confirmar que ele pertence à tarefa atual.

Ao aprovar o plano, `fiserv-plan` cria ou atualiza o checkpoint. `fiserv-implementation` grava ao final de cada fase significativa e antes do handoff. `fiserv-dod` grava a decisão após os gates, quando a tarefa tem checkpoint. Preserve checkpoints já validados. Se for criar um novo, use `docs/contexts/task/<FEATURE-KEY>/<TASK-KEY>-checkpoint.md`; se houver uma task comprovada e a feature ainda for desconhecida, use a chave da própria task também como diretório. Se um contexto local aparecer depois, reaproveite o checkpoint validado existente. Sem chave determinável ou sem escrita, siga com o plano versionado e informe a limitação. O hook fornece pistas de descoberta e não aprova checkpoint.

Para requisitos Jira, registre no checkpoint apenas o `contentHash` da versão aprovada quando a origem for `live`, `freshness: fresh` e `revalidated: true`. Em nova etapa compare com um retorno ao vivo nessas mesmas condições. Hash diferente exige realinhamento do plano antes de aplicar o novo escopo. Cache contingencial ou hash indisponível não prova que a baseline atualizou. Sem histórico, registre a ausência; a aprovação continua a depender dos gates e das regras de frescor existentes.

### Validar evidência

Com Node.js e Git disponíveis, invoque [checkpoint-evidence.cjs](scripts/checkpoint-evidence.cjs) por caminho resolvido no framework e informe o worktree e os arquivos relevantes, como argumentos separados:

```text
node "<framework>/.github/skills/task-context-discovery/scripts/checkpoint-evidence.cjs" "<raiz-git-alvo>" "src/modulo.ts" "tests/modulo.test.ts"
```

- Sem arquivos, o comando retorna a identidade do repositório, worktree, branch e HEAD completo. O ID do repositório deriva do origin canônico ou, na ausência de um remoto suportado, da identidade Git local. O ID do worktree é local: um checkout em outro caminho exige nova verificação.
- Com arquivos, o hash inclui os bytes dos insumos e o estado do índice Git. Informe todos os arquivos de que o resultado depende, incluindo testes, configuração e lockfile quando aplicável. Compare o estado antes e depois de executar a verificação. Se mudar durante a execução, repita antes de vincular o resultado ao checkpoint.
- **Ao retomar**, só reutilize a evidência como verificada se o worktree, a branch, o HEAD e o hash dos mesmos insumos coincidirem e a configuração externa continuar válida. Mudança antes de commit também invalida a evidência. Sem cobertura comprovada dos insumos, com conflito no Git, falha da ferramenta, resultado externo expirado ou checkpoint antigo, trate a evidência como histórica e reexecute a verificação afetada.
- O checkpoint orienta o DoD. O agente executa os gates exigidos e não converte aprovação passada em aprovação atual. Ausência de checkpoint nunca constitui uma falha de gate por si só.

### Handoff entre Plan, Implementation e DoD

Inclua um bloco por repositório na resposta antes dos botões. Preencha valores reais, use caminhos relativos ao repo e omita campos opcionais que não puder verificar. Os botões enviam texto fixo. O agente de destino procura o bloco recente da conversa e, se estiver em outra sessão, aceita o bloco copiado pelo usuário ou resolve o checkpoint pela task atual.

```text
Handoff-SDLC: 1
Repo: <nome do repositório>
Repo-ID: <repositoryId se disponível>
Branch: <branch original>
Task: <chave, se conhecida>
Etapa: <implementação | DoD | planejamento>
Plano: <docs/plans/arquivo-aprovado.md, se disponível>
Checkpoint: <docs/contexts/task/...-checkpoint.md, se disponível>
```

Use o bloco como referência, sem repetir plano, logs ou transcrição. Um handoff iniciado pelo usuário continua sendo uma invocação top-level, sujeito ao preflight de ambiente. Delegações internas preservam o contrato de `Branch:`, `Repo:` e `Framework-Version:` da skill `environment-preflight`.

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
