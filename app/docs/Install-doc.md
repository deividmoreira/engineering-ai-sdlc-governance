# Installador `.github` - Guia Pratico de Uso

Este documento mostra exemplos reais de como usar o instalador seletivo de assets de governanca.

## O que foi implementado

- CLI em TypeScript com comandos `init` e `help`
- Manifesto versionado em `app/manifest/assets-manifest.json`
- Presets `cucumber`, `backend-java`, `frontend-react` e `governance-maintainer`
- Selecao por preset, include e exclude
- Preservacao da estrutura dentro de `.github`
- Protecao contra sobrescrita com politicas de conflito
- Modo `dry-run` para simulacao segura

## Presets disponiveis

Atualmente o comando `--list-presets` retorna:

- `all`
- `backend-java`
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
npm install --save-dev engineering-ai-sdlc-governance-installer@latest --registry=https://nexus-ci.onefiserv.net/repository/npm-apm0012025/
```

Se quiser global:

```bash
npm install -g engineering-ai-sdlc-governance-installer@latest --registry=https://nexus-ci.onefiserv.net/repository/npm-apm0012025/
```

## Como executar

Voce pode executar com `npx`:

```bash
npx sdlc-governance --help
```

## Comando help para localizar documentacao no filesystem

Quando quiser apenas descobrir onde os arquivos `.md` estao no disco (sem abrir editor), use:

```bash
npx sdlc-governance help
```

Esse comando exibe no console os caminhos absolutos de documentacao do pacote instalado, incluindo:

- pasta de docs do pacote
- guia geral do installer (`Install-doc.md`)
- docs dedicadas por preset (quando mapeadas)

Para mostrar o caminho da doc de um preset especifico:

```bash
npx sdlc-governance help --preset cucumber
```

Saida esperada (exemplo):

```text
Documentacao no filesystem:
- Pasta de docs: C:\...\node_modules\engineering-ai-sdlc-governance-installer\docs
- Guia do installer: C:\...\node_modules\engineering-ai-sdlc-governance-installer\docs\Install-doc.md
- Docs por preset:
	- cucumber: C:\...\node_modules\engineering-ai-sdlc-governance-installer\docs\presets\cucumber\Cucumber-doc.md
```

## Preset cucumber (caso principal)

Este preset copia somente:

- `.github/agents/fiserv-cucumber-automator.agent.md`
- `.github/skills/cucumber-step-implementor/`

### Exemplo 1: instalacao direta no repositorio atual

```bash
npx sdlc-governance init --cucumber
```

### Exemplo 2: instalacao em outro repositorio

```bash
npx sdlc-governance init --cucumber --target ../meu-repo
```

## Preset backend-java

Recomendado para repositorios Java/Spring Boot. Inclui um conjunto focado em:

- agentes de implementacao, review, seguranca, testes e DoD
- instrucoes Java/Spring/code-review/DoD
- skills de padrao Spring Boot e quality gates
- hooks de cobertura, code-review e governanca

Exemplo:

```bash
npx sdlc-governance init --preset backend-java --target ../meu-servico-java
```

## Preset frontend-react

Recomendado para repositorios React. Inclui um conjunto focado em:

- agentes de implementacao, review e logging
- instrucoes de React, acessibilidade, design tokens e storybook
- skills de padrao React, testes frontend e regressao visual
- hooks de lint, code-review, instructions e governanca

Exemplo:

```bash
npx sdlc-governance init --preset frontend-react --target ../meu-frontend
```

## Preset governance-maintainer

Recomendado para manutencao completa de governanca. Inclui:

- diretorios completos de `agents`, `instructions`, `hooks` e `prompts`
- skills de pipeline, release, rollback, sbom e risco de mudanca

Exemplo:

```bash
npx sdlc-governance init --preset governance-maintainer --target ../meu-repo
```

## Simulacao antes de copiar

Use `--dry-run` para validar o plano sem alterar arquivos:

```bash
npx sdlc-governance init --preset cucumber --target ../meu-repo --dry-run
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
npx sdlc-governance init --preset cucumber --include hooks --target ../meu-repo
```

Neste caso, alem do preset cucumber, tambem copia todo `.github/hooks/`.

## Exclusao explicita (`--exclude`)

Use quando quiser remover algo da selecao final:

```bash
npx sdlc-governance init --preset cucumber --include prompts --exclude prompts --target ../meu-repo
```

O resultado final nao inclui `prompts`.

## Politica de conflito (arquivos existentes)

Quando ja existe arquivo no destino, use `--on-conflict`:

### 1. Perguntar por arquivo (padrao)

```bash
npx sdlc-governance init --cucumber --target ../meu-repo --on-conflict ask
```

### 2. Sobrescrever automaticamente

```bash
npx sdlc-governance init --cucumber --target ../meu-repo --on-conflict overwrite
```

### 3. Ignorar arquivos em conflito

```bash
npx sdlc-governance init --cucumber --target ../meu-repo --on-conflict skip
```

### 4. Abort on first conflict

```bash
npx sdlc-governance init --cucumber --target ../meu-repo --on-conflict abort
```

## Confirmacao automatica

Para execucao nao interativa com modo `ask`, use `--yes`:

```bash
npx sdlc-governance init --cucumber --target ../meu-repo --yes
```

## Listar presets disponiveis

```bash
npx sdlc-governance --list-presets
```

## Exemplo usando multiplos presets

Voce pode combinar presets na mesma execucao:

```bash
npx sdlc-governance init --preset cucumber,frontend-react --target ../meu-repo
```

## Atualizacao de versoes via Nexus (npm i)

Quando sair uma nova versao do instalador no Nexus, o fluxo recomendado para o usuario final e:

### 5. Atualizar o pacote

Para consumir a ultima versao publicada:

```bash
npm install --save-dev engineering-ai-sdlc-governance-installer@latest --registry=https://nexus-ci.onefiserv.net/repository/npm-apm0012025/
```

Se quiser previsibilidade (ex.: pipeline), instale versao fixa:

```bash
npm i engineering-ai-sdlc-governance-installer@0.1.1 --registry=https://nexus-ci.onefiserv.net/repository/npm-apm0012025/
```

### 6. Confirmar a versao instalada

```bash
npm ls engineering-ai-sdlc-governance-installer
```

### 7. Aplicar a atualizacao dos assets `.github`

Primeiro simule:

```bash
npx sdlc-governance init --preset cucumber --target . --dry-run
```

Depois aplique com politica de conflito adequada:

```bash
npx sdlc-governance init --preset cucumber --target . --on-conflict overwrite
```

Opcao para revisao manual de conflitos:

```bash
npx sdlc-governance init --preset cucumber --target . --on-conflict ask
```

## Manifesto e expansao futura

Os presets sao definidos em:

- `app/manifest/assets-manifest.json`

Para criar novos presets, basta adicionar entradas em `presets` no manifesto, sem alterar a logica principal da CLI.
