---
name: framework-update-preflight
description: Protocolo para verificar, no início de um agente fiserv-* invocado diretamente pelo usuário, se existe versão mais nova do CLI global onefiserv-ai-flow (cache de 24h) e, havendo, perguntar se o usuário deseja atualizar agora. Use ao iniciar qualquer agente fiserv-* top-level com ferramentas de terminal e de pergunta ao usuário, antes ou logo após o hooks-preflight.
category: sdlc-governance
appliesTo: [Java, Node.js, Python, Dart, Go, .NET, PL/SQL]
version: 1.0.0
---

# Framework Update Preflight — Verificação de Versão do CLI Global

## Objetivo

Garantir que o usuário trabalhe com uma versão atualizada do framework 1Flow, verificando — de forma barata e sem rede na maioria das execuções — se há uma versão mais nova do CLI global `onefiserv-ai-flow` e, havendo, perguntando explicitamente se deseja atualizar agora. Nunca atualiza sem aprovação do usuário (ver `docs/adr/0001-auto-update-cli-e-notificacao-de-versao.md` e `docs/adr/0014-preflight-de-atualizacao-e-invocacao-npm-cross-platform.md`).

## Quando executar

- Somente quando o agente foi **invocado diretamente pelo usuário** (top-level) — nunca quando invocado como subagente (prompt de delegação contém a linha `Branch:`, ver `.github/skills/environment-preflight/SKILL.md` seções B/C).
- Somente em agentes com ferramenta de terminal (`execute`) **e** de pergunta ao usuário (`vscode/askQuestions`) disponíveis.
- **Uma única vez por conversa**: se `/memories/session/framework-update.md` já existir nesta conversa com um estado (`checked`, `declined`, `updated` ou `failed`), pule em silêncio e prossiga com a tarefa original. Em agente sem `vscode/memory` disponível, use o mesmo critério aplicado ao contexto já observado nesta conversa (sem ferramenta de memória persistente).
- Roda **depois** da seção E de `environment-preflight` (harness) e, nos agentes que já o possuem, **antes ou logo após** o `hooks-preflight` — a ordem entre os dois não é significativa, pois são protocolos independentes.

## Comando

Idêntico em zsh, bash, PowerShell, cmd e Git Bash — sem `&&`, pipes, `2>&1` ou qualquer sintaxe específica de shell:

```
1flow-sdlc update --check --json --max-age 86400
```

Se o shell reportar "comando não encontrado", tente como fallback (mesmo padrão usado por `hooks-preflight` e pelo `jira issue`):

```
npx --no-install 1flow-sdlc update --check --json --max-age 86400
```

Leia o JSON retornado diretamente da saída do terminal — não é necessário `jq` nem qualquer parsing externo.

### Interpretação do resultado

| Campo (`updateAvailable`, `source`, ...) | Situação | Ação |
|---|---|---|
| `updateAvailable=false`, `source` qualquer | já está na versão mais recente, ou registry indisponível | gravar `checked` e seguir em silêncio |
| `source=disabled` | kill-switch `ONEFISERV_AI_FLOW_NO_UPDATE_CHECK=1` definido | seguir em silêncio, sem gravar estado (não é uma decisão do usuário nesta conversa) |
| `updateAvailable=true` | há versão mais nova (`latestVersion` > `currentVersion`) | perguntar ao usuário (próxima seção) |

## Pergunta ao usuário

Use `vscode/askQuestions` com uma única pergunta de opções fixas (`allowFreeformInput=false`):

- **Pergunta**: "Nova versão do 1Flow disponível: `{latestVersion}` (atual: `{currentVersion}`). Atualizar o CLI global agora?"
- **Opções**:
  - "Atualizar agora"
  - "Agora não (perguntar novamente em outra conversa)"

## Fluxo após a resposta

### Aprovado ("Atualizar agora")

1. Executar: `1flow-sdlc update --yes --json` (mesmo fallback `npx --no-install` se necessário).
2. **Nunca confiar apenas no exit code** deste comando no Windows — se o shim `1flow-sdlc.cmd` for substituído durante a própria execução, o processo em andamento pode reportar um erro espúrio mesmo com a instalação concluída. Reverificar sempre com: `1flow-sdlc update --check --json --max-age 0` (força consulta fresca, ignorando o cache).
3. Sucesso = `currentVersion` da reverificação é igual ao `latestVersion` observado no passo anterior. Gravar `updated` em `/memories/session/framework-update.md` e exibir uma linha curta de confirmação (ex.: "1Flow atualizado para a versão X.").
4. Falha — usar o `errorCode` do resultado de `update --yes`:
   - `EACCES`: orientar a configurar um diretório de instalação global do próprio usuário (tabela abaixo) e o comando manual de instalação; **nunca** executar `sudo` ou `Start-Process -Verb RunAs` automaticamente.
   - `NPM_NOT_FOUND`: orientar verificar se Node.js/npm está instalado e no PATH.
   - `UNSAFE_ARGS` (Windows, fallback com shell): orientar o comando manual exibido na mensagem — nunca tentar contornar a validação.
   - Qualquer outro `errorCode`: exibir a `message` retornada e o comando manual equivalente.
   - Em qualquer falha, gravar `failed` e **seguir com a tarefa original** (fail-open) — a falha de atualização nunca bloqueia o agente.

### Recusado ("Agora não")

Gravar `declined` em `/memories/session/framework-update.md` e seguir imediatamente com a tarefa original, sem nenhum aviso adicional.

## Comandos manuais de instalação por sistema operacional (em caso de `EACCES`)

| Sistema | Comando |
|---|---|
| macOS/Linux (zsh/bash) | `npm config set prefix ~/.npm-global && export PATH=~/.npm-global/bin:$PATH` |
| Windows PowerShell | `npm config set prefix "$env:USERPROFILE\.npm-global"` (adicionar a pasta ao `PATH` do usuário) |
| Windows Git Bash | `npm config set prefix ~/.npm-global && export PATH=~/.npm-global/bin:$PATH` |

Após configurar, repetir `1flow-sdlc update --yes`.

## Fail-open

- Binário `1flow-sdlc` não encontrado em nenhuma das duas formas → indisponibilidade de ferramenta, não falha de verificação — seguir normalmente sem repetir a tentativa nesta conversa, sem gravar estado.
- **Ferramenta de terminal (`execute`) ou de pergunta (`vscode/askQuestions`) indisponível** → este protocolo simplesmente não se aplica a este agente/execução; não duplicar o aviso de capacidade reduzida de `environment-preflight` seção D.
- Registry indisponível (timeout, proxy, sem `.npmrc`) → `source=unavailable`, seguir normalmente.
- Qualquer erro inesperado ao interpretar o JSON (saída vazia, JSON inválido) → tratar como indisponibilidade de ferramenta e seguir sem bloquear.

## Telemetria

- Não adicionar rótulos fora da allowlist oficial ao marcador `[1flow-usage]` (ver `.github/instructions/ai-usage-telemetry.instructions.md`; o campo `version=<semver>` registra a versão do framework instalada no repositório).
- Quando este protocolo efetivamente executar (não for pulado), incluir `framework-update-preflight` na lista de `skills=` do marcador emitido ao final da execução.

## Escopo desta skill

- Atualiza **somente** o pacote npm global `onefiserv-ai-flow` (o CLI `1flow-sdlc`). **Não** sincroniza os assets `.github/` já instalados no repositório consumidor — isso continua sendo responsabilidade de `1flow-sdlc update --target .` (ver `.github/skills/hooks-preflight/SKILL.md`) ou de um `init`/`doctor --fix` futuro, fora do escopo deste protocolo.
- A recusa do usuário vale apenas para a conversa atual — uma nova conversa pergunta novamente (nenhum adiamento persistente é gravado fora de `/memories/session/`).
