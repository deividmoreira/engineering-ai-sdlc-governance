# Installador `.github` - Guia Pratico de Uso

Este documento mostra exemplos reais de como usar o instalador seletivo de assets de governanca.

> **Nome do comando**: o pacote npm continua `onefiserv-ai-flow`, mas o comando executavel (bin) e `1flow-sdlc`. Apos instalacao global (`npm install -g onefiserv-ai-flow`), use `1flow-sdlc <comando>` diretamente.

## O que foi implementado

- CLI em TypeScript com comandos `init`, `help`, `update` e `doctor` (pre-requisitos de ambiente + integridade dos assets + versao)
- Manifesto versionado em `app/manifest/assets-manifest.json`
- Presets `cucumber`, `backend-java`, `frontend-react`, `bankworks` e `governance-maintainer`
- Selecao por preset, include e exclude
- Preservacao da estrutura dentro de `.github`
- Protecao contra sobrescrita com politicas de conflito
- Modo `dry-run` para simulacao segura
- Recibo de instalacao (`.github/.onefiserv-ai-flow-install.json`) gravado apos todo `init` bem-sucedido
- Saida `--json` em `init`, `update` e `doctor` para uso em automacao/CI

## Presets disponiveis

Atualmente o comando `--list-presets` retorna:

- `all`
- `backend-java`
- `bankworks`
- `cucumber`
- `frontend-react`
- `governance-maintainer`

## Requisitos

- Node.js 18+

## Build local do pacote

```bash
cd app
npm install
npm run build
```

## Como instalar

```bash
npm install --save-dev onefiserv-ai-flow@latest --registry=https://nexus-ci.onefiserv.net/repository/npm-apm0012025/
```

Se quiser global:

```bash
npm install -g onefiserv-ai-flow@latest --registry=https://nexus-ci.onefiserv.net/repository/npm-apm0012025/
```

## Como executar

Voce pode executar com `npx`:

```bash
npx 1flow-sdlc --help
```

## Atualizar o CLI

O comando `update` verifica a versao mais recente publicada no Nexus e, opcionalmente, executa a atualizacao via `npm install -g`.

Apenas verificar se ha versao nova (nao instala nada):

```bash
npx 1flow-sdlc update --check
```

Ver a sugestao de comando sem executar (comportamento padrao, sem `--yes`):

```bash
npx 1flow-sdlc update
```

Executar a atualizacao automaticamente:

```bash
npx 1flow-sdlc update --yes
```

Usar um registry diferente do padrao:

```bash
npx 1flow-sdlc update --yes --registry https://outro-registry.exemplo.com/repository/npm/
```

### Notificacao automatica de nova versao

Ao final de `init` e `help`, o CLI verifica silenciosamente (com cache de 24h) se ha uma versao mais nova disponivel e exibe um aviso em `stderr`, sem interromper o comando. Essa checagem:

- nunca falha nem atrasa o comando principal (fail-open) caso o registry esteja indisponivel
- usa um cache local em `~/.onefiserv-ai-flow/version-check.json` para nao consultar a rede a cada execucao
- pode ser desativada com a variavel de ambiente `ONEFISERV_AI_FLOW_NO_UPDATE_CHECK=1`
- em registries privados que exigem autenticacao, cai automaticamente para `npm view` (usa o `.npmrc`/token ja configurado pelo usuario) quando a consulta HTTP direta falhar

O registry usado na checagem/atualizacao segue esta precedencia: flag `--registry` > variavel de ambiente `ONEFISERV_AI_FLOW_REGISTRY` > registry padrao configurado no CLI.

### Uso por agentes de IA

Se um agente de IA (ex: GitHub Copilot, Claude) estiver operando este CLI em nome de um usuario, ele **nao deve** executar `update --yes` (ou qualquer instalacao global) sem antes pedir aprovacao explicita do usuario. O aviso de nova versao e as mensagens do comando `update` reforcam essa instrucao.

## Experiencia de terminal

Todos os comandos (`init`, `doctor`, `update`, `--help`) usam paineis com bordas Unicode e as cores da marca Fiserv (laranja `#FF6600` e azuis do FIDS), com animacao (spinner ou trilha de etapas) durante operacoes de I/O mais longas (copia de arquivos, consulta ao registry, `npm install -g`). O CLI e **zero-dependency**: essa renderizacao e feita inteiramente com codigos ANSI proprios, sem bibliotecas de terminal de terceiros.

A apresentacao se adapta automaticamente ao contexto (modos `rich` / `plain` / `silent`):

- **`rich`** — Terminal interativo (TTY): paineis coloridos e animacao ao vivo (spinner com frames, trilha de etapas redesenhada)
- **`plain`** — Pipe ou variavel `CI` definida: sem animacao — cada etapa vira uma linha estatica, sem sequencias de cursor, seguro para logs de CI
- **`NO_COLOR=1`**: mesma estrutura de paineis do modo `rich`/`plain` conforme o contexto, sem nenhum codigo de cor
- **`silent`** — `--json`: nenhuma animacao em nenhum stream; `stdout` recebe apenas o JSON e `stderr` fica silencioso

**Importante para scripts e automacao**: o texto humano (paineis, mensagens, palavras como "Status: OK") pode mudar de formato entre versoes do CLI. O contrato estavel para automacao e sempre `--json` — nunca faca parsing do texto human-readable em pipelines.

## Diagnostico de ambiente e dos assets instalados (`doctor`)

Apos um `init`, use `doctor` para validar, em uma unica chamada:

- **Pre-requisitos de ambiente** (antigo comando `check`): Node.js >= 18, permissao de escrita na pasta alvo e se o manifesto e legivel
- **Integridade dos assets `.github`**: frontmatter de `.agent.md`/`SKILL.md`, skills sem `SKILL.md`, e o recibo de instalacao se existir
- **Versao**: compara a versao instalada com a mais recente publicada no registry (mesma logica do aviso automatico de `update`)

O painel "Assets" tambem reporta, apenas como contagem informativa (sem validar conteudo/frontmatter e sem afetar o status geral):

- **Hooks** — total de arquivos encontrados recursivamente em `.github/hooks`
- **Instructions** — total de arquivos encontrados recursivamente em `.github/instructions`
- **Templates** — total de arquivos encontrados recursivamente em `templates/`, na raiz do repositorio alvo (irmao de `.github`, nao dentro dele)

Diferente de `agents`/`skills`, esses 3 campos sempre aparecem com status "ok" e nunca reprovam o `doctor` — servem apenas de visibilidade sobre o volume de assets instalados.

```bash
npx 1flow-sdlc doctor --target ../meu-repo
```

Saida em JSON (util em CI):

```bash
npx 1flow-sdlc doctor --target ../meu-repo --json
```

O comando encerra com exit code `1` se encontrar qualquer problema de pre-requisito ou de assets — pode ser usado como gate de CI antes do `init`. A comparacao de versao nunca falha o comando (e apenas informativa); desative-a com `ONEFISERV_AI_FLOW_NO_UPDATE_CHECK=1`.

## Recibo de instalacao

Todo `init` bem-sucedido (fora de `--dry-run`) grava `.github/.onefiserv-ai-flow-install.json` com a versao do CLI, os presets/includes/excludes usados, o timestamp e a quantidade de arquivos copiados. O comando `doctor` le esse recibo automaticamente. Falha ao gravar o recibo nunca interrompe o `init` (e apenas metadado auxiliar).

## Comando help para localizar documentacao no filesystem

Quando quiser apenas descobrir onde os arquivos `.md` estao no disco (sem abrir editor), use:

```bash
npx 1flow-sdlc help
```

Esse comando exibe no console os caminhos absolutos de documentacao do pacote instalado, incluindo:

- pasta de docs do pacote
- guia geral do installer (`Install-doc.md`)
- docs dedicadas por preset (quando mapeadas)

Para mostrar o caminho da doc de um preset especifico:

```bash
npx 1flow-sdlc help --preset cucumber
```

Saida esperada (exemplo):

```text
Documentacao no filesystem:
- Pasta de docs: C:\...\node_modules\onefiserv-ai-flow\docs
- Guia do installer: C:\...\node_modules\onefiserv-ai-flow\docs\Install-doc.md
- Docs por preset:
	- cucumber: C:\...\node_modules\onefiserv-ai-flow\docs\presets\cucumber\Cucumber-doc.md
```

## Preset cucumber (caso principal)

Este preset copia somente:

- `.github/agents/fiserv-cucumber-automator.agent.md`
- `.github/skills/cucumber-step-implementor/`

### Exemplo 1: instalacao direta no repositorio atual

```bash
npx 1flow-sdlc init --cucumber
```

### Exemplo 2: instalacao em outro repositorio

```bash
npx 1flow-sdlc init --cucumber --target ../meu-repo
```

## Preset backend-java

Recomendado para repositorios Java/Spring Boot. Inclui um conjunto focado em:

- agentes de implementacao, review, seguranca, testes e DoD
- instrucoes Java/Spring/code-review/DoD
- skills de padrao Spring Boot e quality gates
- hooks de cobertura, code-review e governanca

Exemplo:

```bash
npx 1flow-sdlc init --preset backend-java --target ../meu-servico-java
```

## Preset frontend-react

Recomendado para repositorios React. Inclui um conjunto focado em:

- agentes de implementacao, review e logging
- instrucoes de React, acessibilidade, design tokens e storybook
- skills de padrao React, testes frontend e regressao visual
- hooks de lint, code-review, instructions e governanca

Exemplo:

```bash
npx 1flow-sdlc init --preset frontend-react --target ../meu-frontend
```

## Preset governance-maintainer

Recomendado para manutencao completa de governanca. Inclui:

- diretorios completos de `agents`, `instructions`, `hooks`, `skills` e `prompts`

Exemplo:

```bash
npx 1flow-sdlc init --preset governance-maintainer --target ../meu-repo
```

## Preset bankworks

Recomendado para repositorios que adotam o fluxo SDLC completo (plan, implementation, security, review, DoD, release e techdocs), sem instrucoes especificas de stack (Java/React/etc). Inclui:

- agentes: `fiserv-dod`, `fiserv-implementation`, `fiserv-logger`, `fiserv-plan`, `fiserv-release`, `fiserv-reviewer`, `fiserv-security`, `fiserv-techdocs`
- instrucoes de processo: guardrails, quality gates, code review, DoD, testing, branching/PR, PCI, fortify, ai-usage-policy
- hooks: code-review, dod-gate, governance, instructions, lint, logging, resilience
- skills de todo o ciclo: ADRs, risco de mudanca, hotfix, incident triage, postmortem, release readiness, rollback, runbook, SBOM, SLO, spike, story-splitting, logging estruturado, PCI, testes, entre outras

Exemplo:

```bash
npx 1flow-sdlc init --preset bankworks --target ../meu-repo
```

Antes de copiar os arquivos, valide a selecao com `--dry-run`:

```bash
npx 1flow-sdlc init --preset bankworks --target ../meu-repo --dry-run
```

## Simulacao antes de copiar

Use `--dry-run` para validar o plano sem alterar arquivos:

```bash
npx 1flow-sdlc init --preset cucumber --target ../meu-repo --dry-run
```

Saida esperada (resumo):

- modo de execucao (DRY-RUN)
- pasta destino
- assets selecionados
- arquivos que seriam copiados/sobrescritos/ignorados
- conflitos potenciais detectados

No modo `--dry-run`, o instalador nao solicita confirmacao interativa de conflito (`y/N`).
Ele apenas lista os conflitos detectados para revisao antes da execucao real.

## Inclusao explicita (`--include`)

Use quando quiser complementar um preset:

```bash
npx 1flow-sdlc init --preset cucumber --include hooks --target ../meu-repo
```

Neste caso, alem do preset cucumber, tambem copia todo `.github/hooks/`.

## Exclusao explicita (`--exclude`)

Use quando quiser remover algo da selecao final:

```bash
npx 1flow-sdlc init --preset cucumber --include prompts --exclude prompts --target ../meu-repo
```

O resultado final nao inclui `prompts`.

## Politica de conflito (arquivos existentes)

Quando ja existe arquivo no destino, use `--on-conflict`:

### 1. Perguntar por arquivo (padrao)

```bash
npx 1flow-sdlc init --cucumber --target ../meu-repo --on-conflict ask
```

### 2. Sobrescrever automaticamente

```bash
npx 1flow-sdlc init --cucumber --target ../meu-repo --on-conflict overwrite
```

### 3. Ignorar arquivos em conflito

```bash
npx 1flow-sdlc init --cucumber --target ../meu-repo --on-conflict skip
```

### 4. Abort on first conflict

```bash
npx 1flow-sdlc init --cucumber --target ../meu-repo --on-conflict abort
```

## Confirmacao automatica

Para execucao nao interativa com modo `ask`, use `--yes`:

```bash
npx 1flow-sdlc init --cucumber --target ../meu-repo --yes
```

## Listar presets disponiveis

```bash
npx 1flow-sdlc --list-presets
```

## Exemplo usando multiplos presets

Voce pode combinar presets na mesma execucao:

```bash
npx 1flow-sdlc init --preset cucumber,frontend-react --target ../meu-repo
```

## Atualizacao de versoes via Nexus (npm i)

Quando sair uma nova versao do instalador no Nexus, o fluxo recomendado para o usuario final e:

### 5. Atualizar o pacote

Para consumir a ultima versao publicada:

```bash
npm install --save-dev onefiserv-ai-flow@latest --registry=https://nexus-ci.onefiserv.net/repository/npm-apm0012025/
```

Se quiser previsibilidade (ex.: pipeline), instale versao fixa:

```bash
npm i onefiserv-ai-flow@0.1.1 --registry=https://nexus-ci.onefiserv.net/repository/npm-apm0012025/
```

### 6. Confirmar a versao instalada

```bash
npm ls onefiserv-ai-flow
```

### 7. Aplicar a atualizacao dos assets `.github`

Primeiro simule:

```bash
npx 1flow-sdlc init --preset cucumber --target . --dry-run
```

Depois aplique com politica de conflito adequada:

```bash
npx 1flow-sdlc init --preset cucumber --target . --on-conflict overwrite
```

Opcao para revisao manual de conflitos:

```bash
npx 1flow-sdlc init --preset cucumber --target . --on-conflict ask
```

## Manifesto e expansao futura

Os presets sao definidos em:

- `app/manifest/assets-manifest.json`

Para criar novos presets, basta adicionar entradas em `presets` no manifesto, sem alterar a logica principal da CLI.

### Dependencias entre assets

O manifesto aceita um campo opcional `dependencies` (`Record<string, string[]>`) mapeando um asset para outros assets que ele exige. Exemplo: uma pasta de hook como `hooks/dod-gate` exige o registro raiz `hooks/dod-gate.json`, sem o qual o editor nao descobre os eventos do hook (PreToolUse/Stop/etc.):

```json
"dependencies": {
  "hooks/dod-gate": [
    "hooks/dod-gate.json",
    "hooks/pre-commit-dispatcher.sh",
    "hooks/pre-commit.d/20-dod-gate.sh"
  ]
}
```

A resolucao de selecao (`resolveSelection`) aplica **fechamento transitivo**: qualquer asset selecionado por um preset ou `--include` arrasta automaticamente suas dependencias declaradas, mesmo que o preset nao as liste explicitamente. Por isso, uma instalacao pode copiar mais arquivos do que os listados literalmente no preset — isso e esperado e evita presets que selecionam uma pasta de hook sem seu registro `.json`.

Duas situacoes sao sempre reportadas como erro explicito (nunca resolvidas silenciosamente):

- **Ciclo de dependencias** (A exige B que exige A): o asset e mantido na selecao para nao travar a instalacao, e o ciclo e reportado para quem mantem o manifesto corrigir.
- **Exclusao conflitante**: usar `--exclude` em um asset que ainda e dependencia obrigatoria de outro asset selecionado nao remove o asset — ele e mantido e o conflito e reportado, para que o `--exclude` do asset dependente seja explicito.

Manifestos existentes sem o campo `dependencies` continuam funcionando sem nenhuma mudanca de comportamento (campo aditivo e opcional).

