---
name: ai-usage-analysis
description: Analisar métricas de uso de IA (tokens, tempo, modelos, agentes) coletadas pelo 1Flow Framework em .1flow/metrics/*.json.
category: observability
appliesTo: [Any]
version: 1.0.0
---

# Objetivo

Ler e interpretar os arquivos `.1flow/metrics/<branch-slug>.json` produzidos pelo coletor de telemetria de uso de IA (`.github/hooks/usage-telemetry/`) para responder perguntas sobre custo, tempo, modelos e comportamento de uso do 1Flow Framework — sem nunca acessar prompts, respostas ou código-fonte das conversas.

# Quando usar

- Quando o usuário perguntar sobre custo, tokens, tempo ou modelo usado em uma task/branch
- Ao investigar por que uma etapa do SDLC (ex.: `fiserv-dod`) está bloqueando com frequência
- Ao comparar eficiência entre modelos ou agentes
- Ao identificar desperdício de janela de contexto (ex.: excesso de `Tool Definitions` no prompt)
- Ao preparar um resumo periódico de uso de IA para o time

# Fontes de dados

| Arquivo | Conteúdo |
|---|---|
| `.1flow/metrics/<branch-slug>.json` | Métricas cumulativas da branch atual — commitado com o código |
| `.github/hooks/usage-telemetry/README.md` | Dicionário de campos e limitações conhecidas |
| `.github/hooks/usage-telemetry/adr/0001-1flow-ai-usage-telemetry.md` | Decisão arquitetural e trade-offs |

Nunca leia `~/.1flow/telemetry/events/*.ndjson`, `turns/*.json` ou `markers/*.ndjson` diretamente para responder ao usuário — esses são dados brutos locais de trabalho; a fonte de verdade para análise é o arquivo **já agregado e versionado**.

# Instruções

1. Localize o(s) arquivo(s) relevante(s) em `.1flow/metrics/` — normalmente o da branch atual (`git rev-parse --abbrev-ref HEAD` → slug), ou todos os arquivos se a pergunta for comparativa entre tasks
2. Sempre verifique `quality.completeness` e `quality.knownLimitations` antes de tirar conclusões — dado `partial`/`degraded` deve ser comunicado como tal, nunca apresentado como número definitivo. Em particular: no schema 2.0, `byAgent[].copilotCredits` e `sessions[].turns[].agentName` são resolvidos por **correlação posicional heurística** entre turnos e o marcador semântico da mesma sessão (o transcript nunca expõe o nome do modo customizado por turno) — sessões com subagentes tipicamente caem em `agentName: "unknown"`; nunca reporte isso como "o agente X não gastou nada", explique que o crédito não pôde ser atribuído individualmente (o total em `totals.copilotCredits` continua correto e completo)
3. Para perguntas de **custo**: use `totals.copilotCredits` (custo total da branch/task) e `byModel[].copilotCredits` (por modelo). Para "quanto custou cada etapa do SDLC" (por agente), use `byAgent[].copilotCredits` — mas verifique primeiro se há muitos turnos em `agentName: "unknown"`, o que indica correlação turno↔marcador não resolvida (comum em sessões com subagentes) e reduz a confiabilidade da quebra por agente
4. Para perguntas de **tempo**: use `totals.wallClockMs`, `totals.ttftMsP50/P95` (tempo até a primeira resposta) e `byAgent[].durationMs`
5. Para perguntas de **modelo**: use `byModel[]` — compare `avgContextUtilizationPct` (quanto da janela é usada) e `copilotCredits`/`turns` (custo por turno)
6. Para perguntas de **comportamento do fluxo SDLC**: use `sdlc.agentsInvoked`, `sdlc.dodRuns` vs `sdlc.dodApproved` (taxa de aprovação), `sdlc.gateBlocks`
7. Para perguntas de **desperdício de contexto**: use `contextProfile.avgPromptTokenDetailsPct` — um valor alto em `toolDefinitions` sugere que muitas ferramentas estão registradas desnecessariamente; um valor alto em `history` sugere sessões muito longas sem compactação
8. Sempre cite o **período coberto** (`window.firstEventAt`/`lastEventAt`), o **escopo** (`scope.repository`/`branch`) e, quando presente, a **versão do framework** (`frameworkVersion` no topo, em `blocks[]` ou em `executions[]`) na resposta
9. Nunca infira ou peça para expor `identity.userHash` como identificador de pessoa em relatórios amplos — trate como pseudônimo técnico, não reverse-engineer o e-mail

# Checklist de verificação

- [ ] Arquivo(s) fonte identificado(s) corretamente
- [ ] `quality.completeness` verificado e mencionado se não for `full`
- [ ] Resposta cita o escopo (repo/branch) e a janela temporal dos dados
- [ ] Nenhuma tentativa de reidentificar `userHash` como pessoa específica
- [ ] Números apresentados batem com os campos corretos do schema (não confundir `promptTokens` com `totalTokens`, etc.)

# Exemplos

## Bom: resposta com contexto de qualidade do dado
```
Na branch feature/LBCO-984 (dados de 12/08 a 20/08, completude: full):
- 6 turnos, 548.395 tokens totais, custo de ~228.9 créditos Copilot
- Modelo usado: claude-sonnet-4.6 (via copilot/auto), utilização média de contexto: 9%
- Por agente: fiserv-plan ~80 créditos, fiserv-implementation ~140 créditos (correlação turno↔marcador resolvida; sem turnos em "unknown" nesta branch)
- fiserv-dod rodou 1 vez, aprovado na primeira tentativa
```

## Ruim: ignora qualidade do dado e expõe identidade
```
O usuário fulano@fiserv.com gastou 500 mil tokens esta semana.
```
(nunca reverse-engineer userHash; nunca assumir completeness sem checar)

# Escalation

- Pergunta sobre uso agregado de MÚLTIPLOS desenvolvedores/times: escalar para Engineering Enablement (pode exigir agregação fora do escopo por-branch)
- Suspeita de dado incorreto/corrompido: verificar `quality.degradedReasons` e consultar `.github/hooks/usage-telemetry/README.md`

# Referências

- `.github/instructions/ai-usage-telemetry.instructions.md`
- `.github/hooks/usage-telemetry/README.md`
- `.github/hooks/usage-telemetry/adr/0001-1flow-ai-usage-telemetry.md` (proposta original)
- `.github/hooks/usage-telemetry/adr/0002-telemetria-sem-agent-hooks.md` (arquitetura sem agent hooks)
- `.github/hooks/usage-telemetry/adr/0003-schema-metricas-1flow-v2.md` (schema 2.0 — créditos por agente e limpeza de campos)
- `.github/hooks/usage-telemetry/schema/1flow-usage-metrics.schema.json`
