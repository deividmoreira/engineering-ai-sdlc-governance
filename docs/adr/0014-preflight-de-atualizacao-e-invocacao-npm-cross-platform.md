# ADR-0014: Preflight de atualização do framework nos agentes e invocação do npm cross-platform

**Data**: 2026-11-16
**Status**: Aceito
**Contexto**: `onefiserv-flow-framework` (`app/src/update/`, `app/src/cli/`, `.github/agents/*.agent.md`, `.github/skills/framework-update-preflight/`)
**Decisores**: Time de plataforma AI SDLC (decisão do usuário responsável pela task LBCO-1432)
**Relacionado**: [ADR-0001 — Auto-update do CLI e notificação de versão](0001-auto-update-cli-e-notificacao-de-versao.md), [ADR-0012 — Suporte a Windows nos agent hooks](0012-suporte-windows-hooks.md), [ADR-0013 — Resolução de branch e capacidades de ambiente](0013-resolucao-branch-e-capacidades-de-ambiente.md)

---

## Contexto e problema

O ADR-0001 estabeleceu que o CLI `1flow-sdlc` nunca se atualiza sozinho — o usuário precisa rodar `update --check`/`update --yes` manualmente, ou aceitar o banner passivo exibido ao final de `init`/`help`. Na prática, isso significa que é fácil um usuário (ou um agente operando em seu nome) trabalhar por semanas com uma versão desatualizada do framework sem perceber, especialmente quando o fluxo de trabalho gira em torno dos agentes `fiserv-*` e raramente invoca o CLI diretamente.

Ao investigar como fechar esse gap sem violar o princípio de "nunca atualizar sem aprovação explícita" do ADR-0001, dois problemas adicionais, não relacionados entre si, precisavam ser resolvidos antes que um agente pudesse chamar `update --yes` com segurança:

1. **`update --check` não é consumível por um agente sem gerar rede a cada execução.** O comando sempre consulta o registry a cada chamada — não havia como reaproveitar o cache de 24h já usado pelo banner passivo (`~/.onefiserv-ai-flow/version-check.json`), nem uma saída JSON com os campos necessários (`currentVersion`, `latestVersion`, `source`) para um agente decidir se deve perguntar ao usuário.
2. **`update --yes` está quebrado no Windows.** A instalação sempre invoca `execFile("npm", installArgs, { shell: false })`. No Windows, `npm` não é um executável — é um script (`npm.cmd`), e o Node não consegue executá-lo com `shell:false` (falha com `ENOENT`). O fallback `npm view` (`spawnSync("npm", ...)`) tem o mesmo problema. Isso significa que, antes desta mudança, nenhum usuário Windows conseguia rodar `update --yes` com sucesso — um agente que tentasse isso automaticamente falharia silenciosamente ou exigiria workaround manual.

**Drivers de decisão**:
- Preservar integralmente a garantia do ADR-0001: nenhuma atualização sem confirmação explícita do usuário.
- A verificação deve ser barata o suficiente para rodar no início de toda execução de agente `fiserv-*` sem adicionar latência perceptível na maioria das vezes (cache de 24h).
- A correção da invocação do `npm` não pode introduzir uma superfície de injeção de comando nova — qualquer fallback com shell precisa validar os argumentos antes de executar.
- A recusa do usuário em uma conversa não deve silenciar a pergunta permanentemente (ao contrário do cache de versão, a decisão de "não quero atualizar agora" é efêmera, escopada à conversa).

---

## Opções consideradas

### Invocação do `npm` no Windows

**Opção A — Invocar `node` diretamente contra `npm-cli.js` (escolhida)**

`process.execPath` (o mesmo `node` já em execução) + caminho absoluto para `<dir do node>/node_modules/npm/bin/npm-cli.js`, sem shell. Cobre o instalador oficial do Node para Windows, nvm-windows, Volta e fnm — todos colocam `node_modules/npm` ao lado do `node.exe`.

- **Prós**: nenhuma superfície de injeção de comando (sem shell, argumentos em array); não depende de `PATH` para resolver `npm`; usa exatamente o mesmo `npm` que a instalação do Node já embute.
- **Contras**: precisa localizar o arquivo em disco antes de decidir a estratégia; instalações atípicas (npm standalone, symlinks customizados) podem não ter o arquivo nesse caminho.

**Opção B — `shell:true` incondicional com `npm.cmd`**

- **Prós**: simplicidade — uma única estratégia para todas as plataformas.
- **Contras**: amplia a superfície de injeção de comando (argumentos passam por interpretação do `cmd.exe`); a partir do Node ≥ 20.12.2 (correção da CVE-2024-27980), o comportamento de `shell:true` no Windows mudou de forma que arrays de argumentos com certos caracteres podem ser escapados de forma inesperada, tornando o comportamento menos previsível do que parecia antes da correção.

**Opção C — Dependência `cross-spawn` (ou equivalente)**

- **Prós**: solução testada e amplamente usada na comunidade Node para esse problema específico.
- **Contras**: o CLI é deliberadamente zero-dependency (ver ADR-0002 — renderização de terminal sem bibliotecas de terceiros) — adicionar uma dependência de runtime só para este caso quebraria essa propriedade sem necessidade, já que o problema é resolvível com `node:child_process` + `node:path` puros.

**Decisão**: Opção A como estratégia primária, com fallback explícito para `npm.cmd` + `shell:true` **somente** quando o `npm-cli.js` não é encontrado — e, mesmo nesse fallback, cada argumento é validado contra uma allowlist (`^[A-Za-z0-9:/._~@=+-]+$`) antes de montar o comando. Um argumento fora da allowlist (ex.: contendo `&`, `|`, `"`, `%`, espaço) nunca chega a ser executado — o CLI retorna `errorCode: "UNSAFE_ARGS"` e orienta o comando manual equivalente.

### Onde guardar a recusa do usuário ("Agora não")

**Opção A — Memória de sessão, válida só para a conversa atual (escolhida)**

- **Prós**: coerente com a decisão explícita do usuário desta tarefa ("só nesta conversa"); simples, sem necessidade de um novo arquivo persistente em `~/.onefiserv-ai-flow/`.
- **Contras**: o usuário é perguntado novamente em toda nova conversa, mesmo que já tenha recusado recentemente em outra.

**Opção B — Adiamento persistente (ex.: 24h) em `~/.onefiserv-ai-flow/`**

- **Prós**: menos perguntas repetidas ao longo do dia.
- **Contras**: rejeitada explicitamente pelo usuário responsável pela decisão desta tarefa; adiciona mais um arquivo de estado para gerenciar.

**Decisão**: Opção A.

### Escopo da atualização (CLI global vs. assets `.github/` do repositório)

**Decisão**: este preflight atualiza **somente** o pacote npm global `onefiserv-ai-flow` (binário `1flow-sdlc`). A reconciliação dos assets `.github/` já instalados em um repositório consumidor (agentes, skills, instructions, hooks) continua sendo responsabilidade exclusiva de `1flow-sdlc update --target <repo>` (ver `docs/adr/0009-instalacao-verificavel-de-hooks.md` e `.github/skills/hooks-preflight/SKILL.md`) — decisão explícita do usuário responsável por esta tarefa, para manter o escopo desta mudança restrito e não acoplar dois mecanismos de atualização com ciclos de aprovação diferentes.

---

## Decisão

1. **`app/src/update/npmCommand.ts`** (novo): `resolveNpmInvocation(args, options)` centraliza a escolha de como invocar o `npm` por plataforma, conforme a Opção A acima. Usa explicitamente `path.win32` (não o `node:path` genérico) para que o cálculo do caminho seja determinístico mesmo quando o código roda em testes/CI num sistema operacional diferente do simulado.
2. **`update --check --json`** ganha o parâmetro `--max-age <segundos>` (reaproveita o mesmo arquivo de cache do banner passivo do ADR-0001) e uma saída estruturada: `{ updateAvailable, message, currentVersion, latestVersion, source: "cache"|"registry"|"unavailable"|"disabled", checkedAt }`. `update --yes --json` acrescenta `installed` e, em falha, `errorCode: "EACCES"|"NPM_NOT_FOUND"|"UNSAFE_ARGS"|"NPM_FAILED"`. O kill-switch `ONEFISERV_AI_FLOW_NO_UPDATE_CHECK=1` (já existente para o banner passivo) passa a suprimir também o `--check` explícito — nunca o `--yes` (uma atualização pedida explicitamente pelo usuário sempre prossegue).
3. **Nova skill `.github/skills/framework-update-preflight/SKILL.md`**: todo agente `fiserv-*` invocado diretamente pelo usuário (nunca como subagente) e com `execute` + `vscode/askQuestions` disponíveis executa, uma vez por conversa, `update --check --json --max-age 86400`; havendo versão nova, pergunta via `vscode/askQuestions` (opções fixas: "Atualizar agora" / "Agora não") antes de rodar `update --yes`. Falha de instalação nunca bloqueia a tarefa original (fail-open) e nunca sugere `sudo`.
4. Doze agentes (`fiserv-plan`, `fiserv-implementation`, `fiserv-dod`, `fiserv-security`, `fiserv-reviewer`, `fiserv-tester`, `fiserv-techdocs`, `fiserv-release`, `fiserv-qa-specification`, `fiserv-cucumber-automate`, `fiserv-cucumber-bdd`, `fiserv-dba`) passam a referenciar a nova skill — os demais (`fiserv-architect`, `fiserv-ask`, `fiserv-cucumber-automator`, `fiserv-logger`, `fiserv-qtest`, `fiserv-zephyr-qtest-migration`) ficam de fora por não declararem `execute` e/ou `vscode/askQuestions` em `tools:`.

---

## Consequências

- **Positivas**: usuários do framework são lembrados de atualizar o CLI global de forma proativa, sem a atualização nunca acontecer sem aprovação explícita; `update --yes` passa a funcionar corretamente no Windows, o que antes desta mudança não era o caso para nenhum usuário dessa plataforma; o cache de 24h evita que o preflight adicione latência de rede perceptível na maioria das execuções de agente.
- **Negativas / Riscos**:
  - A suposição de que `node_modules/npm/bin/npm-cli.js` existe ao lado do `node.exe` cobre as instalações mais comuns do Node no Windows (instalador oficial, nvm-windows, Volta, fnm), mas não é garantida para toda instalação atípica — nesses casos o CLI cai para o fallback validado (`npm.cmd` + shell com allowlist), preservando a funcionalidade, ainda que por um caminho menos direto.
  - Este preflight não sincroniza os assets `.github/` do repositório consumidor — um usuário pode atualizar o CLI global e, mesmo assim, continuar com agentes/skills desatualizados no repositório até rodar `update --target .` separadamente. Risco aceito nesta entrega (fora do escopo, ver seção de decisão acima); possível evolução futura.
  - A recusa "Agora não" não é lembrada entre conversas — um usuário que recusa repetidamente verá a pergunta de novo em cada nova conversa até atualizar. Comportamento aceito nesta entrega, por decisão explícita do usuário responsável pela tarefa.

---

## Referências

- `.github/skills/framework-update-preflight/SKILL.md`
- `app/src/update/npmCommand.ts`, `app/src/update/runUpdate.ts`
- `docs/adr/0001-auto-update-cli-e-notificacao-de-versao.md`
- `docs/adr/0002-renderizacao-de-terminal-zero-dependency.md` (motivo de não adicionar `cross-spawn`)
