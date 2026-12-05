# ADR-0001: Auto-update do CLI onefiserv-ai-flow e notificação passiva de nova versão

**Data**: 2026-08-28
**Status**: Aceito
**Contexto**: CLI `onefiserv-ai-flow` (app/)
**Decisores**: Time de Engineering Enablement (via sessão de implementação assistida)
**Spike relacionado**: N/A

---

## Contexto e problema

O CLI `onefiserv-ai-flow` é distribuído via Nexus e instalado globalmente (`npm install -g`). Não havia forma embutida de o usuário saber que existe uma versão nova, nem um comando único para atualizar — o fluxo manual exigia lembrar o comando exato de `npm install -g` com o registry correto.

**Drivers de decisão**:
- Reduzir o atrito de manter o CLI atualizado nas máquinas dos usuários
- Nunca comprometer a segurança ou a previsibilidade dos comandos existentes (`init`, `help`) em nome dessa conveniência
- Evitar dependência de rede como caminho crítico — falha de rede não pode quebrar ou atrasar o uso normal do CLI

---

## Opções consideradas

### Opção 1 — Auto-instalação silenciosa sempre que houver versão nova

**Prós**: zero fricção para o usuário.

**Contras**: executa `npm install -g` (e os scripts de post-install do pacote) sem consentimento explícito — risco de supply chain inaceitável; pode surpreender o usuário no meio de outra tarefa.

### Opção 2 — Apenas notificação passiva, sem comando de update

**Prós**: simples, sem risco de execução involuntária.

**Contras**: não resolve o pedido original de ter um comando de atualização; usuário ainda precisa montar o comando manualmente.

### Opção 3 — Notificação passiva com cache + comando `update` explícito, que só instala com confirmação (`--yes`)

**Prós**: some o atrito de descobrir a versão nova e o comando exato, mas a instalação em si continua exigindo uma ação explícita do usuário.

**Contras**: uma checagem de rede a mais por execução (mitigada por cache com TTL).

---

## Decisão

**Opção escolhida**: Opção 3 — notificação passiva com cache (TTL 24h) + comando `update` (com `--check` e `--yes`).

### Justificativa

Resolve o pedido do usuário (comando de update + notificação) sem abrir mão do guardrail de não executar instalação global sem confirmação explícita. O cache com TTL evita que toda invocação do CLI dependa de uma chamada de rede.

### Condições de revisão

Esta decisão deve ser revisada se:
- O time de segurança decidir permitir auto-instalação silenciosa mediante outro controle compensatório
- O registry Nexus adotar autenticação obrigatória mesmo para leitura de metadados (a checagem hoje é anônima)

---

## Consequências

### Positivas
- Usuário é avisado de novas versões sem precisar consultar o Nexus manualmente
- Comando único (`onefiserv-ai-flow update`) centraliza o fluxo de atualização
- Nenhum caminho existente (`init`, `help`) fica mais lento ou frágil: a checagem é fail-open e roda em paralelo lógico ao final do comando

### Negativas / Limitações
- Sem `--yes`, o comando `update` apenas imprime a instrução — não é "um clique"
- A checagem de versão é anônima (não lê token de `.npmrc`); em registries que exigem autenticação para tudo, a notificação simplesmente não aparece (fail-open)

### Riscos
- **Supply chain**: `npm install -g` dispara scripts de post-install do pacote → mitigado exigindo `--yes` explícito para instalar
- **Command injection**: a versão retornada pelo registry vira argumento de processo → mitigado validando a string contra `/^[0-9A-Za-z.\-+]+$/` antes de usá-la, e executando via `execFile` com array de argumentos (`shell: false`)
- **SSRF**: a URL do registry é configurável via flag/env → mitigado validando que o protocolo é `http`/`https` antes de qualquer requisição

---

## Implementação

**Passos de implementação**:
1. Cliente HTTP fail-open (`src/update/registryClient.ts`) com timeout e sem retry
2. Cache local com TTL em `~/.onefiserv-ai-flow/version-check.json`
3. Comando `update` com `--check`/`--yes`/`--registry`
4. Kill-switch via `ONEFISERV_AI_FLOW_NO_UPDATE_CHECK=1`
5. **Hardening (2026-08-31)**, inspirado no padrão de `self-update.ts`/`cli-update-notifier.ts` do `@fiserv/ai-sdlc`:
   - Fallback via `npm view <pkg> version --json` (`src/update/npmViewClient.ts`) quando a consulta HTTP direta falha — cobre registries privados que exigem autenticação, delegando ao `.npmrc`/token já configurado pelo usuário em vez de o CLI ler credenciais diretamente
   - Orquestração das duas estratégias em `src/update/versionResolver.ts` (`resolveLatestVersion`)
   - Mensagem explícita no banner e no comando `update` instruindo agentes de IA a pedirem aprovação do usuário antes de rodar `--yes`

**Responsável**: fiserv-implementation (sessão assistida)

---

## Referências

- [app/docs/Install-doc.md](../../app/docs/Install-doc.md) — seção "Atualizar o CLI"
- [app/src/update/](../../app/src/update/) — implementação
- `ai-sdlc-cli/src/lib/cli-update-notifier.ts` e `ai-sdlc-cli/src/commands/self-update.ts` — referência de padrão adotada no hardening
