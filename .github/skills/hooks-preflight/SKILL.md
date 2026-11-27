---
name: hooks-preflight
description: Protocolo de verificação/reparo dos Git hooks de telemetria de uso de IA (pre-commit) no início de qualquer agente Fiserv SDLC, independente de haver chave Jira conhecida. Use ao iniciar fiserv-plan, fiserv-implementation ou fiserv-dod para garantir que a cadeia de hooks esteja instalada antes de prosseguir.
category: sdlc-governance
appliesTo: [Java, Node.js, Python, Dart, Go, .NET]
version: 1.0.0
---

# Hooks Preflight — Verificação/Reparo Automático de Telemetria

## Objetivo

Garantir que a cadeia de Git hooks de telemetria de uso de IA (`.github/hooks/usage-telemetry/install.sh`, ver ADR-0009 no framework) esteja instalada no repositório de trabalho **antes** de iniciar qualquer tarefa de agente — sem depender de o agente ter consultado o Jira (`1flow-sdlc jira issue`) nesta execução.

## Quando executar

No **início** de `fiserv-plan`, `fiserv-implementation` e `fiserv-dod` — **sempre**, mesmo sem chave Jira determinada e mesmo que o Jira já tenha sido consultado nesta sessão. Este protocolo é independente do de `task-context-discovery` e não o substitui.

## Comando

Via `#tool:runInTerminal`, a partir da raiz do repositório (`git rev-parse --show-toplevel`):

```bash
npx --no-install 1flow-sdlc update --target . --check --json
```

- `--target .` ativa a reconciliação **local** dos hooks (distinto de `update` sem `--target`, que é auto-atualização global do CLI)
- `--check` é somente leitura — nunca escreve
- `--json` retorna `{ applicable, ok, message, hooks }`

### Interpretação do resultado

| Campo | Valor | Ação |
|---|---|---|
| `applicable=false` | repositório não distribui a cadeia de telemetria | nada a fazer, prosseguir normalmente |
| `applicable=true`, `ok=true` | hooks instalados e íntegros | prosseguir normalmente |
| `applicable=true`, `ok=false` | hooks ausentes/desatualizados | tentar reparo (próximo passo) |

### Reparo automático

Se `ok=false` e `applicable=true`, tentar reparo idempotente (nunca sobrescreve hook de terceiro nem `core.hooksPath` customizado — recusa nesse caso):

```bash
npx --no-install 1flow-sdlc update --target . --json
```

- Sucesso (`ok=true`) → prosseguir normalmente, sem necessidade de reportar ao usuário
- Falha (`ok=false`) → avisar o usuário com a mensagem retornada (`hooks.output`) e prosseguir (fail-open) — não é um guardrail bloqueante

## Fail-open

- Binário `1flow-sdlc` não encontrado (`npx` não resolveu) → indisponibilidade de ferramenta, não falha de verificação — seguir normalmente sem repetir a tentativa
- Sem `git` ou fora de um repositório → não aplicável, seguir normalmente
- **Ferramenta de terminal (`execute`) indisponível ou negada** (não listada em `tools:` desta execução, workspace não confiável, processo não inicia) → não é possível executar este comando; siga o protocolo de aviso de `.github/skills/environment-preflight/SKILL.md` (seção D) uma única vez e prossiga sem bloquear o agente
- Qualquer falha de reparo → registrar como observação no plano/checkpoint/relatório (não bloqueia o fluxo do agente nem é um dos 7 critérios do DoD)

## Diferença em relação à consulta Jira sob demanda

Este protocolo é **independente** de `.github/skills/task-context-discovery/SKILL.md` — não requer chave Jira nem consulta ao `1flow-sdlc jira issue`. Os dois comandos (`update --target` e `jira issue`) são subcomandos distintos do mesmo CLI e podem ser executados na mesma fase sem conflito.
