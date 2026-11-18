# Plano: Branch via .git/HEAD e aviso de ambiente

> Padronizar a resolução da branch atual nos agentes lendo `.git/HEAD` com a ferramenta de leitura (sem terminal, igual em Windows/macOS/Linux), com fallback para terminal e, por último, pergunta ao usuário — nunca assumir `main`. Subagentes herdam a branch do agente pai (repassada no prompt de delegação) e a usam no marcador `[1flow-usage]`. Normalizar o campo `tools:` dos agentes para aliases portáveis e criar um protocolo único de "capacidade reduzida" que avisa o usuário, por SO, quando terminal/hooks/telemetria não podem rodar.

**Branch**: `feature/LBCO-1432` | **Data**: 2026-11-16 | **Requisito/Spec**: solicitação do usuário nesta conversa + Jira LBCO-1432 ("Analise e ajuste de BOM no framework", status Development, sem descrição)
**Classificação de Risco**: 🟡 Médio — alteração transversal de governança (todos os agentes), sem endpoint, sem dado PCI/PII, sem mudança de runtime
**ADR necessário**: Sim — `docs/adr/0013-resolucao-branch-e-capacidades-de-ambiente.md`
**Task Context**: Nenhum (sem `docs/contexts/task/`; contexto obtido via `1flow-sdlc jira issue LBCO-1432 --refresh --json`, fonte `live`)
**Arquivo do plano**: `docs/plans/feature__LBCO-1432_resolucao-branch-git-head-e-aviso-de-ambiente-plan_v2.md` (repo onefiserv-flow-framework) — substitui a v1

**Mudanças em relação à v1**: subagente deixa de "omitir branch + aviso" e passa a **usar a branch do agente pai**; o pai fica obrigado a resolver a branch (identificada ou perguntada ao usuário) **antes** de delegar e a repassá-la no prompt; novo contrato de delegação (Fase 1 e Fase 4); cenários de verificação (d)/(f) e rastreabilidade R2/R6 ajustados.

> Observação de preflight: hooks de telemetria verificados (`update --target . --check --json` → `applicable=true`, `ok=true`).
> Evidência do problema nesta própria conversa: a resposta anterior (agente de consulta, sem terminal) emitiu `branch=main` no marcador `[1flow-usage]`, enquanto `.git/HEAD` contém `ref: refs/heads/feature/LBCO-1432`.

---

## Contexto Técnico

| Aspecto | Situação / decisão | Evidência ou pendência |
|---------|-------------------|-----------------------|
| Linguagem e versão | Markdown (agentes/skills/instructions) + JSON (manifesto); sem mudança em TypeScript/bash | `.github/agents/*.agent.md`, `.github/skills/*/SKILL.md`, `app/manifest/assets-manifest.json` |
| Dependências principais | Nenhuma nova | — |
| Persistência | N/A — apenas arquivos versionados do framework | — |
| Testes e ferramentas | Vitest no `app/` (`manifestIntegrity.test.ts`, `loadManifest.test.ts`), `scripts/validate-skills.sh` | `app/package.json`, `app/tests/` |
| Plataforma e tipo de projeto | Framework de governança distribuído pelo CLI `1flow-sdlc` (copy engine por preset) | `app/manifest/assets-manifest.json` (`presets`) |
| Metas de performance | N/A — leitura de `.git/HEAD` é 1 chamada de ferramenta, sem processo externo | — |
| Restrições | Sem mudanças no CLI (`app/src`) e nos scripts de hook (decisão do usuário); compatível com harness Local (depreciado fev/2027) e Copilot | Doc VS Code "Custom agent file reference" — seção Tools |
| Escala e escopo | 18 agentes, 2 skills alteradas + 1 nova, 2 instructions (1 nova), manifesto, docs | listagem de `.github/agents/` |

### Fatos observados relevantes

- Doc oficial VS Code (Tools): no harness Copilot, `tools` aceita os aliases `execute`, `read`, `edit`, `search`, `agent`, `web`, `todo`; **ferramentas não reconhecidas são ignoradas**; no Local, **sem `tools:` o agente usa o que estiver marcado no seletor do usuário**. Os agentes usam nomes legados (`runInTerminal`, `editFiles`, `runTests`, `execute/getTerminalOutput`) — hipótese principal para o terminal "desmarcado" no Windows.
- Agentes **sem `tools:`** (dependem do seletor): `fiserv-dod`, `fiserv-tester`, `fiserv-security`, `fiserv-reviewer`, `fiserv-architect`, `fiserv-release`.
- Resolução de branch hoje exige terminal: [fiserv-plan.agent.md](../../.github/agents/fiserv-plan.agent.md) (Fase 0.5 passo 2 e "Persistência versionada"), [task-context-discovery/SKILL.md](../../.github/skills/task-context-discovery/SKILL.md) (Passo 0 e revalidação de cache), [fiserv-dod.agent.md](../../.github/agents/fiserv-dod.agent.md) (`branch_slug` em "Persistência obrigatória em arquivo"). Só [fiserv-techdocs.agent.md](../../.github/agents/fiserv-techdocs.agent.md) já lê `.git/HEAD`.
- Orquestradores que delegam a subagentes `fiserv-*`: `fiserv-dod` (tester, security, architect, reviewer, techdocs, logger), `fiserv-plan`/`fiserv-implementation`/`fiserv-dba` (ferramenta `agent`). Pela regra de telemetria, cada subagente emite seu próprio marcador antes do pai.
- Ações que exigem terminal sem alternativa declarada: `touch .git/.dod-pending` (implementation), `touch .git/.dod-approved` e `git add docs/reports/dod/<slug>.json` (dod), hooks-preflight, consulta Jira (`1flow-sdlc jira issue`), `mkdir -p` (techdocs), testes/cobertura.
- Três regras de slug coexistentes (documentar juntas, não unificar): DoD `branch_slug` (`/`→`__`); plano `branchSlug` (`/`→`__`, demais fora de `[A-Za-z0-9._-]`→`-`); marcador (`tel_branch_slug()` em `.github/hooks/usage-telemetry/lib/common.sh`: `/`→`-`, remove `..`, demais→`-`).
- `skills/hooks-preflight` **não está em nenhum preset** do manifesto (só no `all` via grupo).
- `dod-gate/check-gate.sh` só reage a `tool_name == run_in_terminal`; no harness Copilot o nome da ferramenta de shell pode diferir (risco registrado, fora do escopo).
- Agent hooks dependem de `chat.useHooks` (pode estar desligado por policy — ADR-0002 da telemetria) e, no Windows, de Git Bash via `run-hook.ps1` (ADR-0012), fail-open silencioso.

## Verificação de Governança

| Gate / padrão aplicável | Evidência antes do design | Resultado após o design | Ação necessária |
|------------------------|---------------------------|-------------------------|-----------------|
| GR-SEC-01 (sem secrets) | Agentes não manipulam secrets | Conforme | Nenhum exemplo com token/URL interna nos textos novos — Fases 1–4 |
| GR-SEC-03 (sem PII/PCI) | Nome de branch não é PII | Conforme | Prompt de delegação repassa só o nome da branch — Fases 1, 4 |
| Política de modelos (`agent-model-policy`) | Campo `model` não muda | Conforme | Não alterar `model`/`agents` — Fase 3 |
| Regra cost tier orquestrador ≥ worker | DoD orquestra tester/security/reviewer/architect | Conforme | Sem mudança de modelos — Fase 3 |
| YAML de frontmatter falha em silêncio | Risco ao editar `tools:` em 14 arquivos | A esclarecer na verificação | Validar via Diagnostics do Chat — Fase 3 |
| ADR para novo padrão | Novo padrão transversal (branch + delegação + aliases de tools) | Bloqueado até criar ADR | Criar ADR-0013 — Fase 1 |
| Telemetria (`ai-usage-telemetry`) | `branch` auto-declarado sem método; ordem pai/subagente já definida | Conforme após ajuste | Regra: top-level resolve; subagente herda do pai — Fase 2 |
| GR-OPS-01/03/07 | Sem endpoint, integração externa ou código com logs | N/A justificado | — |

## Arquitetura da Solução

**Mudança arquitetural**: Não — não altera componentes de runtime, hooks, CLI ou a sequência SDLC entre agentes; muda o **protocolo** seguido pelos agentes (instruções), o **conteúdo do prompt de delegação** e a declaração de ferramentas. Diagrama: `N/A — sem mudança arquitetural`; fluxo descrito em texto abaixo.

**Arquitetura atual**: cada agente resolve a branch de forma própria (terminal em plan/dod/task-context; `.git/HEAD` em techdocs; nenhum método nos demais); subagentes não recebem a branch do pai; ações de terminal sem aviso padronizado.

**Arquitetura proposta**: skill única `environment-preflight` como fonte do protocolo; agente top-level sempre resolve a branch antes de delegar; subagente herda a branch do pai; instructions curtas apontam para a skill.

| Componente / módulo | Responsabilidade | Alteração planejada | Interfaces / dependências |
|---------------------|------------------|---------------------|---------------------------|
| `.github/skills/environment-preflight/SKILL.md` | Resolução de branch, contrato de delegação, detecção de capacidade, aviso por SO | novo | referenciado por agentes, `task-context-discovery`, `hooks-preflight` |
| `.github/instructions/agent-tools-policy.instructions.md` | Aliases portáveis no `tools:` + contrato de delegação | novo (`applyTo: .github/agents/**/*.agent.md`) | complementa `agent-model-policy` |
| `.github/instructions/ai-usage-telemetry.instructions.md` | Regra do campo `branch` do marcador | alterado (curto) | skill `environment-preflight` |
| `.github/skills/task-context-discovery/SKILL.md` | Passo 0 + revalidação de cache | alterado | skill `environment-preflight` |
| `.github/skills/hooks-preflight/SKILL.md` | Preflight dos hooks | alterado (terminal indisponível → aviso) | skill `environment-preflight` |
| `.github/agents/*.agent.md` | `tools:`, passos dependentes de terminal, prompts de delegação | alterado | instruction `agent-tools-policy` |
| `app/manifest/assets-manifest.json` | Distribuição por preset | alterado | `manifestIntegrity.test.ts` |
| `docs/adr/0013-...md`, `docs/agents/README.md`, `CHANGELOG.md`, `CATALOG.md` | Decisão e documentação | novo/alterado | — |

**Fluxos e contratos**

*A. Agente top-level (invocado pelo usuário ou por handoff)* — sempre termina com uma branch:
1. Ler `<raiz-do-repo>/.git` com a ferramenta de leitura (caminho absoluto, separador nativo do SO).
   - `.git` **arquivo** (worktree/submódulo): ler `gitdir: <caminho>` (relativo à raiz ou absoluto) e usar `<gitdir>/HEAD`.
   - `.git` **diretório**: usar `.git/HEAD`.
2. Interpretar `HEAD` (remover `\r`/BOM antes de comparar):
   - `ref: refs/heads/<branch>` → branch = `<branch>` (pode conter `/`); `source=git-head`.
   - 40/64 hex → HEAD destacado → `detached-<sha7>`; `source=git-head`.
   - `packed-refs` não é necessário: o nome da branch está no próprio `HEAD`.
3. Falhou e há `execute` → `git rev-parse --abbrev-ref HEAD` (igual em PowerShell/cmd/bash/zsh); `source=terminal`.
4. Ainda sem resultado → **perguntar ao usuário** (`vscode/askQuestions`); `source=user`. Não prosseguir (nem delegar) sem a branch.
5. **Nunca** assumir `main`/`master`; cache só é reaproveitado após revalidação.
6. Registrar `branch` e `branch_source` em `/memories/session/task-context.md`. Multi-root: uma branch por repositório.

*B. Contrato de delegação (pai → subagente)*:
- Antes de invocar qualquer subagente `fiserv-*`, o pai executa o fluxo A (se ainda não executou) e inclui no prompt de delegação a linha literal `Branch: <branch-original>` (e `Repo: <nome>` em multi-root) — nome original, sem slug; cada agente aplica o slug que lhe cabe.

*C. Subagente*:
1. Usar a branch recebida na linha `Branch:` do prompt — inclusive para o marcador `[1flow-usage]` e para `branch_slug` do DoD quando o DoD roda como subagente.
2. **Não** perguntar ao usuário e **não** substituir pela própria leitura quando a linha existir.
3. Salvaguarda (violação de contrato — linha ausente): resolver sozinho pelos passos A.1–A.3, e informar no retorno ao pai "branch não recebida do pai — resolvida via `<source>`". Nunca `main`. Se mesmo assim falhar, omitir `branch=` e devolver o aviso ao pai, que resolve/pergunta e reinvoca se necessário.

Tabela única de slugs (documentada na skill, sem mudar comportamento existente): DoD `/`→`__`; plano `/`→`__` + demais→`-`; marcador `/`→`-` (igual a `tel_branch_slug()`).

*D. Protocolo de capacidade reduzida* (mesma skill):
- Detectar: `execute` ausente da lista de ferramentas, chamada negada pelo usuário/política, ou falha ao iniciar processo (shell inexistente, `ExecutionPolicy`, `command not found`).
- Emitir **uma vez por execução** o bloco `⚠️ Ambiente 1Flow com capacidade reduzida` (capacidade afetada, impacto, correção por SO). Em subagente, o aviso vai no retorno ao pai, que o repassa ao usuário.
- Comandos manuais por SO (decisão do usuário: não criar `.git/.dod-*` via ferramenta de edição):

| Ação | macOS/Linux (bash/zsh) | Windows PowerShell | Windows Git Bash |
|------|------------------------|--------------------|------------------|
| Marcar DoD pendente | `touch .git/.dod-pending` | `New-Item -ItemType File -Force .git/.dod-pending \| Out-Null` | `touch .git/.dod-pending` |
| Liberar DoD Gate | `touch .git/.dod-approved` | `New-Item -ItemType File -Force .git/.dod-approved \| Out-Null` | `touch .git/.dod-approved` |
| Versionar relatório DoD | `git add docs/reports/dod/<slug>.json` | idem | idem |
| Branch atual | `git rev-parse --abbrev-ref HEAD` | idem | idem |
| Hooks/telemetria | `npx --no-install 1flow-sdlc update --target . --check --json` | idem (um comando por linha; PowerShell 5.1 não aceita `&&`) | idem |
| Diagnóstico completo | `npx --no-install 1flow-sdlc doctor` | idem | idem |

- Checklist de remediação: habilitar `execute` no seletor de ferramentas / conferir `tools:` do agente; workspace confiável; agent hooks exigem `chat.useHooks` (pode estar bloqueado por policy) e, no Windows, Git for Windows (Git Bash) e `ExecutionPolicy` sem bloqueio por GPO (`Get-ExecutionPolicy -List`); telemetria exige `jq` e Python funcional (o `doctor` já reporta).

**Aspectos transversais**: sem dados sensíveis; fail-open preservado para hooks/telemetria; branch nunca inventada.
**Compatibilidade e transição**: aliases suportados no Copilot e no Local; `edit/createFile`, `vscode/memory`, `vscode/askQuestions` mantidos. A linha `Branch:` é texto no prompt — sem impacto em handoffs (handoff abre agente top-level, que executa o fluxo A). Rollback: `git revert` (somente Markdown/JSON).
**Decisões e alternativas**:
- Escolhida: subagente herda a branch do pai. Rejeitadas: subagente resolver sozinho sempre (duplica leitura e pode divergir do pai em multi-root); subagente omitir branch (perde atribuição).
- Escolhida: skill compartilhada + instruction curta. Rejeitadas: repetir protocolo em cada agente; instruction `applyTo: "**"` com o protocolo inteiro (custo em 100% dos turnos); checagens no CLI (fora do escopo por decisão do usuário).
- Escolhida: `.git/HEAD` via leitura como primeira opção — sem processo externo, sem permissão de terminal, igual em todos os SOs.

## Estrutura do Projeto

```text
onefiserv-flow-framework/
├── .github/
│   ├── agents/
│   │   ├── fiserv-plan.agent.md             # alterado — tools + branch via skill + linha Branch: nas delegações
│   │   ├── fiserv-implementation.agent.md   # alterado — tools + .dod-pending com fallback por SO + linha Branch: nas delegações
│   │   ├── fiserv-dod.agent.md              # alterado — tools + branch (própria ou herdada) + Branch: para tester/security/architect/reviewer/techdocs/logger + .dod-approved/git add com fallback
│   │   ├── fiserv-techdocs.agent.md         # alterado — tools + {branch-ref} via skill (herdada quando subagente); mkdir com fallback
│   │   ├── fiserv-tester.agent.md           # alterado — tools + herda branch + aviso se testes não rodarem
│   │   ├── fiserv-security.agent.md         # alterado — tools + herda branch
│   │   ├── fiserv-reviewer.agent.md         # alterado — tools + herda branch
│   │   ├── fiserv-architect.agent.md        # alterado — tools + herda branch
│   │   ├── fiserv-release.agent.md          # alterado — tools + branch via skill
│   │   ├── fiserv-logger.agent.md           # alterado — tools + herda branch
│   │   ├── fiserv-qa-specification.agent.md # alterado — tools + Jira com aviso
│   │   ├── fiserv-cucumber-bdd.agent.md     # alterado — tools
│   │   ├── fiserv-cucumber-automate.agent.md# alterado — tools
│   │   ├── fiserv-dba.agent.md              # alterado — tools + Branch: nas delegações
│   │   ├── fiserv-ask.agent.md              # alterado — branch do marcador via .git/HEAD
│   │   └── fiserv-qtest / cucumber-automator / zephyr  # preservados
│   ├── instructions/
│   │   ├── agent-tools-policy.instructions.md   # novo
│   │   └── ai-usage-telemetry.instructions.md   # alterado — regra do campo branch (top-level resolve, subagente herda)
│   └── skills/
│       ├── environment-preflight/SKILL.md       # novo
│       ├── task-context-discovery/SKILL.md      # alterado
│       └── hooks-preflight/SKILL.md             # alterado
├── app/manifest/assets-manifest.json            # alterado — presets
├── docs/
│   ├── adr/0013-resolucao-branch-e-capacidades-de-ambiente.md  # novo
│   ├── agents/README.md                         # alterado — troubleshooting
│   └── plans/feature__LBCO-1432_resolucao-branch-git-head-e-aviso-de-ambiente-plan_v2.md  # este plano
├── CATALOG.md                                   # alterado (se listar skills/instructions)
└── CHANGELOG.md                                 # alterado
```

**Decisão de estrutura**: protocolos reutilizáveis em `skills/`, política de frontmatter de agentes em `instructions/` com `applyTo` restrito, decisão em `docs/adr/`.
**Artefatos do plano**: `/memories/session/plan.md` (sessão) e este arquivo versionado (v2; v1 preservada).

## Controle de Complexidade

| Complexidade / desvio | Por que é necessário | Alternativa mais simples rejeitada e motivo | ADR / aprovação necessária |
|----------------------|----------------------|--------------------------------------------|----------------------------|
| Declarar `tools:` explícito em 6 agentes que hoje herdam o seletor | Sem `tools:`, o terminal depende do que o usuário marcou | Manter herança — mantém o problema | ADR-0013 |
| Contrato de delegação `Branch:` | Garante branch única e coerente entre pai e subagentes | Cada subagente resolver sozinho — leitura duplicada e risco de divergência | ADR-0013 |

## Fases de Implementação

### Fase 1 — Skill `environment-preflight` e ADR-0013

**Objetivo e critérios de aceite atendidos**: R1, R2, R3, R6.
**Pré-requisitos**: nenhum.

1. Criar `.github/skills/environment-preflight/SKILL.md` (frontmatter no padrão das skills; `description` com gatilhos "branch atual", "subagente", "terminal indisponível", "execute desmarcado", "Windows", "capacidade reduzida") contendo: fluxo A (top-level), contrato B (delegação, formato literal `Branch: <branch-original>` / `Repo: <nome>`), regras C (subagente), tabela de slugs, protocolo D, tabela de comandos por SO, checklist de remediação e o formato exato do bloco de aviso.
2. Criar `docs/adr/0013-resolucao-branch-e-capacidades-de-ambiente.md` (template `templates/adr/README.md`): contexto (caso Windows, doc de aliases), decisão (leitura de `.git/HEAD`, herança pai→subagente, aliases), alternativas rejeitadas, consequências e follow-up do `check-gate.sh`.

**Arquivos a modificar**
- `.github/skills/environment-preflight/SKILL.md` — novo
- `docs/adr/0013-resolucao-branch-e-capacidades-de-ambiente.md` — novo

**Verificação**
- `bash scripts/validate-skills.sh` → sem erros.
- Revisão: os 4 formatos de `HEAD` (branch com `/`, destacado, `.git` arquivo com `gitdir:`, CRLF) e os 2 casos de subagente (linha presente / ausente) têm resultado descrito.

---

### Fase 2 — Instructions

**Objetivo**: R4, R6.
**Pré-requisitos**: Fase 1.

1. Criar `.github/instructions/agent-tools-policy.instructions.md` (`applyTo: ".github/agents/**/*.agent.md"`): aliases permitidos (`execute`, `read`, `edit`, `search`, `agent`, `web`, `todo`) + qualificados mantidos (`edit/createFile`, `vscode/memory`, `vscode/askQuestions`); proibidos nomes legados (`runInTerminal`, `editFiles`, `runTests`, `execute/getTerminalOutput`, `execute/testFailure`); todo agente declara `tools:`; agente que executa comando tem `execute` e referencia `environment-preflight`; agente com `agent` em `tools:` deve incluir `Branch:` em toda delegação a `fiserv-*`; no corpo, usar "ferramenta de terminal (`execute`)" em vez de `#tool:runInTerminal`.
2. Em `.github/instructions/ai-usage-telemetry.instructions.md`, nota curta sob a tabela de campos: "`branch`: agente top-level resolve pela skill `environment-preflight` (`.git/HEAD` → terminal → pergunta ao usuário); subagente usa a branch recebida do pai na linha `Branch:` do prompt. Nunca usar `main`/`master` por suposição."

**Arquivos a modificar**
- `.github/instructions/agent-tools-policy.instructions.md` — novo
- `.github/instructions/ai-usage-telemetry.instructions.md` — nota do campo `branch`

**Verificação**
- `grep -n "environment-preflight" .github/instructions/ai-usage-telemetry.instructions.md` → 1 ocorrência.
- Frontmatter da nova instruction válido.

---

### Fase 3 — Normalização do `tools:` nos agentes

**Objetivo**: R4.
**Pré-requisitos**: Fase 2. Recomenda-se executar 3 e 4 juntas por agente.

1. Aplicar a tabela (confirmar contra o corpo do agente; sem instrução de edição → sem `edit`):

| Agente | `tools:` proposto |
|--------|-------------------|
| fiserv-plan | `['read', 'search', 'web', 'execute', 'agent', 'vscode/memory', 'vscode/askQuestions', 'edit/createFile']` |
| fiserv-implementation | `['read', 'search', 'edit', 'execute', 'web', 'agent', 'vscode/memory', 'vscode/askQuestions']` |
| fiserv-dod | `['read', 'search', 'edit', 'execute', 'agent', 'vscode/memory', 'vscode/askQuestions']` |
| fiserv-tester | `['read', 'search', 'edit', 'execute', 'vscode/memory', 'vscode/askQuestions']` |
| fiserv-security | `['read', 'search', 'execute', 'web', 'vscode/memory', 'vscode/askQuestions']` |
| fiserv-reviewer | `['read', 'search', 'execute', 'vscode/memory', 'vscode/askQuestions']` |
| fiserv-architect | `['read', 'search', 'web', 'vscode/memory', 'vscode/askQuestions']` (+`execute` só se o corpo exigir comando) |
| fiserv-release | `['read', 'search', 'execute', 'vscode/memory', 'vscode/askQuestions']` |
| fiserv-techdocs | `['read', 'search', 'edit', 'execute', 'vscode/memory', 'vscode/askQuestions']` |
| fiserv-logger | `['read', 'search', 'edit', 'execute']` |
| fiserv-qa-specification | `['read', 'search', 'edit', 'execute', 'vscode/memory', 'vscode/askQuestions']` |
| fiserv-cucumber-bdd | `['read', 'search', 'edit', 'execute', 'vscode/askQuestions']` |
| fiserv-cucumber-automate | `['read', 'search', 'edit', 'execute', 'todo', 'vscode/memory', 'vscode/askQuestions']` |
| fiserv-dba | `['read', 'search', 'edit', 'execute', 'agent', 'vscode/memory', 'vscode/askQuestions']` |
| fiserv-ask, fiserv-qtest, fiserv-cucumber-automator, fiserv-zephyr-qtest-migration | sem alteração |

2. Não alterar `model`, `agents`, `handoffs` (indentação de `handoffs` preservada).

**Arquivos a modificar**
- 14 arquivos em `.github/agents/` — linha `tools:` (inserida após `description`/`argument-hint` onde não existe).

**Verificação**
- `grep -rnE "runInTerminal|editFiles|'runTests'|execute/getTerminalOutput|execute/testFailure" .github/agents` → nenhuma ocorrência no frontmatter.
- Cada agente com exatamente uma linha `tools:`.
- Manual (macOS **e** Windows): Chat view → botão direito → **Diagnostics** sem erro; `fiserv-dod` com `execute` desmarcado no seletor global ainda consegue executar comando quando necessário.

---

### Fase 4 — Corpo dos agentes e skills dependentes

**Objetivo**: R1, R2, R3, R5, R6.
**Pré-requisitos**: Fase 1.

1. `task-context-discovery/SKILL.md`: Passo 0 e revalidação (itens 1–2) → protocolo `environment-preflight` (top-level) ou branch herdada (subagente); `git rev-parse --show-toplevel` só como fallback de terminal; cache ganha `branch_source` (`git-head|terminal|user|parent`).
2. `hooks-preflight/SKILL.md`: "Fail-open" ganha o caso "terminal indisponível/negado" → aviso padronizado (uma vez) e seguir.
3. `fiserv-plan.agent.md`: Fase 0.5 passo 2 e "Persistência versionada" (`branchSlug`) → fluxo A; trocar `#tool:runInTerminal` por "ferramenta de terminal (`execute`)" nesses trechos; delegações a subagentes `fiserv-*` incluem `Branch:`.
4. `fiserv-implementation.agent.md`: "4. Concluir" — `.dod-pending` com fallback de comando por SO; branch via fluxo A; delegações incluem `Branch:`.
5. `fiserv-dod.agent.md`:
   - Início: se invocado com linha `Branch:` → usar (regra C); senão → fluxo A (com pergunta ao usuário se necessário).
   - "Sequência de orquestração": todo prompt para tester/security/architect/reviewer/techdocs/logger inclui `Branch: <branch>`.
   - "Persistência obrigatória em arquivo": `branch_slug` derivado da branch resolvida/herdada (nunca inventada).
   - "Integração com DoD Gate" / "Ações Finais": `touch .git/.dod-approved` e `git add` com fallback de comando por SO; relatório informa "DoD Gate **não** liberado automaticamente" quando cair no fallback.
6. `fiserv-techdocs.agent.md`: item 4 de "Como obter `{branch-ref}`" → herdada do pai quando subagente, senão fluxo A; "Crie o diretório antes do arquivo" sem terminal → aviso com `mkdir -p` / `New-Item -ItemType Directory -Force`; remover a frase "terminal, que este agente não tem disponível".
7. `fiserv-tester`, `fiserv-security`, `fiserv-reviewer`, `fiserv-architect`, `fiserv-logger`: seção curta "Branch" → regra C (herda do pai; top-level → fluxo A). `fiserv-tester`, `fiserv-qa-specification`, `fiserv-release`: sem terminal → aviso + relatório declara evidência não coletada (nunca reportar testes/cobertura como executados).
8. `fiserv-dba.agent.md`: delegações incluem `Branch:`.
9. `fiserv-ask.agent.md`: branch do marcador via leitura de `.git/HEAD` (fluxo A, sem terminal).

**Arquivos a modificar**
- Listados nos passos 1–9.

**Verificação**
- `grep -rn "rev-parse --abbrev-ref" .github/agents .github/skills` → apenas como fallback dentro de `environment-preflight` (e citações explícitas de fallback).
- `grep -rln "environment-preflight" .github/agents` inclui plan, implementation, dod, techdocs, tester, security, reviewer, architect, logger, release, qa-specification, dba, ask.
- `grep -n "Branch:" .github/agents/fiserv-dod.agent.md` → presente na sequência de orquestração.
- Cenários manuais (Windows e macOS), resultado esperado:
  - (a) `execute` desmarcado/indisponível → marcador com `branch=<branch real>` lido de `.git/HEAD`.
  - (b) worktree → branch da worktree.
  - (c) HEAD destacado → `detached-<sha7>`.
  - (d) `.git/HEAD` ilegível + sem terminal, agente top-level → pergunta a branch e só então prossegue/delega.
  - (e) DoD aprovado sem terminal → JSON gravado, aviso com `touch`/`New-Item` e `git add`, gate declarado como não liberado.
  - (f) `@fiserv-dod` orquestrando → marcadores de tester/security/reviewer/techdocs com a **mesma** branch do marcador do DoD; subagente invocado sem `Branch:` → resolve via `.git/HEAD` e o retorno informa a lacuna.

---

### Fase 5 — Distribuição e documentação

**Objetivo**: presets distribuem o que os agentes referenciam.
**Pré-requisitos**: Fases 1–4.

1. `app/manifest/assets-manifest.json`: adicionar `skills/environment-preflight` e `skills/hooks-preflight` a todo preset que inclui `skills/task-context-discovery`; adicionar `instructions/agent-tools-policy.instructions.md` a todo preset que inclui `instructions/agent-model-policy.instructions.md`; usar o mapa `dependencies` se for o mecanismo do copy engine para dependências de agente.
2. `docs/agents/README.md`: troubleshooting "Agente não identifica a branch / terminal indisponível (Windows, macOS, Linux)" e nota sobre o contrato `Branch:` entre pai e subagente.
3. `CHANGELOG.md` e `CATALOG.md` (se listar skills/instructions).

**Arquivos a modificar**
- `app/manifest/assets-manifest.json`, `docs/agents/README.md`, `CHANGELOG.md`, `CATALOG.md`.

**Verificação**
- `cd app && npm test` → `manifestIntegrity.test.ts` e `loadManifest.test.ts` passam.
- Instalação de um preset (ex.: `backend-java`) em diretório temporário contém `.github/skills/environment-preflight/` e `.github/skills/hooks-preflight/`.

---

### Fase Final — Validação DoD ⚠️ OBRIGATÓRIA

1. Concluídas todas as fases acima, invocar **obrigatoriamente**:
   ```
   @fiserv-dod Valide o DoD desta tarefa: Branch via .git/HEAD e aviso de ambiente
   ```
   Ou usar o botão **✅ Validate DoD** no agente `fiserv-plan`.
2. Aguardar decisão **APROVADO ✅** — sem aprovação, a tarefa não está concluída
3. Se **BLOQUEADO ❌**: corrigir os itens apontados e re-invocar `@fiserv-dod`

---

## Rastreabilidade e Estratégia de Testes

| Requisito / critério de aceite | Fase / arquivos | Nível e cenário de teste | Comando / evidência esperada |
|-------------------------------|----------------|-------------------------|-----------------------------|
| R1 — branch via `.git/HEAD` em Windows/macOS/Linux | F1, F4 | Manual (a)(b)(c) nos dois SOs | Marcador e `docs/reports/dod/<slug>.json` com branch real |
| R2 — top-level sem branch → pergunta; nunca `main` | F1, F2, F4 | Manual (d) | `askQuestions` exibido antes de delegar |
| R3 — aviso de permissão/capacidade por SO | F1, F4 | Manual (e) + `execute` negado | Bloco `⚠️ Ambiente 1Flow com capacidade reduzida` com comandos do SO |
| R4 — tools portáveis | F2, F3 | Grep + Diagnostics | Zero nomes legados; Diagnostics sem erro |
| R5 — DoD gera JSON e orienta gate/telemetria | F4 | Manual (e) | JSON gravado; comandos exibidos |
| R6 — subagente usa a branch do pai no marcador | F1, F2, F4 | Manual (f) | Marcadores dos subagentes com a mesma branch do pai |
| Distribuição pelos presets | F5 | Automatizado | `npm test` verde; preset contém a skill |
| Não regressão (modelos/handoffs) | F3 | Diagnostics + `git diff` | Nenhuma alteração em `model`/`handoffs` |

---

## Definition of Done (DoD)

| # | Critério | Aplicável? | Como verificar |
|---|----------|------------|----------------|
| 1 | Cobertura ≥ 90% | N/A — sem código TypeScript/bash alterado; `npm test` do `app/` continua verde | `cd app && npm test` |
| 2 | Segurança | ✅ sempre | `@fiserv-security` — GR-SEC-01..07 |
| 3 | Resiliência | N/A — sem integração externa | — |
| 4 | OpenAPI | N/A — sem endpoint | — |
| 5 | Code Review | ✅ sempre | `@fiserv-reviewer` — zero [BLOCKING] |
| 6 | TechDocs | ✅ sempre | `@fiserv-techdocs` — ADR-0013 + `docs/agents/README.md` |

> ⚠️ **Gate obrigatório**: ao concluir todas as fases, execute a **Fase Final — Validação DoD** ou use o botão **✅ Validate DoD**.
> A tarefa **NÃO está concluída** sem aprovação **APROVADO ✅** do `fiserv-dod`.

---

## TechDocs

**Feature slug**: `environment-preflight`
**O que documentar**:
- Protocolo de resolução de branch (top-level) e herança pai → subagente
- Aviso de capacidade reduzida e comandos por SO
- Política de `tools:` dos agentes
- ADR-0013

**Arquivo principal**: `docs/agents/README.md` (troubleshooting) + ADR-0013
**Atualizar também**: `docs/index.md` e `mkdocs.yml` nav (se existirem)

---

## Riscos e Guardrails

| Item | Detalhe |
|------|---------|
| Guardrails aplicáveis | GR-SEC-01, GR-SEC-03 |
| ADR necessário | Sim — `docs/adr/0013-resolucao-branch-e-capacidades-de-ambiente.md` |
| Escalação | nenhuma |
| SLO impact | Baixo — instruções de agentes; nenhum serviço em runtime |
| Risco: YAML inválido em `tools:` desabilita o agente em silêncio | Diagnostics em cada agente alterado |
| Risco: pai esquece a linha `Branch:` | Salvaguarda C.3 (subagente resolve via `.git/HEAD` e reporta a lacuna); verificado no cenário (f) |
| Risco: leitura de `.git/` bloqueada | Fallbacks terminal → pergunta (top-level) |
| Risco: `dod-gate/check-gate.sh` só bloqueia `run_in_terminal` | No harness Copilot o shell pode ter outro nome → gate não bloqueia. Fora do escopo; follow-up no ADR-0013 |
| Risco: hooks/telemetria no Windows sem Git Bash/jq/`chat.useHooks` | Não corrigido aqui; aviso orienta e o `doctor` diagnostica |

---

## Fluxo SDLC desta Tarefa

```
fiserv-plan (este plano)
  ↓ ▶ Start Implementation
fiserv-implementation (implementação SDLC)
  ↓ ✅ Validate DoD
fiserv-dod  →  fiserv-tester → fiserv-security → fiserv-architect → fiserv-reviewer → fiserv-techdocs
  ↓ 🚀 Release Check
fiserv-release
```

---

## Decisões e Escopo

- **Incluído**: skill `environment-preflight` (branch top-level, contrato de delegação, herança no subagente, capacidade reduzida); instruction `agent-tools-policy`; ajustes em `ai-usage-telemetry`, `task-context-discovery`, `hooks-preflight`; `tools:` portáveis e explícitos; fallbacks/avisos e linha `Branch:` nos agentes; presets do manifesto; ADR-0013; documentação.
- **Excluído deliberadamente**: CLI `1flow-sdlc` (`app/src`); scripts de hook (`check-gate.sh`, `run-hook.ps1`, telemetria); criar `.git/.dod-*` via ferramenta de edição; distribuir `.vscode/settings.json`.
- **Suposições**: aliases `execute`/`edit` aceitos nos dois harnesses (doc oficial); leitura de `.git/HEAD` por caminho absoluto funciona na maioria dos ambientes; o prompt de delegação chega íntegro ao subagente (texto livre controlado pelo pai).
