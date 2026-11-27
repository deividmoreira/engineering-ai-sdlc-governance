# ADR-0013: Resolução de branch via `.git/HEAD` e protocolo de capacidade de ambiente

**Data**: 2026-11-16
**Status**: Aceito
**Contexto**: `onefiserv-flow-framework` (`.github/agents/*.agent.md`, `.github/skills/environment-preflight/`, `.github/skills/task-context-discovery/`, `.github/skills/hooks-preflight/`, `.github/instructions/agent-tools-policy.instructions.md`, `.github/instructions/ai-usage-telemetry.instructions.md`)
**Decisores**: Time de plataforma AI SDLC (decisão do usuário responsável pela task LBCO-1432)
**Relacionado**: [ADR-0012 — Suporte a Windows nos agent hooks](0012-suporte-windows-hooks.md), [ADR-0011 — Normalização UTF-8 sem BOM e LF](0011-normalizacao-utf8-sem-bom-e-lf.md), [ADR-0002 da telemetria — Telemetria sem agent hooks](../../.github/hooks/usage-telemetry/adr/0002-telemetria-sem-agent-hooks.md)

---

## Contexto e problema

Em uma sessão real no VS Code no Windows, um agente Fiserv SDLC (modo de consulta, sem ferramenta de terminal habilitada) emitiu o marcador de telemetria `[1flow-usage]` com `branch=main`, enquanto a branch real de trabalho era `feature/LBCO-1432` (confirmável em `.git/HEAD`). A causa raiz tem duas camadas:

1. **Dependência de terminal para identificar a branch.** Os agentes `fiserv-plan`, `fiserv-dod` e a skill `task-context-discovery` resolvem a branch atual exclusivamente via `git rev-parse --abbrev-ref HEAD`, executado pela ferramenta de terminal. Quando essa ferramenta está indisponível (desmarcada no seletor, workspace não confiável, ou nome de ferramenta não reconhecido pelo harness), a identificação falha silenciosamente.
2. **Nomes de ferramenta legados no campo `tools:`.** A documentação atual do harness Copilot do VS Code ("Custom agent file reference") define como nomes de ferramenta portáveis `execute`, `read`, `edit`, `search`, `agent`, `web` e `todo` — e qualquer nome fora dessa lista (ou das referências qualificadas, como `vscode/memory`) é **ignorado silenciosamente**, sem erro visível. Diversos agentes deste framework declaram `runInTerminal`, `editFiles`, `runTests`, `execute/getTerminalOutput` e `execute/testFailure` — nomes do harness Local do VS Code, que está descontinuado a partir de fevereiro de 2027. Seis agentes (`fiserv-dod`, `fiserv-tester`, `fiserv-security`, `fiserv-reviewer`, `fiserv-architect`, `fiserv-release`) não declaram `tools:` de forma alguma, ficando inteiramente dependentes do que o usuário tiver marcado manualmente no seletor de ferramentas do chat.

Adicionalmente, quando um agente delega a um subagente `fiserv-*` (ex.: `fiserv-dod` orquestrando `fiserv-tester`/`fiserv-security`/`fiserv-reviewer`/`fiserv-techdocs`), não havia nenhum mecanismo para repassar a branch já identificada pelo pai — cada subagente tentaria (e poderia falhar) resolver a branch de forma independente, com risco de divergência entre os marcadores de telemetria emitidos na mesma execução.

**Drivers de decisão**:
- A identificação da branch deve funcionar de forma idêntica em Windows, macOS e Linux, e não deve depender de permissão de terminal.
- Nenhum agente deve assumir `main`/`master` por suposição quando não conseguir identificar a branch real.
- Subagentes de uma mesma execução devem reportar a mesma branch no marcador de telemetria.
- Ações que hoje exigem terminal sem alternativa (`.git/.dod-pending`, `.git/.dod-approved`, `git add` do relatório de DoD, criação de diretório) precisam de um aviso padronizado e de um comando equivalente para cada sistema operacional, em vez de falhar em silêncio.

---

## Opções consideradas

### Opção A — Ler `.git/HEAD` diretamente como primeiro método, com fallback para terminal e depois pergunta ao usuário (escolhida)

Cada agente top-level lê `.git` (arquivo ou diretório — cobre worktree/submódulo) e interpreta `HEAD` com a ferramenta de leitura de arquivo, sem processo externo. Só recorre ao terminal se a leitura falhar, e só pergunta ao usuário se nem a leitura nem o terminal resolverem. Nunca assume `main`.

- **Prós**: funciona em qualquer SO sem variação de sintaxe; não depende de `execute` estar habilitado; já é o método usado com sucesso por `fiserv-techdocs` para obter `{branch-ref}`.
- **Contras**: precisa tratar CRLF/BOM (arquivo pode ter sido gravado por ferramenta Windows) e o caso de `.git` ser um arquivo (worktree).

### Opção B — Manter resolução via terminal, mas exigir que `tools:` sempre declare `execute`

- **Prós**: menor mudança de protocolo.
- **Contras**: não resolve o caso em que o usuário desmarcou `execute` no seletor, workspace não confiável, ou o harness não suporta terminal nesta sessão; continua dependente de uma permissão externa ao agente.

### Opção C — Subagente sempre resolve a própria branch de forma independente (sem herdar do pai)

- **Prós**: simplicidade, sem necessidade de contrato de delegação.
- **Contras**: risco real de divergência entre marcadores de telemetria da mesma execução (ex.: pai resolveu via pergunta ao usuário, subagente não tem turno interativo e cairia em `main` por suposição ou omitiria sempre); duplica leitura/terminal sem necessidade.

---

## Decisão

1. **Leitura de `.git/HEAD` como primeiro método de resolução de branch**, cobrindo worktree (`.git` como arquivo com `gitdir:`), HEAD destacado e normalização de CRLF/BOM — documentado na nova skill `.github/skills/environment-preflight/SKILL.md`. Fallback: terminal (`git rev-parse --abbrev-ref HEAD`), depois pergunta ao usuário. Nunca assumir `main`/`master`.
2. **Contrato de delegação `Branch: <branch-original>`**: todo agente pai que invoca um subagente `fiserv-*` inclui essa linha no prompt de delegação; o subagente usa esse valor no próprio marcador `[1flow-usage]`, sem perguntar ao usuário nem resolver por conta própria — exceto como salvaguarda, se a linha estiver ausente.
3. **Normalização do campo `tools:`** de todos os agentes para os nomes portáveis do harness atual (`execute`, `read`, `edit`, `search`, `agent`, `web`, `todo` + referências qualificadas como `vscode/memory`, `vscode/askQuestions`, `edit/createFile`), declarados explicitamente em todo agente — nova instruction `.github/instructions/agent-tools-policy.instructions.md`.
4. **Protocolo único de aviso de capacidade reduzida**, com tabela de comandos equivalentes por sistema operacional (bash/zsh, PowerShell, Git Bash) para as ações que hoje dependem de terminal sem alternativa.

---

## Consequências

- **Positivas**: identificação de branch robusta independente de permissão de terminal e de sistema operacional; marcadores de telemetria coerentes entre agente pai e subagentes na mesma execução; agentes param de depender silenciosamente do estado do seletor de ferramentas do usuário.
- **Negativas / Riscos**:
  - O hook `dod-gate/check-gate.sh` só reconhece a ferramenta de terminal pelo nome técnico `run_in_terminal`; no harness Copilot o nome observado pode diferir, o que faria o gate não bloquear corretamente. **Fora do escopo desta mudança** (scripts de hook não foram alterados) — registrado aqui como follow-up para avaliação futura.
  - Hooks de telemetria e agent hooks no Windows continuam dependentes de Git Bash, `jq`, Python funcional e da configuração `chat.useHooks` — esta ADR não altera esses mecanismos; apenas padroniza o aviso ao usuário quando a capacidade está reduzida, recomendando `npx --no-install 1flow-sdlc doctor` para diagnóstico.
  - Qualquer erro de sintaxe YAML introduzido ao normalizar `tools:` pode desabilitar um agente silenciosamente — mitigado verificando o painel de Diagnostics do Chat em cada agente alterado.

---

## Referências

- `.github/skills/environment-preflight/SKILL.md`
- `.github/instructions/agent-tools-policy.instructions.md`
- Documentação oficial VS Code — "Custom agent file reference", seção Tools (harness Copilot: aliases portáveis; harness Local depreciado em fev/2027)
