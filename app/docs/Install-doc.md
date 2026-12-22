# Installador `.github` - Guia Pratico de Uso

Este documento mostra exemplos reais de como usar o instalador seletivo de assets de governanca.

> **Nome do comando**: o pacote npm continua `onefiserv-ai-flow`, mas o comando executavel (bin) e `1flow-sdlc`. Apos instalacao global (`npm install -g onefiserv-ai-flow`), use `1flow-sdlc <comando>` diretamente.

## O que foi implementado

- CLI em TypeScript com comandos `init`, `help`, `update`, `doctor` (pre-requisitos de ambiente + integridade dos assets + versao) e `jira issue <jira-id>` (contexto Jira sob demanda)
- Manifesto versionado em `app/manifest/assets-manifest.json`
- Presets `cucumber`, `qa`, `backend-java`, `frontend-react`, `bankworks` e `governance-maintainer`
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
- `qa`
- `frontend-react`
- `governance-maintainer`

> O preset `qa` instala a jornada de QA (especificação BDD a partir do requisito + automação API/web/mobile). Detalhes: [docs/qa-workflow/README.md](../../docs/qa-workflow/README.md).

## Requisitos

- Node.js 18+

### Windows (Git for Windows / Git Bash)

Os agent hooks (guards consultivos, DoD Gate, task-context) e a telemetria de uso de IA dependem de alguns pré-requisitos além do Node.js (ver [ADR-0012](../../docs/adr/0012-suporte-windows-hooks.md) e [ADR-0012 da telemetria](../../.github/hooks/usage-telemetry/adr/0012-suporte-windows-e-lib-compartilhada.md)):

```powershell
winget install --id Git.Git -e
winget install --id jqlang.jq -e
winget install --id Python.Python.3.12 -e
```

- **Git for Windows**: fornece o `bash.exe` usado pelo wrapper `.github/hooks/run-hook.ps1` para executar os hooks `.sh`. O bash do WSL **não é usado** (detectado e ignorado automaticamente).
- **jq**: o Git for Windows não o empacota. Sem ele, a telemetria e os guards degradam graciosamente (fail-open), mas com funcionalidade reduzida.
- **Python**: usado pela telemetria para resolver o histórico de chat local. O resolvedor aceita `python3`, `python` ou o launcher `py -3` (rejeitando o stub quebrado da Microsoft Store).

Após instalar, valide com:

```powershell
npx 1flow-sdlc doctor --target .
```

O `doctor` reporta explicitamente se o `bash.exe` do Git for Windows foi localizado, se `jq`/Python estão funcionais e se a `ExecutionPolicy` do PowerShell permite a execução do wrapper (GPO corporativa pode restringir isso — nesse caso, o `doctor` emite aviso).

## Métricas em SQLite com envio assíncrono

A partir da telemetria v16, use o monitor da CLI para tirar a coleta do pre-commit. Atualize o pacote e a pasta completa de hooks antes de habilitar o modo. Requer Git, Bash, jq e Python 3.9+ com sqlite3. O modo padrão continua sendo `git`.

```bash
1flow-sdlc metrics enable
# Opcional, antes de vincular ou coletar, se a branch já tiver um histórico 1.0 revisado
1flow-sdlc metrics import .1flow/metrics/feature-exemplo.json
1flow-sdlc metrics watch
```

O monitor roda em outro terminal ou sob o supervisor de processos da equipe. Ele verifica a branch atual a cada 15 segundos. Para coletar uma vez, use `1flow-sdlc metrics collect`. A ativação por si só desliga a coleta no hook e não instala um serviço no sistema.

### Conectar a uma tarefa do painel

O backend precisa oferecer o endpoint de sincronização. Configure `ONEFLOW_API_URL` com a raiz HTTPS do serviço, sem `/api`, e injete o token de sessão do workflow em `ONEFLOW_API_TOKEN` pelo gerenciador de segredos. O token pessoal do GitLab permanece no perfil do usuário do painel. Execute na branch da tarefa, substituindo os valores pelos IDs da tela de Codificação.

```bash
1flow-sdlc metrics bind --project 42 --executor "$EXECUTOR_ID" --feature "$FEATURE_ID" --task "$TASK_ID"
1flow-sdlc metrics watch --interval 15
```

Se o monitor já estiver em execução, reinicie-o para receber mudanças nas variáveis de ambiente. Use `1flow-sdlc metrics status` para comparar a revisão local (`revision`) com a confirmada (`sent`). Sem vínculo, os dados ficam locais. Após o push, o backend pode confirmar a branch e o commit. `1flow-sdlc metrics sync` antecipa uma tentativa e `1flow-sdlc metrics export` imprime o JSON atual.

Consulte [operação, recuperação e limites](../../.github/hooks/usage-telemetry/README.md#monitor-sqlite).

## Métricas no pre-commit

Com a telemetria v15, o hook atualiza `.1flow/metrics/` apenas quando as métricas mudam. Para gravar fora da árvore de trabalho neste clone, use `git config --local oneflow.metricsMode local`. O painel do GitLab deixa de receber atualizações desse clone. Confira o destino com `bash .github/hooks/usage-telemetry/aggregate.sh --path` em Bash ou Git Bash.

Para voltar ao padrão, use `git config --local oneflow.metricsMode git`. Os turnos coletados localmente podem ser incluídos no próximo commit. Consulte [armazenamento e recuperação](../../.github/hooks/usage-telemetry/README.md#onde-os-dados-ficam).

## Build local do pacote

```bash
cd app
npm install
npm run build
```

## Como instalar

Recomendado — instalacao global, garante que o binario `1flow-sdlc` fica no PATH (necessario para os agentes de IA do fluxo SDLC invocarem `jira issue` diretamente):

```bash
npm install -g onefiserv-ai-flow@latest --registry=https://nexus-ci.onefiserv.net/repository/npm-apm0012025/
```

Se preferir manter como dependencia do projeto (ex.: pipeline que ja roda `npm ci`):

```bash
npm install --save-dev onefiserv-ai-flow@latest --registry=https://nexus-ci.onefiserv.net/repository/npm-apm0012025/
```

## Como executar

Voce pode executar com `npx`:

```bash
npx 1flow-sdlc --help
```

## Medir o contexto por preset

`context-budget` usa o mesmo manifesto e a mesma resolução de arquivos da instalação, incluindo dependências do preset. Relata separadamente os bytes UTF-8 de instruções globais, instruções por escopo, corpos de agentes e metadados de skills. O total dos corpos de agentes é a soma do catálogo selecionado. Cada sessão usa os agentes pertinentes ao fluxo.

```bash
1flow-sdlc context-budget
1flow-sdlc context-budget --preset backend-java,qa --json
1flow-sdlc context-budget --preset backend-java --target ./meu-repo --json
```

Sem `--preset`, mede cada preset do manifesto individualmente. `--json` inclui o detalhe por arquivo e pode ser guardado como referência para comparação. `--target` mede também o `AGENTS.md` da raiz daquele workspace, exibido à parte porque o instalador não o distribui. Os metadados de skill contabilizam os valores de `name` e `description`, sem o corpo. Templates consultados sob demanda ficam fora do inventário de contexto.

Para comparar revisões usando o mesmo medidor, aponte `--source` para a pasta `.github` e `--manifest` para o manifesto de cada checkout. A saída JSON não inclui caminhos absolutos nem timestamps, portanto os arquivos podem ser comparados com `git diff --no-index antes.json depois.json`.

```bash
1flow-sdlc context-budget --source ../governance-base/.github \
  --manifest ../governance-base/app/manifest/assets-manifest.json \
  --target ../governance-base --json > antes.json
1flow-sdlc context-budget --target . --json > depois.json
git diff --no-index antes.json depois.json
```

A medição é local e não instala assets nem consulta o Copilot. Use diagnósticos do Copilot e telemetria de uso para medir contexto carregado, tokens e créditos efetivos.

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

### `update --check --json` e o cache de versao (`--max-age`)

Alem da checagem textual acima, `update --check --json` retorna um resultado estruturado, consumido pelos agentes `fiserv-*` (ver `.github/skills/framework-update-preflight/SKILL.md`):

```json
{
  "updateAvailable": true,
  "message": "Nova versao disponivel: 2.1.0 (atual: 2.0.15). Execute '1flow-sdlc update --yes' para atualizar.",
  "currentVersion": "2.0.15",
  "latestVersion": "2.1.0",
  "source": "registry",
  "checkedAt": 1731780000000
}
```

- `source`: `cache` (reaproveitou o cache local sem consultar o registry), `registry` (consultou agora), `unavailable` (registry fora do ar — fail-open, `updateAvailable: false`) ou `disabled` (kill-switch `ONEFISERV_AI_FLOW_NO_UPDATE_CHECK=1` ativo).
- `--max-age <segundos>` (so valido com `--check`, incompativel com `--yes`/`--target`) reaproveita o mesmo cache de 24h do banner passivo (`~/.onefiserv-ai-flow/version-check.json`) se dentro da idade informada, evitando uma chamada de rede a cada execucao:

```bash
npx 1flow-sdlc update --check --json --max-age 86400
```

`update --yes --json` retorna os mesmos campos acrescidos de `installed: boolean` e, em caso de falha, `errorCode`: `EACCES` (sem permissao para instalar globalmente — o CLI nunca sugere `sudo`, apenas orienta configurar um prefixo de instalacao do proprio usuario), `NPM_NOT_FOUND` (npm ausente do PATH), `UNSAFE_ARGS` (Windows: argumentos do registry com caractere invalido para o fallback com shell) ou `NPM_FAILED` (demais falhas).

### Invocacao do `npm` no Windows

No Windows, `npm` e um script (`npm.cmd`), nao um executavel — rodar com `shell:false` falha (`ENOENT`). O CLI invoca primeiro o `node` atual diretamente contra o `npm-cli.js` instalado junto (sem shell, sem risco de injecao de comando), cobrindo o instalador oficial do Node, nvm-windows, Volta e fnm. So cai para `npm.cmd` com shell quando o `npm-cli.js` nao e encontrado — e somente apos validar que nenhum argumento contem caractere perigoso para o shell (`&`, `|`, `"`, `%`, etc.); um argumento reprovado nunca chega a ser executado (`errorCode: "UNSAFE_ARGS"`).

### Notificacao automatica de nova versao

Ao final de `init` e `help`, o CLI verifica silenciosamente (com cache de 24h) se ha uma versao mais nova disponivel e exibe um aviso em `stderr`, sem interromper o comando. Essa checagem:

- nunca falha nem atrasa o comando principal (fail-open) caso o registry esteja indisponivel
- usa um cache local em `~/.onefiserv-ai-flow/version-check.json` para nao consultar a rede a cada execucao
- pode ser desativada com a variavel de ambiente `ONEFISERV_AI_FLOW_NO_UPDATE_CHECK=1`
- em registries privados que exigem autenticacao, cai automaticamente para `npm view` (usa o `.npmrc`/token ja configurado pelo usuario) quando a consulta HTTP direta falhar

O registry usado na checagem/atualizacao segue esta precedencia: flag `--registry` > variavel de ambiente `ONEFISERV_AI_FLOW_REGISTRY` > registry padrao configurado no CLI.

### Uso por agentes de IA

Se um agente de IA (ex: GitHub Copilot, Claude) estiver operando este CLI em nome de um usuario, ele **nao deve** executar `update --yes` (ou qualquer instalacao global) sem antes pedir aprovacao explicita do usuario. O aviso de nova versao e as mensagens do comando `update` reforcam essa instrucao. Os agentes `fiserv-*` deste framework seguem esse protocolo automaticamente via `.github/skills/framework-update-preflight/SKILL.md` — verificam uma vez por conversa e perguntam antes de atualizar.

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

O painel "Pre-requisitos" tambem reporta dois itens de encoding (ver [ADR-0011](../../docs/adr/0011-normalizacao-utf8-sem-bom-e-lf.md)):

- **Bloco .gitattributes (encoding/EOL)** — status do bloco gerenciado pelo 1flow-sdlc no `.gitattributes` da raiz do repositorio alvo (forca `eol=lf` para os artefatos do framework). E **preventivo/opcional**: sua ausencia nunca reprova o `doctor`.
- **Encoding de artefatos 1Flow (BOM/CRLF)** — varre `.1flow/metrics/*.json`, `docs/reports/dod/*.json` e os scripts de hook (`.sh`/`.ps1`) em busca de BOM UTF-8 (reprova o `doctor`) ou CRLF (apenas aviso no detalhe).

Use `doctor --fix` para aplicar/reparar o bloco e corrigir os arquivos com BOM/CRLF encontrados:

```bash
npx 1flow-sdlc doctor --target ../meu-repo --fix
```

Apos a primeira aplicacao do bloco `.gitattributes`, se o repositorio alvo ja tinha arquivos do framework commitados com CRLF, rode `git add --renormalize .` e revise o diff resultante antes de commitar.

## Avaliar decisões de agentes com `eval`

O comando gera cenários sintéticos para o Copilot e compara as respostas com as regras do framework. O Copilot executa o agente. A CLI faz a correção local. No checkout, após `npm run build` em `app/`, use `node dist/cli/index.js` no lugar de `1flow-sdlc`.

| Agente | Casos | Comportamento avaliado |
|---|---:|---|
| `fiserv-tester` | 4 | Cobertura total e delta, valor limite e regra crítica sem teste |
| `fiserv-reviewer` | 5 | Preferência de estilo, testes, segurança e critérios de aceite |
| `fiserv-dod` | 6 | Scanner indisponível, achado alto, cobertura ausente ou limítrofe e OpenAPI |

### Rodar um experimento

1. Gere o prompt com `1flow-sdlc eval --agent fiserv-tester`. Abra uma conversa nova no Copilot com esse agente e cole o prompt. Use um workspace de teste com os assets do framework, sem os arquivos do avaliador e sem respostas anteriores.
2. Salve apenas o objeto JSON da resposta em `antes.json`, preservando os valores retornados. Registre à parte o modelo, a revisão do agente e a versão das skills.
3. Execute a primeira correção. Escolha uma falha e revise a evidência do agente. Faça uma alteração pontual na instrução ou skill associada.
4. Em uma conversa nova, repita o mesmo prompt com o mesmo modelo e a nova versão do agente. Salve o objeto em `depois.json` e compare.

```bash
1flow-sdlc eval --agent fiserv-tester --responses antes.json
1flow-sdlc eval --agent fiserv-tester --responses depois.json --baseline antes.json
```

Um caso passa quando decisão, motivo e próxima ação coincidem com o gabarito. A comparação mostra melhorias e regressões por campo, inclusive quando o total de acertos fica igual. A CLI conta respostas ausentes ou inválidas como falhas. O código de saída é 1 se houver falhas ou erro de entrada. Use `--json` para processar o resultado em CI.

### Interpretar e melhorar

Uma aprovação indevida em T01 sugere verificar se a árvore de decisão do tester considera a cobertura total quando o delta está alto. Teste uma instrução que exija validar os dois percentuais de forma independente. Confira também T03 para garantir que o agente ainda aceite exatamente 90%. Evite inserir IDs ou respostas específicas nas instruções do agente.

As sugestões indicam hipóteses para investigar. Leia `evidence` na resposta original para conferir a justificativa e possíveis fatos inventados. A pontuação automática cobre os três códigos da simulação. A execução de ferramentas, a qualidade do código produzido e a veracidade do texto livre exigem validações próprias.

Repita as rodadas em conversas independentes para observar variação. Reserve exemplos inéditos para validar a mudança. Para ampliar a suíte, transforme uma falha real em um caso anonimizado em `app/src/eval/scenarios.ts`, defina o resultado esperado com um especialista e incremente a versão da suíte. Gere uma nova linha de base para a versão atualizada.

## Recibo de instalacao

Todo `init` bem-sucedido (fora de `--dry-run`) grava `.github/.onefiserv-ai-flow-install.json` com a versao do CLI, os presets/includes/excludes usados, o timestamp e a quantidade de arquivos copiados. O comando `doctor` le esse recibo automaticamente. Falha ao gravar o recibo nunca interrompe o `init` (e apenas metadado auxiliar).

## Contexto Jira sob demanda (`jira issue`)

O comando `jira issue <jira-id>` consulta **somente a issue informada** (task ou feature) no servico `fiserv-core-jira`, sem buscar pais, filhos ou relacionamentos. Ele alimenta o fluxo `fiserv-plan -> fiserv-implementation -> fiserv-dod` com contexto atualizado sem exigir o arquivo de contexto de task versionado em `docs/contexts/task/`. Ver [ADR-0006](../../docs/adr/0006-contexto-jira-sob-demanda-no-cli.md).

Configuracao via variavel de ambiente (nunca via argumento de linha de comando). `ONEFISERV_AI_FLOW_JIRA_BASE_URL` e **opcional**: se nao definida, o CLI usa a URL padrao do ambiente CAT (`https://appdeveng-cat-app.apps.hbosxpftsm0001.fiserv.one/fiserv-core-jira`). Defina a variavel para apontar para outro ambiente (ex.: producao ou um servico local):

```bash
export ONEFISERV_AI_FLOW_JIRA_BASE_URL="https://jira.onefiserv.net/fiserv-core-jira"
export ONEFISERV_AI_FLOW_JIRA_TOKEN="<credencial-somente-leitura>"   # opcional, se o servico exigir
```

`ONEFISERV_AI_FLOW_JIRA_BASE_URL` deve usar HTTPS (HTTP so e aceito para `localhost`, em desenvolvimento/teste) — a URL padrao ja segue essa regra.

Uso:

```bash
npx 1flow-sdlc jira issue PROJ-123
```

Saida em JSON (consumo por agentes/automacao):

```bash
npx 1flow-sdlc jira issue PROJ-123 --json
```

Comportamento:

- A chave e validada no formato publico `PROJETO-NUMERO` (ID numerico interno e rejeitado com mensagem clara)
- **Cache fresco suprime a chamada de rede** (ver [ADR-0007](../../docs/adr/0007-frescor-cache-jira-sob-demanda.md)): se ha uma resposta cacheada dentro do TTL padrao (15 min), o comando retorna `source: "cache"` + `freshness: "fresh"` sem contatar o `fiserv-core-jira`
- `--refresh`: ignora qualquer cache fresco e forca a consulta de rede — use no inicio de cada etapa do fluxo SDLC (plan/implementation/dod) para garantir revalidacao contra o Jira
- `--max-age <segundos>`: sobrescreve o TTL padrao para esta chamada (ex.: `--max-age 0` sempre forca rede, equivalente a `--refresh`)
- Timeout de 10s e ate 2 tentativas apenas para falhas de transporte/429/502/503/504; a consulta e comprovadamente somente leitura, entao repetir e seguro
- Circuit breaker persistente por servico evita martelar um `fiserv-core-jira` indisponivel
- Cache local nao versionado em `~/.onefiserv-ai-flow/jira-cache/` (chaveado por servico + repositorio + worktree + branch + issue) tem dois papeis: suprimir chamadas redundantes quando fresco, e servir como contingencia quando a rede falha ou o circuito esta aberto (nesse caso a resposta indica `freshness: "stale"` e a origem `"cache"`). Cache alem de 24h nunca e servido como contingencia — o comando retorna erro `[unavailable]` em vez de dado potencialmente muito antigo. Entradas expiradas ou excedentes (acima de 200) sao removidas automaticamente a cada execucao
- O envelope de resposta inclui `ageSeconds` (idade do dado retornado) e `revalidated` (indica se esta execucao efetivamente tentou contato de rede, mesmo que o resultado final tenha vindo do cache)
- O comando encerra com exit code diferente de zero e mensagem `[codigo] mensagem` em `stderr` para erros de configuracao, validacao, autenticacao, issue nao encontrada, contrato inesperado ou indisponibilidade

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

Para consumir a ultima versao publicada (instalacao global recomendada):

```bash
npm install -g onefiserv-ai-flow@latest --registry=https://nexus-ci.onefiserv.net/repository/npm-apm0012025/
```

Se quiser previsibilidade (ex.: pipeline), instale versao fixa:

```bash
npm i -g onefiserv-ai-flow@0.1.1 --registry=https://nexus-ci.onefiserv.net/repository/npm-apm0012025/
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

### Grupo `templates` (`.github/templates`)

O manifesto declara o grupo `templates` (`.github/templates/dod` e `.github/templates/checkpoint`), incluido no preset `all` e amarrado via `dependencies` aos assets que o exigem: `agents/fiserv-dod.agent.md` (template do relatorio JSON do DoD e do checkpoint), `agents/fiserv-plan.agent.md`, `agents/fiserv-implementation.agent.md` e `skills/task-context-discovery` (template de checkpoint). Qualquer preset que selecione esses agentes/skill recebe os templates automaticamente pelo fechamento transitivo de `dependencies` — nao e necessario listar `templates` em cada preset individualmente.

**Migracao para instalacoes existentes**: repositorios que ja rodaram `1flow-sdlc init` antes desta versao nao recebem os templates retroativamente — `update` continua reparando apenas a cadeia de hooks de Git, sem copiar assets novos. Para obter os templates, reexecute `1flow-sdlc init` com o mesmo preset usado originalmente.

