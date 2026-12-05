# Plano: Branch via .git/HEAD e aviso de ambiente

> Padronizar a resolução da branch atual nos agentes lendo `.git/HEAD` com a ferramenta de leitura (sem terminal, igual em Windows/macOS/Linux), com fallback para terminal e, por último, pergunta ao usuário — nunca assumir `main`. Normalizar o campo `tools:` dos agentes para aliases portáveis (`execute`, `edit`, ...) e criar um protocolo único de "capacidade reduzida" que avisa o usuário, por SO, quando terminal/hooks/telemetria não podem rodar.

**Branch**: `feature/LBCO-1432` | **Data**: 2026-11-16 | **Requisito/Spec**: solicitação do usuário nesta conversa + Jira LBCO-1432 ("Analise e ajuste de BOM no framework", status Development, sem descrição)
**Classificação de Risco**: 🟡 Médio — alteração transversal de governança (todos os agentes), sem endpoint, sem dado PCI/PII, sem mudança de runtime
**ADR necessário**: Sim — `docs/adr/0013-resolucao-branch-e-capacidades-de-ambiente.md`
**Task Context**: Nenhum (sem `docs/contexts/task/`; contexto obtido via `1flow-sdlc jira issue LBCO-1432 --refresh --json`, fonte `live`)
**Arquivo do plano**: `docs/plans/feature__LBCO-1432_resolucao-branch-git-head-e-aviso-de-ambiente-plan_v1.md` (repo onefiserv-flow-framework)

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
- Ações que exigem terminal sem alternativa declarada: `touch .git/.dod-pending` (implementation), `touch .git/.dod-approved` e `git add docs/reports/dod/<slug>.json` (dod), hooks-preflight (`npx --no-install 1flow-sdlc update ...`), consulta Jira (`1flow-sdlc jira issue`), `mkdir -p` (techdocs), execução de testes/cobertura.
- Três regras de slug coexistentes (devem ser documentadas juntas, não unificadas): DoD `branch_slug` (`/`→`__`); plano `branchSlug` (`/`→`__`, demais fora de `[A-Za-z0-9._-]`→`-`); marcador de telemetria (`tel_branch_slug()` em `.github/hooks/usage-telemetry/lib/common.sh`: `/`→`-`, remove `..`, demais→`-`).
- `skills/hooks-preflight` **não está em nenhum preset** do manifesto (só no `all` via grupo) — agentes de presets como `backend-java` referenciam uma skill não distribuída.
- `dod-gate/check-gate.sh` só reage a `tool_name == run_in_terminal`; no harness Copilot o nome da ferramenta de shell pode diferir (risco registrado, fora do escopo).
- Agent hooks dependem de `chat.useHooks` (pode estar desligado por policy — ADR-0002 da telemetria) e, no Windows, de Git Bash via `run-hook.ps1` (ADR-0012), que é fail-open silencioso.

## Verificação de Governança

| Gate / padrão aplicável | Evidência antes do design | Resultado após o design | Ação necessária |
|------------------------|---------------------------|-------------------------|-----------------|
| GR-SEC-01 (sem secrets) | Agentes não manipulam secrets | Conforme | Nenhum exemplo com token/URL interna nos textos novos — Fases 1–4 |
| GR-SEC-03 (sem PII/PCI) | Nome de branch não é PII | Conforme | Aviso e pergunta ao usuário pedem apenas nome de branch — Fase 1 |
| Política de modelos (`agent-model-policy`) | Campo `model` não muda | Conforme | Não alterar `model`/`agents` — Fase 3 |
| Regra cost tier orquestrador ≥ worker | DoD orquestra tester/security/reviewer/architect | Conforme | Sem mudança de modelos — Fase 3 |
| YAML de frontmatter falha em silêncio | Risco ao editar `tools:` em 16 arquivos | A esclarecer na verificação | Validar via Diagnostics do Chat em cada agente — Fase 3 |
| ADR para novo padrão | Novo padrão transversal (resolução de branch + aliases de tools) | Bloqueado até criar ADR | Criar ADR-0013 — Fase 1 |
| Telemetria (`ai-usage-telemetry`) | `branch` auto-declarado sem método | Conforme após ajuste | Regra: resolver via skill; se não resolver, omitir — Fase 2 |
| GR-OPS-01/03/07 | Sem endpoint, integração externa ou código com logs | N/A justificado | — |

## Arquitetura da Solução

**Mudança arquitetural**: Não — não altera componentes de runtime, hooks, CLI ou fluxo SDLC entre agentes; muda o **protocolo** que os agentes seguem (instruções) e a declaração de ferramentas. Diagrama: `N/A — sem mudança arquitetural`; o fluxo do protocolo está descrito abaixo em texto.

**Arquitetura atual**: cada agente resolve a branch de forma própria (terminal em plan/dod/task-context; `.git/HEAD` em techdocs; nenhum método nos demais), e ações de terminal não têm aviso padronizado quando a ferramenta não existe.

**Arquitetura proposta**: uma skill única `environment-preflight` vira a fonte do protocolo; instructions curtas apontam para ela; agentes referenciam a skill nos pontos onde hoje usam terminal para branch ou onde ações de terminal são obrigatórias.

| Componente / módulo | Responsabilidade | Alteração planejada | Interfaces / dependências |
|---------------------|------------------|---------------------|---------------------------|
| `.github/skills/environment-preflight/SKILL.md` | Protocolo de resolução de branch + detecção de capacidade + aviso por SO | novo | referenciado pelos agentes, por `task-context-discovery` e `hooks-preflight` |
| `.github/instructions/agent-tools-policy.instructions.md` | Regra de aliases portáveis no `tools:` | novo (`applyTo: .github/agents/**/*.agent.md`) | complementa `agent-model-policy` |
| `.github/instructions/ai-usage-telemetry.instructions.md` | Regra do campo `branch` do marcador | alterado (1–3 linhas) | skill `environment-preflight` |
| `.github/skills/task-context-discovery/SKILL.md` | Passo 0 + revalidação de cache | alterado | skill `environment-preflight` |
| `.github/skills/hooks-preflight/SKILL.md` | Preflight dos hooks | alterado (terminal indisponível → aviso padronizado) | skill `environment-preflight` |
| `.github/agents/*.agent.md` (16) | Declaração de tools e passos dependentes de terminal | alterado | instruction `agent-tools-policy` |
| `app/manifest/assets-manifest.json` | Distribuição por preset | alterado | `manifestIntegrity.test.ts` |
| `docs/adr/0013-...md`, `docs/agents/README.md`, `CHANGELOG.md`, `CATALOG.md` | Decisão e documentação | novo/alterado | — |

**Fluxos e contratos** — protocolo de resolução de branch (por repositório, inclusive multi-root):
1. Ler `<raiz-do-repo>/.git` com a ferramenta de leitura (caminho absoluto, separador nativo do SO).
   - Se `.git` for **arquivo** (worktree/submódulo): ler a linha `gitdir: <caminho>` (relativo à raiz do repo ou absoluto) e usar `<gitdir>/HEAD`.
   - Se `.git` for **diretório**: usar `.git/HEAD`.
2. Interpretar `HEAD` (remover `\r`/BOM antes de comparar — arquivos podem ter CRLF no Windows):
   - `ref: refs/heads/<branch>` → branch = `<branch>` (pode conter `/`); `source=git-head`.
   - 40/64 caracteres hexadecimais → HEAD destacado → `detached-<sha7>`; `source=git-head`.
   - Não precisa de `packed-refs`: o nome da branch está no próprio `HEAD`.
3. Falhou a leitura (arquivo inexistente, acesso negado, conteúdo inesperado) **e** há ferramenta `execute` → `git rev-parse --abbrev-ref HEAD` (mesmo comando em PowerShell, cmd, bash, zsh); `source=terminal`.
4. Ainda sem resultado: se o agente pode perguntar (`vscode/askQuestions`), perguntar o nome da branch; `source=user`.
5. Sem possibilidade de perguntar (ex.: subagente): **omitir** `branch=` no marcador e emitir o aviso; para o JSON do DoD, não gravar com slug inventado — avisar e pedir ao usuário que informe a branch (decisão do usuário).
6. **Nunca** assumir `main`/`master` nem reaproveitar branch de cache sem revalidar.
7. Registrar `branch_source` no cache `/memories/session/task-context.md`.

Tabela única de slugs (documentada na skill, sem unificar comportamento existente): DoD `/`→`__`; plano `/`→`__` + demais→`-`; marcador `/`→`-` (igual a `tel_branch_slug()`).

**Protocolo de capacidade reduzida** (mesma skill):
- Detectar: ferramenta `execute` ausente da lista de ferramentas do agente, chamada negada pelo usuário/política, ou falha ao iniciar processo (shell inexistente, `ExecutionPolicy`, `command not found`).
- Emitir **uma vez por execução** um bloco padronizado `⚠️ Ambiente 1Flow com capacidade reduzida` com: capacidade afetada, impacto (ex.: "DoD Gate não será liberado", "telemetria pode atribuir à branch errada", "testes/cobertura não executados") e correção por SO.
- Tabela de comandos manuais por SO (decisão do usuário: sem criar `.git/.dod-*` via ferramenta de edição):

| Ação | macOS/Linux (bash/zsh) | Windows PowerShell | Windows Git Bash |
|------|------------------------|--------------------|------------------|
| Marcar DoD pendente | `touch .git/.dod-pending` | `New-Item -ItemType File -Force .git/.dod-pending \| Out-Null` | `touch .git/.dod-pending` |
| Liberar DoD Gate | `touch .git/.dod-approved` | `New-Item -ItemType File -Force .git/.dod-approved \| Out-Null` | `touch .git/.dod-approved` |
| Versionar relatório DoD | `git add docs/reports/dod/<slug>.json` | idem | idem |
| Branch atual | `git rev-parse --abbrev-ref HEAD` | idem | idem |
| Hooks/telemetria | `npx --no-install 1flow-sdlc update --target . --check --json` | idem (um comando por linha; PowerShell 5.1 não aceita `&&`) | idem |
| Diagnóstico completo | `npx --no-install 1flow-sdlc doctor` | idem | idem |

- Checklist de remediação no aviso: habilitar `execute` no seletor de ferramentas do chat / conferir `tools:` do agente; confiar no workspace; agent hooks exigem `chat.useHooks` (pode estar bloqueado por policy corporativa) e, no Windows, Git for Windows (Git Bash) e `ExecutionPolicy` sem bloqueio por GPO (`Get-ExecutionPolicy -List`); telemetria exige `jq` e Python funcional (o `doctor` já reporta).

**Aspectos transversais**: sem dados sensíveis; o aviso nunca imprime caminhos de usuário além do relativo ao repo; fail-open preservado (exceto JSON do DoD sem slug, que pede confirmação).
**Compatibilidade e transição**: aliases `execute`/`edit`/`read`/`search`/`agent`/`web`/`todo` são suportados no harness Copilot e no Local; `edit/createFile`, `vscode/memory`, `vscode/askQuestions` mantidos como referências qualificadas. Rollback: `git revert` do commit (somente Markdown/JSON).
**Decisões e alternativas**:
- Escolhida: skill compartilhada + instruction curta. Rejeitadas: (a) repetir o protocolo em cada agente (duplicação, deriva); (b) instruction `applyTo: "**"` com o protocolo inteiro (custo de tokens em 100% dos turnos — ver AGENTS.md "Disciplina de contexto"); (c) checagens no CLI (fora do escopo por decisão do usuário).
- Escolhida: `.git/HEAD` via leitura em vez de `git rev-parse` como primeira opção — sem processo externo, sem permissão de terminal, mesmo comportamento em todos os SOs.

## Estrutura do Projeto

```text
onefiserv-flow-framework/
├── .github/
│   ├── agents/
│   │   ├── fiserv-plan.agent.md             # alterado — tools + branch via skill (Fase 0.5 e Persistência)
│   │   ├── fiserv-implementation.agent.md   # alterado — tools + .dod-pending com fallback manual por SO
│   │   ├── fiserv-dod.agent.md              # alterado — tools explícitos + branch_slug via skill + .dod-approved/git add com fallback
│   │   ├── fiserv-techdocs.agent.md         # alterado — tools + seção {branch-ref} aponta para a skill; mkdir com fallback
│   │   ├── fiserv-tester.agent.md           # alterado — tools explícitos + aviso se testes não puderem rodar
│   │   ├── fiserv-security.agent.md         # alterado — tools explícitos
│   │   ├── fiserv-reviewer.agent.md         # alterado — tools explícitos
│   │   ├── fiserv-architect.agent.md        # alterado — tools explícitos
│   │   ├── fiserv-release.agent.md          # alterado — tools explícitos
│   │   ├── fiserv-logger.agent.md           # alterado — tools normalizados
│   │   ├── fiserv-qa-specification.agent.md # alterado — tools normalizados + Jira com aviso
│   │   ├── fiserv-cucumber-bdd.agent.md     # alterado — tools normalizados
│   │   ├── fiserv-cucumber-automate.agent.md# alterado — tools normalizados
│   │   ├── fiserv-dba.agent.md              # alterado — tools normalizados
│   │   ├── fiserv-ask.agent.md              # alterado — apenas referência à skill para o marcador (sem terminal)
│   │   └── fiserv-qtest / cucumber-automator / zephyr  # preservados (já portáveis)
│   ├── instructions/
│   │   ├── agent-tools-policy.instructions.md   # novo — aliases portáveis e regras do campo tools
│   │   └── ai-usage-telemetry.instructions.md   # alterado — regra do campo branch
│   └── skills/
│       ├── environment-preflight/SKILL.md       # novo — branch + capacidade + aviso por SO
│       ├── task-context-discovery/SKILL.md      # alterado — Passo 0 e revalidação delegam à skill
│       └── hooks-preflight/SKILL.md             # alterado — terminal indisponível → aviso padronizado
├── app/manifest/assets-manifest.json            # alterado — presets incluem environment-preflight, hooks-preflight, agent-tools-policy
├── docs/
│   ├── adr/0013-resolucao-branch-e-capacidades-de-ambiente.md  # novo
│   ├── agents/README.md                         # alterado — troubleshooting Windows/macOS/Linux
│   └── plans/feature__LBCO-1432_resolucao-branch-git-head-e-aviso-de-ambiente-plan_v1.md  # este plano
├── CATALOG.md                                   # alterado — nova skill/instruction (se o catálogo listar skills)
└── CHANGELOG.md                                 # alterado
```

**Decisão de estrutura**: segue os padrões locais — protocolos reutilizáveis em `skills/` (como `task-context-discovery`, `hooks-preflight`), políticas de frontmatter de agentes em `instructions/` com `applyTo` restrito (como `agent-model-policy`), decisões em `docs/adr/`.
**Artefatos do plano**: `/memories/session/plan.md` (sessão) e este arquivo versionado.

## Controle de Complexidade

| Complexidade / desvio | Por que é necessário | Alternativa mais simples rejeitada e motivo | ADR / aprovação necessária |
|----------------------|----------------------|--------------------------------------------|----------------------------|
| Declarar `tools:` explícito em 6 agentes que hoje herdam o seletor | Sem `tools:`, o terminal depende do que o usuário marcou (causa do caso Windows) | Manter herança — mantém o problema | ADR-0013 |
| Fallback em 4 níveis para branch | Cobrir leitura bloqueada, worktree e subagente | Só `.git/HEAD` — falha em worktree e sem aviso | ADR-0013 |

## Fases de Implementação

### Fase 1 — Skill `environment-preflight` e ADR-0013

**Objetivo e critérios de aceite atendidos**: R1 (branch via `.git/HEAD` cross-platform), R2 (pergunta/aviso quando não resolver), R3 (aviso de permissão/capacidade por SO).
**Pré-requisitos**: nenhum.

1. Criar `.github/skills/environment-preflight/SKILL.md` com frontmatter no padrão das skills existentes (`name`, `description` com gatilhos: "branch atual", "terminal indisponível", "execute desmarcado", "Windows", "capacidade reduzida"), contendo: protocolo de branch (passos 1–7 acima, incluindo worktree, HEAD destacado, CR/BOM), tabela de slugs, protocolo de capacidade reduzida, tabela de comandos por SO, checklist de remediação e o formato exato do bloco de aviso.
2. Criar `docs/adr/0013-resolucao-branch-e-capacidades-de-ambiente.md` (template `templates/adr/README.md`) com contexto (caso Windows, doc de aliases do VS Code), decisão, alternativas rejeitadas e consequências (incluindo o risco do `check-gate.sh`).

**Arquivos a modificar**
- `.github/skills/environment-preflight/SKILL.md` — novo
- `docs/adr/0013-resolucao-branch-e-capacidades-de-ambiente.md` — novo

**Verificação**
- `bash scripts/validate-skills.sh` → sem erros para a nova skill.
- Revisão manual: os 4 formatos de `HEAD` (branch com `/`, destacado, `.git` arquivo com `gitdir:`, CRLF) têm resultado descrito.

---

### Fase 2 — Instructions

**Objetivo**: R1/R4 (regra única para `tools:` e para o `branch` do marcador).
**Pré-requisitos**: Fase 1.

1. Criar `.github/instructions/agent-tools-policy.instructions.md` (`applyTo: ".github/agents/**/*.agent.md"`): aliases permitidos (`execute`, `read`, `edit`, `search`, `agent`, `web`, `todo`) + qualificados mantidos (`edit/createFile`, `vscode/memory`, `vscode/askQuestions`); proibido nomes legados (`runInTerminal`, `editFiles`, `runTests`, `execute/getTerminalOutput`, `execute/testFailure`); todo agente declara `tools:`; agente que manda executar comando deve ter `execute` **e** referenciar `environment-preflight` para o caso de indisponibilidade; não usar `#tool:runInTerminal` no corpo — escrever "ferramenta de terminal (`execute`)".
2. Em `.github/instructions/ai-usage-telemetry.instructions.md`, na nota abaixo da tabela de campos: "`branch` deve ser resolvido pelo protocolo da skill `environment-preflight` (leitura de `.git/HEAD`); se não for possível resolver, **omita** o rótulo — nunca use `main`/`master` por suposição". Manter o texto curto (instruction `applyTo: "**"`).

**Arquivos a modificar**
- `.github/instructions/agent-tools-policy.instructions.md` — novo
- `.github/instructions/ai-usage-telemetry.instructions.md` — nota do campo `branch`

**Verificação**
- `grep -n "environment-preflight" .github/instructions/ai-usage-telemetry.instructions.md` → 1 ocorrência.
- Frontmatter da nova instruction válido (abre/fecha `---`, `applyTo` entre aspas).

---

### Fase 3 — Normalização do `tools:` nos agentes

**Objetivo**: R4 (terminal disponível por declaração, não pelo seletor).
**Pré-requisitos**: Fase 2. *Paralelo com Fase 4 por arquivo, mas recomenda-se fazer 3 e 4 juntas por agente.*

1. Aplicar a tabela abaixo (confirmar cada item contra o corpo do agente; se o corpo não manda editar arquivos, não incluir `edit`):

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
| fiserv-ask, fiserv-qtest, fiserv-cucumber-automator, fiserv-zephyr-qtest-migration | sem alteração (já portáveis) |

2. Não alterar `model`, `agents`, `handoffs` (respeitar indentação de `handoffs` — YAML falha em silêncio).

**Arquivos a modificar**
- 14 arquivos em `.github/agents/` listados acima — linha `tools:` (e inserção onde não existe, logo após `description`/`argument-hint`).

**Verificação**
- `grep -rnE "runInTerminal|editFiles|'runTests'|execute/getTerminalOutput|execute/testFailure" .github/agents` → nenhuma ocorrência no frontmatter.
- Para cada agente: `grep -c "^tools:" <arquivo>` = 1.
- Manual (macOS **e** Windows): Chat view → botão direito → **Diagnostics** sem erro de frontmatter; selecionar `fiserv-dod` com `execute` desmarcado no seletor global e confirmar que o agente ainda executa `git rev-parse` quando necessário.

---

### Fase 4 — Corpo dos agentes e skills dependentes

**Objetivo**: R1/R2/R3 aplicados nos pontos de uso.
**Pré-requisitos**: Fase 1.

1. `.github/skills/task-context-discovery/SKILL.md`: Passo 0 e regra de revalidação (itens 1–2) passam a "resolver branch/worktree pelo protocolo `environment-preflight`"; manter `git rev-parse --show-toplevel` apenas como fallback de terminal; cache ganha `branch_source`.
2. `.github/skills/hooks-preflight/SKILL.md`: em "Fail-open", adicionar caso "ferramenta de terminal indisponível/negada" → emitir aviso padronizado da `environment-preflight` (uma vez) e seguir.
3. `fiserv-plan.agent.md`: Fase 0.5 passo 2 e "Persistência versionada do plano" (`branchSlug`) → branch pelo protocolo; trocar `#tool:runInTerminal` por "ferramenta de terminal (`execute`)" nesses trechos; Fase 0.0 referencia o aviso quando o terminal não estiver disponível.
4. `fiserv-implementation.agent.md`: seção "4. Concluir" — `touch .git/.dod-pending` com fallback: sem terminal, exibir o comando por SO (tabela da skill) e pedir ao usuário que execute; adicionar regra "branch do marcador via `environment-preflight`".
5. `fiserv-dod.agent.md`: "Persistência obrigatória em arquivo" — `branch_slug` derivado da branch resolvida pela skill; se não resolvida, não gravar com slug inventado: pedir a branch (ou, em subagente, avisar e indicar o comando). "Integração com DoD Gate" e "Ações Finais" — `touch .git/.dod-approved` e `git add` com fallback de comando manual por SO; o relatório visual informa explicitamente "DoD Gate **não** liberado automaticamente" quando cair no fallback.
6. `fiserv-techdocs.agent.md`: item 4 de "Como obter `{branch-ref}`" referencia a skill (cobre worktree/destacado); "Crie o diretório antes do arquivo" — sem terminal, avisar e indicar `mkdir -p` / `New-Item -ItemType Directory -Force`; remover a frase "terminal, que este agente não tem disponível" (incorreta: o agente declara terminal).
7. `fiserv-tester.agent.md`, `fiserv-qa-specification.agent.md` (consulta Jira), `fiserv-release.agent.md`: quando comandos não puderem rodar, emitir o aviso e declarar no relatório que a evidência não foi coletada (nunca reportar cobertura/testes como executados).
8. `fiserv-ask.agent.md`: uma linha — branch do marcador via leitura de `.git/HEAD` (protocolo `environment-preflight`), sem terminal.

**Arquivos a modificar**
- Listados nos passos 1–8.

**Verificação**
- `grep -rn "rev-parse --abbrev-ref" .github/agents .github/skills` → ocorrências apenas como fallback dentro de `environment-preflight` (e citações explícitas de fallback).
- `grep -rln "environment-preflight" .github/agents` inclui plan, implementation, dod, techdocs, tester, qa-specification, release, ask.
- Cenários manuais (Windows e macOS), resultado esperado:
  - (a) `execute` desmarcado/indisponível → marcador traz `branch=<branch real>` lido de `.git/HEAD`.
  - (b) worktree (`git worktree add`) → branch da worktree, não do repo principal.
  - (c) HEAD destacado (`git checkout <sha>`) → `detached-<sha7>`.
  - (d) `.git/HEAD` ilegível + sem terminal → agente pergunta a branch; como subagente → marcador sem `branch=` + aviso.
  - (e) DoD aprovado sem terminal → JSON gravado, aviso com comandos `touch`/`New-Item` e `git add`, gate declarado como não liberado.

---

### Fase 5 — Distribuição e documentação

**Objetivo**: garantir que os presets distribuam o que os agentes referenciam.
**Pré-requisitos**: Fases 1–4.

1. `app/manifest/assets-manifest.json`: adicionar `skills/environment-preflight` e `skills/hooks-preflight` (gap atual) a todo preset que já inclui `skills/task-context-discovery`; adicionar `instructions/agent-tools-policy.instructions.md` a todo preset que inclui `instructions/agent-model-policy.instructions.md`; adicionar dependências `agents/fiserv-dod.agent.md`/`fiserv-plan`/`fiserv-implementation` → `skills/environment-preflight` se o mapa `dependencies` for o mecanismo usado para isso.
2. `docs/agents/README.md`: seção de troubleshooting "Agente não identifica a branch / terminal indisponível (Windows, macOS, Linux)" apontando para a skill e para `1flow-sdlc doctor`.
3. `CHANGELOG.md` e `CATALOG.md` (se listar skills/instructions): registrar nova skill, nova instruction e ADR-0013.

**Arquivos a modificar**
- `app/manifest/assets-manifest.json`, `docs/agents/README.md`, `CHANGELOG.md`, `CATALOG.md`.

**Verificação**
- `cd app && npm test` → `manifestIntegrity.test.ts` e `loadManifest.test.ts` passam.
- `cd app && npx 1flow-sdlc` (ou comando de dry-run existente do preset) em diretório temporário para um preset (ex.: `backend-java`) → contém `.github/skills/environment-preflight/` e `.github/skills/hooks-preflight/`.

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
| R1 — branch identificada via `.git/HEAD` em Windows/macOS/Linux | F1, F4 — skill, plan, dod, techdocs, task-context | Manual cenários (a)(b)(c) nos dois SOs | Marcador e `docs/reports/dod/<slug>.json` com branch real |
| R2 — sem branch → pergunta ou aviso, nunca `main` | F1, F2, F4 | Manual cenário (d) | `askQuestions` exibido; ou marcador sem `branch=` + aviso |
| R3 — aviso de permissão/capacidade por SO (terminal, hooks, telemetria) | F1, F4 — skill, hooks-preflight, implementation, dod, tester | Manual cenário (e) + `execute` negado | Bloco `⚠️ Ambiente 1Flow com capacidade reduzida` com comandos do SO |
| R4 — tools configurados de forma portável | F2, F3 | Grep + Diagnostics | Zero nomes legados; Diagnostics sem erro |
| R5 — DoD gera JSON e orienta gate/telemetria | F4 — dod | Manual cenário (e) | JSON gravado; comandos `touch`/`New-Item` e `git add` exibidos |
| Distribuição pelos presets | F5 — manifesto | Teste automatizado | `npm test` verde; preset contém a skill |
| Não regressão (modelos/handoffs) | F3 | Diagnostics + `git diff` restrito a `tools:` | Nenhuma alteração em `model`/`handoffs` |

---

## Definition of Done (DoD)

| # | Critério | Aplicável? | Como verificar |
|---|----------|------------|----------------|
| 1 | Cobertura ≥ 90% | N/A — sem código TypeScript/bash alterado; `npm test` do `app/` deve continuar verde | `cd app && npm test` |
| 2 | Segurança | ✅ sempre | `@fiserv-security` — GR-SEC-01..07 (textos novos sem secrets/URLs internas) |
| 3 | Resiliência | N/A — sem integração externa | — |
| 4 | OpenAPI | N/A — sem endpoint | — |
| 5 | Code Review | ✅ sempre | `@fiserv-reviewer` — zero [BLOCKING] |
| 6 | TechDocs | ✅ sempre | `@fiserv-techdocs` — ADR-0013 + `docs/agents/README.md` |

> ⚠️ **Gate obrigatório**: ao concluir todas as fases, execute a **Fase Final — Validação DoD** acima ou use o botão **✅ Validate DoD**.
> A tarefa **NÃO está concluída** sem aprovação **APROVADO ✅** do `fiserv-dod`.

---

## TechDocs

**Feature slug**: `environment-preflight`
**O que documentar**:
- Protocolo de resolução de branch e ordem de fallback
- Aviso de capacidade reduzida e comandos por SO
- Política de `tools:` dos agentes
- ADR-0013

**Arquivo principal**: `docs/agents/README.md` (seção troubleshooting) + ADR-0013
**Atualizar também**: `docs/index.md` e `mkdocs.yml` nav (se existirem)

---

## Riscos e Guardrails

| Item | Detalhe |
|------|---------|
| Guardrails aplicáveis | GR-SEC-01, GR-SEC-03 |
| ADR necessário | Sim — `docs/adr/0013-resolucao-branch-e-capacidades-de-ambiente.md` |
| Escalação | nenhuma |
| SLO impact | Baixo — instruções de agentes; nenhum serviço em runtime |
| Risco: YAML inválido em `tools:` desabilita o agente em silêncio | Validar com Diagnostics em cada agente alterado |
| Risco: leitura de `.git/` bloqueada pelo harness/política | Coberto pelos fallbacks terminal → pergunta → omitir |
| Risco: `dod-gate/check-gate.sh` só bloqueia `run_in_terminal` | No harness Copilot o nome da ferramenta de shell pode ser outro → gate não bloqueia. **Fora do escopo** (scripts de hook); registrar no ADR-0013 como follow-up |
| Risco: hooks/telemetria no Windows sem Git Bash/jq/`chat.useHooks` | Não corrigido aqui (sem mudança de CLI/hook); o aviso orienta o usuário e o `doctor` existente diagnostica |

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

- **Incluído**: nova skill `environment-preflight`; nova instruction `agent-tools-policy`; ajuste em `ai-usage-telemetry`, `task-context-discovery`, `hooks-preflight`; `tools:` portáveis e explícitos nos agentes; fallbacks e avisos nos corpos de plan/implementation/dod/techdocs/tester/qa-specification/release/ask; presets do manifesto; ADR-0013; documentação.
- **Excluído deliberadamente**: mudanças no CLI `1flow-sdlc` (`app/src`, decisão do usuário); mudanças em scripts de hook (`check-gate.sh`, `run-hook.ps1`, telemetria); criar `.git/.dod-*` via ferramenta de edição (decisão do usuário: apenas instruir comando manual por SO); distribuir `.vscode/settings.json`.
- **Suposições**: aliases `execute`/`edit` são aceitos nos dois harnesses (doc oficial); a ferramenta de leitura consegue ler `.git/HEAD` por caminho absoluto na maioria dos ambientes; nomes de presets/estrutura do manifesto permanecem os atuais.
