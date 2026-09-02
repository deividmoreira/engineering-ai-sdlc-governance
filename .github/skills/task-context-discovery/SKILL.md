---
name: task-context-discovery
description: Protocolo de descoberta e uso do arquivo de contexto de task vinculado à branch atual. Use como fallback quando o hook `session-start.sh` não rodou (Copilot CLI sem hooks, worktree sem .git, sessão iniciada antes do checkout) ou quando precisar explicar/depurar o algoritmo de descoberta.
category: sdlc-governance
appliesTo: [Java, Node.js, Python, Dart, Go, .NET]
version: 1.0.0
---

# Task Context Discovery — Protocolo de Descoberta Automática

## Visão Geral

Ao iniciar qualquer tarefa, **sempre execute o algoritmo de descoberta abaixo** para localizar o arquivo de contexto correspondente à branch atual (`docs/contexts/task/<FEATURE-KEY>/<TASK-KEY>-task.context.md`). Este arquivo é gerado automaticamente pelo backend (`GitLabController` + `TaskContextCommitService`) ao criar a branch de task e contém os requisitos, critérios de aceite e cenários de teste.

O hook `SessionStart` (`.github/hooks/task-context/session-start.sh`) executa este protocolo automaticamente ao iniciar a sessão. Quando não rodou (Copilot CLI sem hooks, worktree sem `.git`, sessão iniciada antes do checkout), use as instruções abaixo como **fallback**.

**Fail-open garantido**: ausência de arquivo, sem `git`, HEAD destacado, sem `docs/contexts/`, arquivo malformado, seções ausentes, ambiguidade não resolvida → seguir normalmente, sem erro e sem bloquear nenhum gate.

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
```bash
git rev-parse --abbrev-ref HEAD
```
- Vazio, `"HEAD"` (detached), ou fora de repositório git → **encerrar silenciosamente** (fail-open)

### Passo 1 — Extrair chave Jira da branch
- Aplicar regex `[A-Z][A-Z0-9]+-[0-9]+` sobre o nome da branch, capturando a **última ocorrência**
- Exemplos: `feature/LBCO-927` → `LBCO-927`; `bugfix/MYPROJ-123-fix-login` → `MYPROJ-123`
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

## Cache de Sessão

Ao resolver a descoberta (positivo ou negativo), o agente que primeiro executa o protocolo **registra o resultado** em `/memories/session/task-context.md`. Agentes subsequentes **devem ler este cache** antes de repetir a busca.

Formato do cache:
```
branch: feature/LBCO-927
path: docs/contexts/task/LBCO-79060/LBCO-927-task.context.md
nivel: 1
status: aprovado
candidatos_descartados: []
```

Campos possíveis para `status`: `aprovado`, `nenhum`, `divergente-aguardando-confirmacao`.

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
