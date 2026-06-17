# Installador `.github` - Guia Pratico de Uso

Este documento mostra exemplos reais de como usar o instalador seletivo de assets de governanca.

## O que foi implementado

- CLI em TypeScript com comando `init`
- Manifesto versionado em `app/manifest/assets-manifest.json`
- Preset inicial `cucumber`
- Selecao por preset, include e exclude
- Preservacao da estrutura dentro de `.github`
- Protecao contra sobrescrita com politicas de conflito
- Modo `dry-run` para simulacao segura

## Requisitos

- Node.js 18+

## Build local do pacote

```bash
cd app
npm install
npm run build
```

## Como executar

Voce pode executar pela pasta local dentro de `app/` com `npx`:

```bash
npx sdlc-governance init --help
```

Se o pacote estiver publicado/instalado no projeto alvo:

```bash
npm install engineering-ai-sdlc-governance-installer
npx sdlc-governance init --help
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

## Inclusao explicita (`--include`)

Use quando quiser complementar um preset:

```bash
npx sdlc-governance init \
  --preset cucumber \
  --include hooks \
  --target ../meu-repo
```

Neste caso, alem do preset cucumber, tambem copia todo `.github/hooks/`.

## Exclusao explicita (`--exclude`)

Use quando quiser remover algo da selecao final:

```bash
npx sdlc-governance init \
  --preset cucumber \
  --include prompts \
  --exclude prompts \
  --target ../meu-repo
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
npx sdlc-governance init --list-presets
```

## Exemplo de uso em pipeline

```bash
npx sdlc-governance init \
  --preset cucumber \
  --target . \
  --on-conflict overwrite
```

## Manifesto e expansao futura

O preset `cucumber` esta em:

- `app/manifest/assets-manifest.json`

Para criar novos presets, basta adicionar entradas em `presets` no manifesto, sem alterar a logica principal da CLI.
