---
applyTo: ".github/agents/**/*.agent.md"
description: "Política de nomes de ferramentas (tools:) e do contrato de delegação Branch: entre agente pai e subagente. Consulte ao criar, revisar ou alterar o frontmatter tools: de qualquer arquivo .agent.md, ou ao diagnosticar por que um agente não consegue usar terminal/edição/busca em uma sessão."
---

# Política de ferramentas dos agentes (`tools:`)

## Nomes portáveis obrigatórios

Todo agente declara `tools:` explicitamente no frontmatter — nunca depender do seletor de ferramentas do usuário por omissão do campo. Use apenas os aliases portáveis reconhecidos pelo harness atual, mais as referências qualificadas abaixo:

| Capacidade | Nome a usar | Nunca usar (nomes legados do harness Local, descontinuado fev/2027) |
|---|---|---|
| Terminal / execução de comandos | `execute` | `runInTerminal`, `execute/getTerminalOutput`, `execute/testFailure` |
| Leitura de arquivos | `read` | — |
| Edição de arquivos existentes | `edit` | `editFiles` |
| Criação de novo arquivo (somente quando a edição geral não deve ser permitida) | `edit/createFile` | — |
| Busca no workspace | `search` | — |
| Delegação a subagentes | `agent` | — |
| Busca na web | `web` | — |
| Lista de tarefas (todo list) | `todo` | — |
| Execução de testes | *(sem alias dedicado — usar `execute` e descrever no corpo)* | `runTests` |
| Memória persistente | `vscode/memory` | — |
| Perguntas ao usuário | `vscode/askQuestions` | — |

Referências qualificadas (`vscode/*`, `<extensionId>/*`, `<servidor-mcp>/*`) nunca têm o prefixo removido.

## Regras

- **Todo agente declara `tools:`**, mesmo que a lista seja curta — a ausência do campo faz o agente herdar o que estiver marcado no seletor de ferramentas do chat nesta sessão, o que já causou identificação incorreta de branch em ambientes Windows.
- **Agente que instrui a execução de qualquer comando no corpo do arquivo tem `execute` em `tools:`.** Se o corpo menciona `#tool:runInTerminal`, atualize a referência para "ferramenta de terminal (`execute`)" — `#tool:` com nome legado não resolve no harness atual.
- **Agente cujo corpo manda criar/editar arquivos tem `edit` (ou `edit/createFile`, quando a criação de novas versões imutáveis é a única operação permitida, como em `fiserv-plan`).**
- **Agente que instrui qualquer ação dependente de terminal sem alternativa** (ex.: `touch .git/.dod-pending`, `git add`, `mkdir -p`, verificação de hooks) **referencia `.github/skills/environment-preflight/SKILL.md`** para o aviso e o comando equivalente por sistema operacional, em vez de assumir que o terminal sempre está disponível.
- **Agente que tem `agent` em `tools:` (pode delegar a subagentes `fiserv-*`) inclui a linha `Branch: <branch-original>` em todo prompt de delegação** — contrato descrito em `.github/skills/environment-preflight/SKILL.md`, seção B. Em workspace multi-root, inclui também `Repo: <nome>`.
- **Agente invocado como subagente `fiserv-*` usa a branch recebida na linha `Branch:`** para o campo `branch=` do próprio marcador `[1flow-usage]` — nunca pergunta ao usuário nem resolve por conta própria quando essa linha está presente (ver `environment-preflight`, seção C).
- **Agente cujo `tools:` declara ao menos uma referência `vscode/*` (`vscode/memory`, `vscode/askQuestions`) inicia, quando invocado diretamente pelo usuário, pelo Passo 0 — Verificação de harness** (seção E de `.github/skills/environment-preflight/SKILL.md`). Agente sem nenhuma referência `vscode/*` no `tools:` fica **fora** dessa verificação — nunca teria o sinal de "Local" disponível e geraria um aviso permanente e inútil.
- Não alterar `model`, `model-policy`, `agents` ou `handoffs` ao normalizar `tools:` — são campos de outra política (ver `.github/instructions/agent-model-policy.instructions.md`).

## Por que isso importa

A documentação atual do harness Copilot do VS Code ("Custom agent file reference") define esses aliases como os nomes válidos de ferramenta; qualquer outro nome é **ignorado silenciosamente**, sem erro — um agente pode parecer configurado corretamente e, na prática, nunca ter acesso à ferramenta pretendida. Ver `docs/adr/0013-resolucao-branch-e-capacidades-de-ambiente.md` para o caso real que motivou esta política.
