# Roadmap de Apresentacao - Installer Node.js

Este roteiro foi pensado para uma demo rapida (15-20 min) da solucao `onefiserv-ai-flow`.

## 1. Preparacao do ambiente (2 min)

Objetivo: garantir que a maquina esta pronta para a demo.

```bash
node -v
npm -v
cd app
npm install
npm run build
```

Resultado esperado:
- Node.js `>= 18`
- Build gerando `dist/cli/index.js`

### 1.1 Como instalar do nexus

```bash
npm install --save-dev onefiserv-ai-flow@latest --registry=https://nexus-ci.onefiserv.net/repository/npm-apm0012025/
```

Se quiser global:

```bash
npm install -g onefiserv-ai-flow@latest --registry=https://nexus-ci.onefiserv.net/repository/npm-apm0012025/

## 2. Mostrar o valor da solucao (2 min)

Objetivo: explicar o problema que o installer resolve.

Pontos de fala:
- Instalacao seletiva de assets `.github` por preset.
- Menos trabalho manual para padronizar governanca.
- Modo seguro com `--dry-run` e politicas de conflito.

Comando para listar presets disponiveis:

```bash
npx onefiserv-ai-flow --list-presets
```

## 3. Demo principal: preset cucumber (5 min)

Objetivo: mostrar instalacao de um preset focado.

### 3.1 Simulacao segura (sem alterar arquivos)

```bash
npx onefiserv-ai-flow init --cucumber --target ../meu-repo-demo --dry-run
```

### 3.2 Aplicacao real

```bash
npx onefiserv-ai-flow init --cucumber --target ../meu-repo-demo --on-conflict ask
```

### 3.3 Opcao nao interativa

```bash
npx onefiserv-ai-flow init --cucumber --target ../meu-repo-demo --yes
```

## 4. Demo complementar: presets por stack (4 min)

Objetivo: mostrar flexibilidade para cenarios diferentes.

### Backend Java

```bash
npx onefiserv-ai-flow init --preset backend-java --target ../meu-servico-java --dry-run
```

### Frontend React

```bash
npx onefiserv-ai-flow init --preset frontend-react --target ../meu-frontend --dry-run
```

### Multiplos presets

```bash
npx onefiserv-ai-flow init --preset cucumber,frontend-react --target ../meu-repo-demo --dry-run
```

## 5. Atualizacao via Nexus (3 min)

Objetivo: explicar como times consumidores atualizam a versao.

```bash
npm install --save-dev onefiserv-ai-flow@latest --registry=https://nexus-ci.onefiserv.net/repository/npm-apm0012025/
npm ls onefiserv-ai-flow
npx onefiserv-ai-flow init --preset cucumber --target . --dry-run
npx onefiserv-ai-flow init --preset cucumber --target . --on-conflict overwrite
```

## 6. Encerramento e Q&A (2 min)

Objetivo: reforcar os ganhos e fechar com proximo passo.

Mensagem final sugerida:
- Padronizacao rapida de governanca.
- Menor risco de erro manual.
- Instalacao previsivel, auditavel e repetivel.

## Comandos de contingencia (se algo falhar na demo)

```bash
cd app
npm run build
npx onefiserv-ai-flow --help
npx onefiserv-ai-flow --list-presets
```

## Script curto (cola rapida para apresentar)

```bash
cd app
npm install
npm run build
npx onefiserv-ai-flow --list-presets
npx onefiserv-ai-flow init --cucumber --target ../meu-repo-demo --dry-run
npx onefiserv-ai-flow init --cucumber --target ../meu-repo-demo --on-conflict ask
```
