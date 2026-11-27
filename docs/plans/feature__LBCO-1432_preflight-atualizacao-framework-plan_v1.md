# Plano: Preflight de atualização do framework nos agentes

> Todo agente `fiserv-*` top-level passa a verificar, no início da execução, se existe versão mais nova do CLI global `onefiserv-ai-flow` (cache TTL 24h) e, havendo, pergunta ao usuário se deseja atualizar agora via `1flow-sdlc update --yes`. A abordagem reutiliza o `update --check` existente (enriquecido para consumo por agente), cria a skill `framework-update-preflight` e corrige a invocação do `npm` no Windows, que hoje impede o `update --yes` de funcionar nessa plataforma.

**Branch**: `feature/LBCO-1432` | **Data**: 2026-11-16 | **Requisito/Spec**: solicitação do usuário nesta conversa (Jira `LBCO-1432` trata de BOM — não corresponde a este recurso)
**Classificação de Risco**: 🟡 Médio — altera comportamento inicial de 12 agentes e o caminho de execução de `npm install -g`; sem dados PCI/PII, sem endpoint novo
**ADR necessário**: Sim — `docs/adr/0014-preflight-de-atualizacao-e-invocacao-npm-cross-platform.md`
**Task Context**: Nenhum (Jira da branch consultado ao vivo, escopo divergente)
**Arquivo do plano**: `docs/plans/feature__LBCO-1432_preflight-atualizacao-framework-plan_v1.md` (repo onefiserv-flow-framework)

> Observação de preflight: hooks de telemetria verificados (`update --target . --check --json` → `applicable=true`, `ok=true`).

---

## Contexto Técnico

| Aspecto | Situação / decisão | Evidência ou pendência |
|---------|-------------------|-----------------------|
| Linguagem e versão | TypeScript (CLI Node), Markdown (agentes/skills) | `app/package.json` (`engines.node >=20`) |
| Dependências principais | Somente `node:*` built-ins; nenhuma dependência nova | `app/src/update/*.ts` |
| Persistência | Cache de versão em `~/.onefiserv-ai-flow/version-check.json` (`os.homedir()`, cross-platform); recusa do usuário em `/memories/session/framework-update.md` | `app/src/update/versionCache.ts` |
| Testes e ferramentas | Vitest (`npm test` → `vitest run`), `scripts/validate-skills.sh`, `app/tests/manifestIntegrity.test.ts` | `app/package.json`, `app/tests/` |
| Plataforma | CLI global npm em macOS, Linux e Windows (PowerShell, cmd, Git Bash) | `app/src/cli/index.ts` |
| Metas de performance | Preflight com cache válido: sem rede (< 1 s); cache expirado: limitado por `REGISTRY_FETCH_TIMEOUT_MS` (3 s) + fallback `npm view` (3 s) | `app/src/update/constants.ts` |
| Restrições | Nunca atualizar sem aprovação explícita (ADR-0001); fail-open; sem `sudo`; sem `jq` obrigatório (Windows) | `docs/adr/0001-auto-update-cli-e-notificacao-de-versao.md` |
| Escala e escopo | 12 agentes, 1 skill nova, 4 módulos do CLI, presets do manifesto | `.github/agents/`, `app/manifest/assets-manifest.json` |

## Verificação de Governança

| Gate / padrão aplicável | Evidência antes do design | Resultado após o design | Ação necessária |
|------------------------|---------------------------|-------------------------|-----------------|
| ADR-0001 — atualização só com aprovação explícita | `runSelfUpdate` exige `--yes`; mensagem orienta agentes a pedir aprovação | Conforme | Skill pergunta via `vscode/askQuestions` antes de `--yes` (Fase 3) |
| GR-SEC-01 — sem secrets | Registry autenticado via `.npmrc` do usuário; CLI nunca lê token | Conforme | Nenhum token em logs/JSON de saída (Fase 2) |
| Injeção de comando (OWASP A03) | `shell: false` + regex de versão em `runUpdate.ts` | Conforme com controle novo | Fallback com shell no Windows só após allowlist estrita de todos os argumentos (Fase 1) |
| Compatibilidade Windows | `execFile("npm", …, { shell: false })` e `spawnSync("npm", …)` falham no Windows (`npm.cmd` → ENOENT/EINVAL após CVE-2024-27980) | Bloqueado hoje → Conforme após Fase 1 | Helper de invocação do npm (Fase 1) |
| GR-OPS-03 — timeout em integração externa | Timeout 3 s no fetch HTTP e no `npm view` | Conforme | Manter; `npm install -g` sem timeout (operação explicitamente aprovada, interativa) |
| GR-OPS-01 — OpenAPI | Sem endpoint REST | N/A — CLI local | — |
| GR-OPS-07 — logging estruturado | CLI escreve stdout/JSON, sem logger de serviço | N/A — ferramenta de linha de comando | — |
| Política de ferramentas de agentes | `agent-tools-policy.instructions.md` | Conforme | Nenhuma ferramenta nova no `tools:`; só agentes que já têm `execute` + `vscode/askQuestions` |
| Telemetria `[1flow-usage]` | Allowlist fechada | Conforme | Nenhum rótulo novo; resultado do preflight não vai para o marcador |

## Arquitetura da Solução

**Mudança arquitetural**: Sim. Os agentes passam a disparar o fluxo de atualização global do CLI (antes só manual ou banner passivo), e a invocação do `npm` ganha uma estratégia por plataforma.

**Arquitetura atual**:
- `1flow-sdlc update [--check] [--yes]` → `runSelfUpdate` ([app/src/update/runUpdate.ts](../../app/src/update/runUpdate.ts)) sempre consulta o registry (sem cache), retorna `{ updateAvailable, message }` e instala via `execFile("npm", ["install","-g",…], { shell:false })`.
- Banner passivo pós-comando via `checkForUpdateNotification` ([app/src/update/notifier.ts](../../app/src/update/notifier.ts)) com cache TTL 24h e kill-switch `ONEFISERV_AI_FLOW_NO_UPDATE_CHECK=1`.
- Agentes executam apenas `hooks-preflight` (`update --target`) — nenhuma verificação de versão do CLI.

**Arquitetura proposta**:
- Novo `app/src/update/npmCommand.ts` centraliza "como invocar o npm" por plataforma; `runUpdate.ts` e `npmViewClient.ts` passam a usá-lo.
- `update --check --json` passa a aceitar `--max-age <segundos>` (reutiliza o cache do notifier) e retorna campos estruturados.
- Nova skill `.github/skills/framework-update-preflight/SKILL.md` com o protocolo do agente; 12 agentes a referenciam em um passo novo, antes do `hooks-preflight`.

| Componente / módulo | Responsabilidade | Alteração planejada | Interfaces / dependências |
|---------------------|------------------|---------------------|---------------------------|
| `app/src/update/npmCommand.ts` | Resolver comando/argumentos do npm por plataforma | novo | consumido por `runUpdate.ts`, `npmViewClient.ts` |
| `app/src/update/runUpdate.ts` | Check/instalação global | alterado (cache, campos JSON, kill-switch, helper npm, erro EACCES acionável) | `versionCache.ts`, `npmCommand.ts` |
| `app/src/update/npmViewClient.ts` | Fallback `npm view` | alterado (usar helper) | `npmCommand.ts` |
| `app/src/cli/args.ts` | Parsing de flags | alterado (`--max-age` válido em `update --check`) | `index.ts` |
| `app/src/cli/index.ts` | Roteamento `update` | alterado (repassar `maxAgeMs`) | `runSelfUpdate` |
| `.github/skills/framework-update-preflight/` | Protocolo do agente | novo | `environment-preflight`, `vscode/askQuestions`, `vscode/memory` |
| 12 `.github/agents/*.agent.md` | Executar o preflight | alterado (passo novo) | skill acima |
| `app/manifest/assets-manifest.json` | Distribuir a skill | alterado (presets que já têm `hooks-preflight`) | `manifestIntegrity.test.ts` |

**Fluxos e contratos**:
- Saída de `update --check --json` (retrocompatível — campos existentes mantidos):
  `{ updateAvailable, message, currentVersion, latestVersion|null, source: "cache"|"registry"|"unavailable"|"disabled", checkedAt|null }`
- Saída de `update --yes --json`: mesmos campos + `installed: boolean`, `errorCode?: "EACCES"|"NPM_NOT_FOUND"|"UNSAFE_ARGS"|"NPM_FAILED"`.
- Fluxo do agente: verificar marca de sessão → `update --check --json --max-age 86400` → se `updateAvailable` → pergunta → `update --yes --json` → reverificação com `--max-age 0` → seguir com a tarefa original.

**Aspectos transversais**:
- Segurança: argumentos sempre em array; no fallback com shell (só Windows, só se `npm-cli.js` não for localizado), todos os argumentos validados pela allowlist `^[A-Za-z0-9:/._~@=+-]+$` (exclui `& | ^ < > " % ( ) espaço`); argumento reprovado → `errorCode=UNSAFE_ARGS`, sem execução. Agente nunca usa `sudo`.
- Resiliência: fail-open em todo o fluxo; registry indisponível → `source=unavailable`, agente segue.
- Performance: cache de 24h evita rede na maioria das execuções.

**Compatibilidade e transição**: campos JSON apenas adicionados; `update --check` sem `--max-age` mantém o comportamento atual (sempre consulta o registry). `--max-age` com `update --yes` ou `update --target` é rejeitado com erro claro. Rollback: reverter os commits; agentes sem a skill instalada no repo consumidor simplesmente não executam o passo (a referência fica sem efeito até o próximo `init`).

**Decisões e alternativas**:
- Invocação npm no Windows: **escolhida** `process.execPath` + `<dir do node>/node_modules/npm/bin/npm-cli.js` (sem shell, sem risco de injeção, cobre instalador oficial, nvm-windows, Volta e fnm), com fallback `npm.cmd` + `shell:true` + allowlist. **Rejeitadas**: `shell:true` incondicional (amplia a superfície de injeção); dependência `cross-spawn` (adiciona dependência a um CLI hoje sem dependências — ver ADR-0002).
- Verificação pós-update: **escolhida** reverificação com `update --check --max-age 0`, sem confiar só no exit code. No Windows, substituir o shim `1flow-sdlc.cmd` enquanto ele roda pode gerar falso erro de exit code.
- Onde guardar a recusa: **escolhida** memória de sessão (decisão do usuário: "só nesta conversa"). **Rejeitado**: adiamento persistente em `~/.onefiserv-ai-flow`.

### Diagrama de Arquitetura

```mermaid
flowchart TD
    user["Usuário (VS Code Chat Local)"] --> agent["Agente fiserv-* top-level"]
    agent -->|"lê/grava marca da conversa"| mem[("/memories/session/framework-update.md")]
    agent -->|"terminal: update --check --json --max-age 86400"| cli["1flow-sdlc (CLI global)"]
    cli -->|"leitura/escrita TTL 24h"| cache[("~/.onefiserv-ai-flow/version-check.json")]
    cli -->|"HTTPS 3s / fallback npm view"| registry["Nexus npm registry"]
    agent -->|"vscode/askQuestions"| user
    agent -->|"aprovado: update --yes --json"| cli
    cli --> npmcmd["npmCommand.ts (novo)"]
    npmcmd -->|"macOS/Linux: npm"| npm["npm install -g onefiserv-ai-flow@X"]
    npmcmd -->|"Windows: node + npm-cli.js | fallback npm.cmd validado"| npm
    agent -->|"em seguida"| hooks["hooks-preflight (existente)"]
```

**Delta arquitetural**: adicionados a skill `framework-update-preflight`, o passo no início dos agentes, `npmCommand.ts`, o uso do cache por `update --check --max-age` e os campos JSON. Alterados `runUpdate.ts` e `npmViewClient.ts`, que passam a usar o helper. Preservados o banner passivo, o kill-switch, o `update --target` e o `hooks-preflight`. Nada removido.

## Estrutura do Projeto

```text
onefiserv-flow-framework/
├── .github/
│   ├── agents/
│   │   ├── fiserv-plan.agent.md               # alterado — Passo 0.1
│   │   ├── fiserv-implementation.agent.md     # alterado — Passo 0.1
│   │   ├── fiserv-dod.agent.md                # alterado — Passo 0.1
│   │   ├── fiserv-security.agent.md           # alterado — Passo 0.1
│   │   ├── fiserv-reviewer.agent.md           # alterado — Passo 0.1
│   │   ├── fiserv-tester.agent.md             # alterado — Passo 0.1
│   │   ├── fiserv-techdocs.agent.md           # alterado — Passo 0.1
│   │   ├── fiserv-release.agent.md            # alterado — Passo 0.1
│   │   ├── fiserv-qa-specification.agent.md   # alterado — Passo 0.1
│   │   ├── fiserv-cucumber-automate.agent.md  # alterado — Passo 0.1
│   │   ├── fiserv-cucumber-bdd.agent.md       # alterado — Passo 0.1 (sem vscode/memory: marca só no contexto da conversa)
│   │   └── fiserv-dba.agent.md                # alterado — Passo 0.1
│   └── skills/
│       └── framework-update-preflight/
│           └── SKILL.md                       # novo — protocolo do agente
├── app/
│   ├── manifest/assets-manifest.json          # alterado — skill nos presets com hooks-preflight
│   ├── docs/Install-doc.md                    # alterado — seção "Atualização"
│   ├── src/
│   │   ├── cli/args.ts                        # alterado — --max-age em update --check
│   │   ├── cli/index.ts                       # alterado — repassa maxAgeMs
│   │   └── update/
│   │       ├── npmCommand.ts                  # novo — invocação npm cross-platform
│   │       ├── npmViewClient.ts               # alterado — usa npmCommand
│   │       └── runUpdate.ts                   # alterado — cache, campos JSON, kill-switch, errorCode
│   └── tests/
│       ├── npmCommand.test.ts                 # novo
│       ├── runUpdate.test.ts                  # alterado
│       ├── npmViewClient.test.ts              # novo ou alterado (se existir)
│       ├── cliArgs.test.ts                    # alterado
│       └── cliCommandsIntegration.test.ts     # alterado
├── docs/
│   ├── adr/0014-preflight-de-atualizacao-e-invocacao-npm-cross-platform.md  # novo
│   └── agents/README.md                       # alterado — passo novo
├── CATALOG.md                                 # alterado — skill nova
└── CHANGELOG.md                               # alterado
```

**Decisão de estrutura**: o helper fica em `app/src/update/`, ao lado dos únicos consumidores. A skill segue o mesmo padrão de `hooks-preflight` e `environment-preflight` (uma pasta com `SKILL.md` e frontmatter `name/description/category/appliesTo/version`).
**Artefatos do plano**: `/memories/session/plan.md` e este arquivo versionado.

## Controle de Complexidade

| Complexidade / desvio | Por que é necessário | Alternativa mais simples rejeitada e motivo | ADR / aprovação necessária |
|----------------------|----------------------|--------------------------------------------|----------------------------|
| Duas estratégias de invocação do npm no Windows | `npm.cmd` não pode ser executado sem shell (Node ≥ 20.12.2) | `shell:true` sempre: amplia superfície de injeção | ADR-0014 |
| Passo replicado em 12 agentes | Cada agente top-level é ponto de entrada independente | Instruction `applyTo: "**"`: custo de tokens em 100% dos turnos (AGENTS.md, disciplina de contexto) | ADR-0014 |

## Fases de Implementação

### Fase 1 — Invocação do npm cross-platform (CLI)

**Objetivo e critérios de aceite atendidos**: CA-04 (Windows/macOS/Linux), CA-06 (segurança)
**Pré-requisitos**: nenhum

1. Criar `app/src/update/npmCommand.ts` com `resolveNpmInvocation(args, { platform, execPath, exists })`, parametrizado para permitir testes:
   - `darwin`/`linux`: `{ file: "npm", args, shell: false }`.
   - `win32`: se `path.join(path.dirname(execPath), "node_modules", "npm", "bin", "npm-cli.js")` existir → `{ file: execPath, args: [npmCli, ...args], shell: false }`.
   - `win32` sem `npm-cli.js`: validar cada argumento contra a allowlist; aprovado → `{ file: "npm.cmd", args, shell: true }`; reprovado → `{ error: "UNSAFE_ARGS" }`.
2. `runUpdate.ts`: substituir a chamada fixa ao `npm` (linha 80) pelo helper; mapear `EACCES`/`EPERM` → `errorCode=EACCES` com mensagem acionável (configurar `npm config set prefix` para diretório do usuário; nunca sugerir `sudo` automático) e `ENOENT` → `NPM_NOT_FOUND`. *Depende do passo 1.*
3. `npmViewClient.ts`: usar o helper em `spawnSync`, preservando o timeout e o fail-open. *Paralelo com passo 2.*

**Arquivos a modificar**
- `app/src/update/npmCommand.ts` — novo
- `app/src/update/runUpdate.ts` — invocação, `errorCode`
- `app/src/update/npmViewClient.ts` — invocação

**Verificação**
- `cd app && npm test -- npmCommand runUpdate npmViewClient` — cenários com `platform` mockado: darwin, linux, win32 com `npm-cli.js`, win32 sem `npm-cli.js` com args válidos, win32 com registry contendo `&`/`"`/`%` → `UNSAFE_ARGS` sem chamar `execFile`.
- Critério de saída: nenhum caminho executa shell com argumento não validado.

---

### Fase 2 — `update --check` consumível por agente (CLI)

**Objetivo e critérios de aceite atendidos**: CA-01 (cache 24h), CA-02 (JSON estruturado), CA-05 (kill-switch)
**Pré-requisitos**: Fase 1 (para `errorCode` de instalação); passos 1-2 paralelos à Fase 1

1. `args.ts`: aceitar `--max-age <segundos>` em `update` quando `--check` presente; rejeitar com `--yes`/`--target` (mensagem clara); manter a regra atual para `jira`. Generalizar o campo (`maxAgeSeconds`) mantendo `jiraMaxAgeSeconds` como alias interno, se reduzir o diff.
2. `runUpdate.ts`: novo input `maxAgeMs?`; com `checkOnly && maxAgeMs` → ler `readVersionCache()`; cache dentro da idade → `source=cache` sem rede; senão consultar o registry e gravar `writeVersionCache` (mesmo arquivo do notifier). Em toda consulta live, gravar o cache.
3. `runUpdate.ts`: retornar `currentVersion`, `latestVersion`, `source`, `checkedAt`; com `ONEFISERV_AI_FLOW_NO_UPDATE_CHECK=1` e `checkOnly` → `{ updateAvailable:false, source:"disabled" }` sem rede.
4. `index.ts`: repassar `maxAgeMs`; `--json` serializa o resultado completo; exit code 0 em `--check` (inclusive `unavailable`), 1 só em falha de instalação com `--yes`.
5. `--help` (`args.ts` linha 256): atualizar descrição de `--max-age` ("jira issue e update --check").

**Arquivos a modificar**
- `app/src/cli/args.ts`, `app/src/cli/index.ts`, `app/src/update/runUpdate.ts`

**Verificação**
- `cd app && npm test` — `runUpdate.test.ts`: cache fresco (sem chamar `resolveLatestVersion`), cache expirado (consulta e grava), `--max-age 0` força rede, kill-switch, registry indisponível → `source=unavailable` + exit 0; `cliArgs.test.ts`: `--max-age` aceito em `update --check`, rejeitado em `update --yes`/`--target`; `cliCommandsIntegration.test.ts`: binário real `update --check --json --max-age 86400` com cache semeado em `HOME`/`USERPROFILE` temporário.
- Regressão: suítes `updateNotifier.test.ts` e `runLocalUpdate.test.ts` inalteradas e verdes.

---

### Fase 3 — Skill `framework-update-preflight` e integração nos agentes

**Objetivo e critérios de aceite atendidos**: CA-01, CA-03 (aprovação explícita), CA-07 (recusa só na conversa), CA-08 (fail-open), CA-09 (só top-level)
**Pré-requisitos**: contrato JSON da Fase 2 definido (a redação pode correr em paralelo)

1. Criar `.github/skills/framework-update-preflight/SKILL.md` com:
   - **Quando**: agente invocado diretamente pelo usuário. Pular quando o prompt contém a linha `Branch:` (subagente — seção B/C de `environment-preflight`). Pular quando `/memories/session/framework-update.md` já existir nesta conversa (`checked`/`declined`/`updated`).
   - **Comando** (idêntico em zsh, bash, PowerShell, cmd e Git Bash — sem `&&`, pipes ou `2>&1`): `1flow-sdlc update --check --json --max-age 86400`; se "comando não encontrado" → `npx --no-install 1flow-sdlc update --check --json --max-age 86400` (mesmo padrão do `jira issue`).
   - **Interpretação**: o agente lê o JSON da saída do terminal, sem `jq`. `updateAvailable=false` → gravar `checked` e seguir em silêncio. `source=unavailable|disabled` → seguir em silêncio.
   - **Pergunta** (`vscode/askQuestions`, `allowFreeformInput=false`): "Nova versão do 1Flow disponível: {latest} (atual: {current}). Atualizar o CLI global agora?" com opções "Atualizar agora" e "Agora não (perguntar novamente em outra conversa)".
   - **Aprovado**: `1flow-sdlc update --yes --json` → reverificar com `1flow-sdlc update --check --json --max-age 0`; sucesso se `currentVersion == latestVersion` (ignorar exit code do passo anterior no Windows). Gravar `updated`. Exibir uma linha de confirmação.
   - **Falha**: `errorCode=EACCES` → orientar `npm config set prefix` (por SO, tabela) e o comando manual `npm install -g onefiserv-ai-flow@{latest} --registry=<registry>`; nunca executar `sudo`/`Start-Process -Verb RunAs`. Demais erros → mensagem retornada + comando manual. Gravar `failed` e seguir com a tarefa (fail-open).
   - **Recusado**: gravar `declined` e seguir com a tarefa.
   - **Sem terminal/CLI**: seguir sem aviso extra (não duplicar o aviso de `environment-preflight` seção D).
   - **Sem `vscode/memory`** (ex.: `fiserv-cucumber-bdd`): guardar a decisão no contexto da própria conversa.
   - **Telemetria**: não adicionar campos ao `[1flow-usage]`; listar `framework-update-preflight` em `skills=` apenas quando o passo executar.
2. Inserir em cada um dos 12 agentes um bloco curto "Passo 0.1 — Atualização do framework (top-level)" logo após o Passo 0 (harness) e antes do `hooks-preflight`, apenas referenciando a skill (sem duplicar o protocolo): `fiserv-plan`, `fiserv-implementation`, `fiserv-dod`, `fiserv-security`, `fiserv-reviewer`, `fiserv-tester`, `fiserv-techdocs`, `fiserv-release`, `fiserv-qa-specification`, `fiserv-cucumber-automate`, `fiserv-cucumber-bdd`, `fiserv-dba`. Fora: `fiserv-architect`, `fiserv-ask`, `fiserv-cucumber-automator` (sem `execute`), `fiserv-logger`, `fiserv-qtest`, `fiserv-zephyr-qtest-migration` (sem `vscode/askQuestions`).
3. `assets-manifest.json`: adicionar `skills/framework-update-preflight` em todos os presets que hoje contêm `skills/hooks-preflight` (linhas 98, 121, 179, 229, 296).
4. Atualizar a tabela de comandos por SO em `.github/skills/environment-preflight/SKILL.md` (seção D) com a linha "Verificar atualização do CLI".

**Arquivos a modificar**
- `.github/skills/framework-update-preflight/SKILL.md` — novo
- 12 arquivos `.github/agents/*.agent.md` listados acima
- `app/manifest/assets-manifest.json`, `.github/skills/environment-preflight/SKILL.md`

**Verificação**
- `bash scripts/validate-skills.sh` — skill nova válida.
- `cd app && npm test -- manifestIntegrity` — presets resolvem a pasta nova.
- Verificação manual (por SO — macOS zsh, Linux bash, Windows PowerShell 5.1 e Git Bash): (a) cache semeado com versão maior → agente pergunta; (b) "Agora não" → segundo turno da mesma conversa não pergunta; nova conversa pergunta; (c) "Atualizar agora" → `npm ls -g onefiserv-ai-flow` mostra a versão nova; (d) `ONEFISERV_AI_FLOW_NO_UPDATE_CHECK=1` → nenhuma pergunta; (e) `fiserv-plan` delegando para `fiserv-architect`/`fiserv-implementation` → subagente não pergunta.

---

### Fase 4 — Documentação e ADR

**Objetivo e critérios de aceite atendidos**: rastreabilidade da decisão; CA-04
**Pré-requisitos**: Fases 1-3 (conteúdo final)

1. `docs/adr/0014-preflight-de-atualizacao-e-invocacao-npm-cross-platform.md` — contexto, as decisões e alternativas acima, relação com ADR-0001 (estende, não substitui) e ADR-0012 (Windows).
2. `app/docs/Install-doc.md` — nova seção "Atualização": `update --check`, `--max-age`, `--yes`, kill-switch, `EACCES` por SO, preflight dos agentes.
3. `CATALOG.md` (skill nova, Multi-stack, Experimental), `CHANGELOG.md`, `docs/agents/README.md` (passo de inicialização dos agentes).

**Verificação**
- Links relativos válidos; exemplos de comando idênticos aos do `--help`.

---

### Fase Final — Validação DoD ⚠️ OBRIGATÓRIA

1. Concluídas todas as fases acima, invocar **obrigatoriamente**:
   ```
   @fiserv-dod Valide o DoD desta tarefa: Preflight de atualização do framework nos agentes
   ```
   Ou usar o botão **✅ Validate DoD** no agente `fiserv-plan`.
2. Aguardar decisão **APROVADO ✅** — sem aprovação, a tarefa não está concluída
3. Se **BLOQUEADO ❌**: corrigir os itens apontados e re-invocar `@fiserv-dod`

---

## Rastreabilidade e Estratégia de Testes

| Requisito / critério de aceite | Fase / arquivos | Nível e cenário de teste | Comando / evidência esperada |
|-------------------------------|----------------|-------------------------|-----------------------------|
| CA-01 Verificação automática no início do agente, com cache 24h | F2 `runUpdate.ts`; F3 skill/agentes | Unitário: cache fresco sem rede; manual (a) | `npm test -- runUpdate`; pergunta exibida |
| CA-02 JSON estruturado (`currentVersion`, `latestVersion`, `source`) | F2 `runUpdate.ts`, `index.ts` | Integração: binário real `--check --json` | `cliCommandsIntegration` verde |
| CA-03 Atualizar só com confirmação explícita | F3 skill | Manual (a)/(c); revisão da skill | Nenhum `--yes` sem resposta "Atualizar agora" |
| CA-04 Funciona em macOS, Linux e Windows | F1 `npmCommand.ts`; F3 comandos sem sintaxe de shell | Unitário com `platform` mockado; manual nos 4 shells | `npm test -- npmCommand`; checklist manual (c) por SO |
| CA-05 Kill-switch respeitado | F2 | Unitário + manual (d) | `source=disabled`, sem rede |
| CA-06 Sem injeção de comando no fallback Windows | F1 | Unitário negativo (`&`, `"`, `%`) | `UNSAFE_ARGS`, `execFile` não chamado |
| CA-07 Recusa vale só para a conversa | F3 skill | Manual (b) | Sem segunda pergunta na mesma conversa |
| CA-08 Fail-open (sem rede, sem CLI, EACCES) | F1/F2/F3 | Unitário (`unavailable`, `EACCES`); manual sem rede | Tarefa original prossegue |
| CA-09 Subagentes não perguntam | F3 agentes | Manual (e) | Pergunta só no agente top-level |
| Regressão: banner, `update --target`, `jira --max-age` | — | Suítes existentes | `updateNotifier`, `runLocalUpdate`, `cliArgs` verdes |

---

## Definition of Done (DoD)

| # | Critério | Aplicável? | Como verificar |
|---|----------|------------|----------------|
| 1 | Cobertura ≥ 90% | ✅ | `cd app && npx vitest run --coverage` — delta de `app/src/update/*` e `app/src/cli/args.ts` ≥ 90% |
| 2 | Segurança | ✅ sempre | `@fiserv-security` — foco em injeção no fallback `shell:true` e ausência de `sudo`/elevação |
| 3 | Resiliência | ✅ | `@fiserv-architect` — timeouts de registry preservados, fail-open |
| 4 | OpenAPI | N/A | Sem endpoint REST |
| 5 | Code Review | ✅ sempre | `@fiserv-reviewer` — zero [BLOCKING] |
| 6 | TechDocs | ✅ sempre | `@fiserv-techdocs` — `docs/framework-update-preflight/README.md` |

> ⚠️ **Gate obrigatório**: ao concluir todas as fases, execute a **Fase Final — Validação DoD** acima ou use o botão **✅ Validate DoD**.
> A tarefa **NÃO está concluída** sem aprovação **APROVADO ✅** do `fiserv-dod`.

---

## TechDocs

**Feature slug**: `framework-update-preflight`
**O que documentar**:
- Comportamento do preflight nos agentes (quando roda, quando pula, opções da pergunta)
- Contrato JSON de `update --check`/`--yes` e flag `--max-age`
- Variáveis: `ONEFISERV_AI_FLOW_NO_UPDATE_CHECK`, `ONEFISERV_AI_FLOW_REGISTRY`
- Estratégia de invocação do npm por SO e solução de `EACCES`
- Decisão ADR-0014

**Arquivo principal**: `docs/framework-update-preflight/README.md`
**Atualizar também**: `docs/index.md` e `mkdocs.yml` nav (se existirem)

> Após a implementação: **📄 Generate TechDocs** (botão acima)

---

## Riscos e Guardrails

| Item | Detalhe |
|------|---------|
| Guardrails aplicáveis | GR-SEC-01, GR-OPS-03, ADR-0001 (aprovação explícita) |
| ADR necessário | Sim — ADR-0014 |
| Escalação | `fiserv-security` (revisão do fallback com shell) |
| SLO impact | Baixo — fail-open; latência máxima ~6 s só quando o cache expira (1x/24h) |
| Risco: `EACCES` em `npm -g` (Node do sistema em macOS/Linux) | Mensagem acionável com `npm config set prefix`; nunca elevar privilégio |
| Risco: shim `.cmd` substituído durante execução (Windows) | Sucesso medido pela reverificação, não pelo exit code |
| Risco: proxy/registry privado sem `.npmrc` | `source=unavailable`, agente segue; fallback `npm view` usa credenciais do usuário |
| Risco: CLI atualizado e `.github` do repo defasado | Fora do escopo (decisão do usuário) — registrado como possível evolução |

---

## Fluxo SDLC desta Tarefa

```
fiserv-plan (este plano)
  ↓ ▶ Start Implementation
fiserv-implementation (implementação SDLC)
  ↓ 🔒 Security Pre-flight  [recomendado: fallback shell no Windows]
fiserv-security
  ↓ ✅ Validate DoD
fiserv-dod  →  fiserv-tester → fiserv-security → fiserv-architect → fiserv-reviewer → fiserv-techdocs
  ↓ 🚀 Release Check
fiserv-release
```

---

## Decisões e Escopo

- **Incluído**: verificação com cache 24h, pergunta e atualização do CLI global; correção da invocação do npm no Windows; skill + 12 agentes; manifesto; docs/ADR.
- **Excluído deliberadamente**: re-sincronização dos assets `.github` do repositório (decisão do usuário); adiamento persistente entre conversas; preflight em agentes sem `execute` ou `vscode/askQuestions`; registro do job em CI Windows (não há pipeline Windows identificado — validação manual).
- **Suposições**: em Windows, o `npm-cli.js` fica em `<dir do node.exe>/node_modules/npm/bin/` nas instalações suportadas (instalador oficial, nvm-windows, Volta, fnm) — confirmar na verificação manual; o recurso pertence à branch `feature/LBCO-1432`, ou será movido para uma branch própria antes da implementação.
