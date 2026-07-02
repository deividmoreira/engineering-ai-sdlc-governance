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

## Como instalar

```bash
npm install --save-dev engineering-ai-sdlc-governance-installer@0.1.0 --registry=https://nexus-ci.onefiserv.net/repository/npm-apm0012025/
```

Se quiser global:

```bash
npm install -g engineering-ai-sdlc-governance-installer@0.1.0 --registry=https://nexus-ci.onefiserv.net/repository/npm-apm0012025/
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
- conflitos potenciais detectados

No modo `--dry-run`, o instalador nao solicita confirmacao interativa de conflito (`y/N`).
Ele apenas lista os conflitos detectados para revisao antes da execucao real.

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

## Atualizacao de versoes via Nexus (npm i)

Quando sair uma nova versao do instalador no Nexus, o fluxo recomendado para o usuario final e:

### 1. Garantir o registry do Nexus

No projeto alvo, valide o `.npmrc` apontando para o Nexus corporativo:

```ini
registry=https://SEU-NEXUS/repository/npm-group/
always-auth=true
//SEU-NEXUS/repository/npm-group/:_authToken=${NPM_TOKEN}
```

### 2. Atualizar o pacote

Para consumir a ultima versao publicada:

```bash
npm i engineering-ai-sdlc-governance-installer@latest
```

Se quiser previsibilidade (ex.: pipeline), instale versao fixa:

```bash
npm i engineering-ai-sdlc-governance-installer@0.1.1
```

### 3. Confirmar a versao instalada

```bash
npm ls engineering-ai-sdlc-governance-installer
```

### 4. Aplicar a atualizacao dos assets `.github`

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

### 5. Observacoes para CI/CD

- Em ambiente produtivo, prefira versao fixa ao inves de `latest`.
- Use `--dry-run` antes de sobrescrever arquivos existentes.
- Se a nova versao nao aparecer de imediato, limpe cache e reinstale:

```bash
npm cache clean --force
npm i engineering-ai-sdlc-governance-installer@latest
```

### 6. Resolucao de caminho (Troubleshooting)

O instalador resolve automaticamente a localizacao da pasta `.github` em ambos os cenarios:

**Em desenvolvimento** (dentro da pasta `app/`):
```bash
npx . init --cucumber
# Procura em: app/.github, ../.github, ../app/.github
```

**Instalado via npm** (em node_modules):
```bash
npx sdlc-governance init --cucumber
# Procura em: node_modules/engineering-ai-sdlc-governance/.github
```

Se ocorrer erro "Pasta .github de origem nao encontrada", verifique:
1. Se o pacote foi instalado corretamente: `npm ls engineering-ai-sdlc-governance-installer`
2. Se a estrutura de .github existe no pacote instalado: `ls node_modules/engineering-ai-sdlc-governance/.github`
3. As permissoes de leitura na pasta `.github`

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
