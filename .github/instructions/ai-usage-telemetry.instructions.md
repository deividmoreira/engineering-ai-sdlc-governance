---
applyTo: "**"
description: "Protocolo de marcador semântico de telemetria de uso de IA. Aplicado automaticamente em todos os agentes Fiserv SDLC ao final de sua execução."
---

# 1Flow Usage Telemetry — Marcador Semântico dos Agentes

## Visão Geral

O 1Flow Framework coleta métricas de uso de IA (tokens, tempo, modelo, janela de contexto) lendo diretamente os transcripts de chat locais do VS Code (`chatSessions/<sessionId>.jsonl`) a partir do pre-commit (`.github/hooks/usage-telemetry/aggregate.sh`) — nunca lendo prompts, respostas ou código além do estritamente necessário para localizar o marcador abaixo. Esse coletor entrega os **números**: quantos tokens, quanto tempo, qual modelo.

> Nota de arquitetura: esta coleta **não depende de agent hooks** do VS Code (`SessionStart`/`PreToolUse`/`PostToolUse`/`Stop`/`SubagentStart`/`SubagentStop`), que podem estar desabilitados por policy corporativa (`ChatHooks` → `chat.useHooks=false`) em ambientes Fiserv. Ver `.github/hooks/usage-telemetry/adr/0002-telemetria-sem-agent-hooks.md`.

O que a extração **não sabe** é o **significado**: qual etapa do fluxo SDLC estava em execução, qual foi o desfecho, quais skills foram aplicadas. Essa camada de significado só o próprio agente pode fornecer — por isso todo agente 1Flow emite, ao final de sua execução, um **marcador semântico** estruturado.

## O Marcador

Ao concluir sua execução (última linha da resposta, após qualquer handoff), todo agente 1Flow **deve** emitir uma única linha de resumo em texto puro — legível para quem está lendo o chat e, ao mesmo tempo, a própria fonte estruturada da telemetria:

```
[1flow-usage] agent=fiserv-dod version=2.0.16 outcome=approved skills=coverage-enforcement handoff=fiserv-release risk=alto branch=feature-LBCO-1033 repo=ai-sdlc-workflow-ui [/1flow-usage]
```

Gramática: prefixo literal `[1flow-usage] ` + pares `chave=valor` separados por espaço (sem espaço dentro do valor) + sufixo literal ` [/1flow-usage]`. Nunca HTML, nunca JSON.

### Campos permitidos (allowlist — nenhum outro rótulo é aceito)

| Rótulo no marcador | Campo canônico (schema de métricas) | Tipo | Valores | Obrigatório |
|---|---|---|---|---|
| `agent` | `agent` | slug | `^[a-z][a-z0-9-]*$` (ex.: `fiserv-dod`) | Sim |
| `version` | `frameworkVersion` | semver | `^v?[0-9]+\.[0-9]+\.[0-9]+(-[A-Za-z0-9._-]+)?$` (máx. 40 chars; emitir sem `v`, ex.: `2.0.16`) | Não |
| `outcome` | `outcome` | enum | `approved`, `blocked`, `completed`, `error`, `n/a` | Sim |
| `skills` | `skills` | lista separada por vírgula, sem espaços | slugs de `.github/skills/` efetivamente aplicadas | Não |
| `instructions` | `instructions` | lista separada por vírgula, sem espaços | slugs de `.github/instructions/*.instructions.md` **declarados** como relevantes para esta execução (schema 5.0) — mesma validação de `skills`, sempre classificado como declaração do próprio agente, nunca como confirmação de leitura/aplicação | Não |
| `handoff` | `handoffTo` | slug | nome do próximo agente sugerido/invocado | Não |
| `risk` | `riskLevel` | enum | `baixo`, `medio`, `alto`, `critico` | Não |
| `blocking` | `blockingFindings` | inteiro (0-9999) | contagem de itens `[BLOCKING]` ou bloqueios do DoD | Não |
| `files` | `filesPlanned` | inteiro (0-9999) | contagem de arquivos criados/alterados no plano ou implementação | Não |
| `branch` | `branchSlug` | slug-"loose" (`^[A-Za-z0-9][A-Za-z0-9._-]{0,79}$`) | slug da branch atual, **sempre** derivado pela regra de `tel_branch_slug()`: substituir `/` por `-` (nunca `__`), remover `..`, demais caracteres fora de `[A-Za-z0-9._-]` viram `-` (ex.: `feature/LBCO-1033` → `feature-LBCO-1033`) | Não |
| `repo` | `repoName` | slug-"loose" (mesmo padrão acima) | nome do repositório atual (ex.: `ai-sdlc-workflow-ui`) | Não |

> `branch`/`repo` são **auto-declarados** pelo agente a partir do contexto que ele já enxerga (branch/repo atuais) e servem apenas como **cross-check e desempate** — nunca substituem o ledger de posse (`claims.jq`) como fonte de atribuição, pois um marcador é texto emitido pelo próprio modelo e pode, no limite, estar desatualizado ou incorreto. Divergência é contabilizada em `quality.branchMarkerMismatches`, nunca corrige o dado silenciosamente.
>
> **Formato único e obrigatório de `branch=`** (ver tabela de slugs em `.github/skills/environment-preflight/SKILL.md`): a derivação acima é a **única** forma aceita — nunca emita `__` (reservado ao nome de arquivo de `fiserv-plan`/`fiserv-dod`, campo diferente deste), nunca emita apenas a chave Jira isolada (ex.: `LBCO-1033` sem o prefixo da branch) e nunca emita sentinelas (`none`, `n/a`, `unknown`, `dev`, ou `main`/`master` por suposição quando a branch real não foi resolvida) — se a branch não puder ser resolvida pelo protocolo de `environment-preflight`, **omita o rótulo**. Apenas agentes `fiserv-*` emitem este marcador; subagentes genéricos de exploração (ex.: `Explore`) não o emitem. O coletor (`claims.jq`/`aggregate.jq`) tolera formatos equivalentes da MESMA branch (case-insensitive, `__` tratado como `-`, chave Jira isolada) como **defesa em profundidade** contra marcadores antigos ou de terceiros — isso nunca é um contrato alternativo para novos marcadores.

> **Como resolver `branch` e `version`** (ver `.github/skills/environment-preflight/SKILL.md`): o agente **top-level** resolve `branch` pela leitura de `.git/HEAD` (sem terminal) e `version` pela seção F (`.github/.onefiserv-ai-flow-install.json` → `.github/1flow-version` → `app/package.json`) — **nunca** usar `main`/`master` ou uma versão por suposição. Um agente invocado como **subagente** usa os valores recebidos nas linhas `Branch:` e `Framework-Version:` do prompt de delegação do agente pai. Se nenhum método resolver, **omita o rótulo** em vez de adivinhar.

### Regras invioláveis

- **Proibido** incluir texto livre, trecho de código, caminho de arquivo específico, nome de variável de negócio ou qualquer dado do usuário
- **Proibido** qualquer rótulo fora da allowlist acima — rótulos desconhecidos são ignorados pelo coletor, nunca propagados
- Cada valor é um único token sem espaço; `agent`, `handoff` e cada item de `skills`/`instructions` seguem o padrão slug (`^[a-z][a-z0-9-]*$`); `branch`/`repo` seguem o padrão slug-"loose" acima (aceita maiúsculas/dígitos/ponto/underscore/hífen)
- `agent` e `outcome` são **obrigatórios** — a ausência ou invalidade de qualquer um dos dois descarta o marcador inteiro (nenhum campo é aproveitado)
- Se o agente não tiver dado relevante para um campo opcional, **omita o rótulo** — não envie valor vazio
- Deve estar em uma única linha, sem quebras internas
- **Proibido** emitir `model=` ou `subagents=` (schema 5.0) — identidade e modelo de subagente são **observados estruturalmente** pelo coletor a partir de metadados de chamada de ferramenta (`toolInvocationSerialized`/`toolSpecificData.kind=subagent`), nunca declarados pelo marcador; um valor auto-declarado seria menos confiável e redundante

### Por que isso é seguro

O marcador é consumido por `aggregate.sh`/`tel_extract_markers_all` (`.github/hooks/usage-telemetry/lib/common.sh`) — varredura literal (nunca regex) do prefixo `[1flow-usage] `/sufixo ` [/1flow-usage]` no transcript local, seguida de tokenização por espaço e validação individual de cada campo contra um regex/enum fixo. A partir do ADR-0007, a varredura é **request-a-request** (cada `request` do transcript é serializado e varrido isoladamente, inclusive dentro de um snapshot `kind:0` com múltiplos requests) — isso garante que o `requestId` do marcador seja resolvido corretamente mesmo quando vários turnos aparecem na mesma linha do transcript, o que antes fazia a atribuição cair no fallback por contagem. Não há parsing de JSON nem de qualquer estrutura livre: um token fora do padrão `chave=valor` é ignorado, um valor fora do padrão do campo é descartado, e a ausência de `agent`/`outcome` válidos descarta o marcador inteiro. Nada disso é propagado ao arquivo de métricas versionado — é registrado apenas em `collector.log` quando descartado. A atribuição a uma branch específica é feita por um ledger de posse (`claims.jq`), ancorado no merge-base da branch atual, no momento do commit — não há carimbo em tempo real via hook. Os campos `branch`/`repo` (ver ADR-0008) nunca participam dessa atribuição — são lidos apenas para cross-check (`quality.branchMarkerMismatches`) e para desempatar, por `requestId`, um turno disputado entre dois repositórios de um workspace multi-root.

## Quando emitir

- **Sempre** ao final da resposta de qualquer agente `fiserv-*`, inclusive quando invocado como subagente — **mesmo em erro, interrupção ou cancelamento**. Um turno sem marcador correlacionado vira `unknown` **permanentemente** no arquivo de metricas (nao ha correcao retroativa possivel apos o fato — ver ADR-0007)
- **Uma única vez**, sempre na **última linha** da resposta (após qualquer handoff) — não repetir o marcador em turnos intermediários. A ordem estrita importa: é o que faz a **atribuição por span** funcionar corretamente em respostas com múltiplas mensagens/continuações (o coletor reivindica do marcador anterior até este, inclusive)
- Mesmo em caso de erro ou blocker, emitir com `outcome: "error"` ou `outcome: "blocked"` — nunca omitir o marcador para "não poluir" uma resposta com falha
- **Subagentes**: cada subagente invocado emite o seu próprio marcador ao final de sua própria execução; o **agente pai emite o dele por último**, depois de todos os subagentes já terem emitido o deles — a regra de atribuição por span no coletor depende desta ordem cronológica (o marcador do pai fecha o intervalo que pertence a ele, não ao subagente)

## Encoding do artefato (`.1flow/metrics/*.json`)

`.1flow/metrics/*.json` é gravado automaticamente pelo coletor (`tel_atomic_write`) em **UTF-8 sem BOM e LF** — nunca editar manualmente este arquivo. Se precisar inspecioná-lo/editá-lo (depuração), preserve o mesmo encoding (ver [docs/adr/0011-normalizacao-utf8-sem-bom-e-lf.md](../../docs/adr/0011-normalizacao-utf8-sem-bom-e-lf.md)).

## Opt-out


A partir da [ADR-0005](../hooks/usage-telemetry/adr/0005-telemetria-habilitada-por-padrao.md), a coleta é **habilitada por padrão** assim que o hook de pre-commit está instalado. Esta captura respeita o mesmo kill-switch da telemetria de uso:

```bash
# Permanente, nesta máquina (todos os repositórios):
mkdir -p ~/.1flow/telemetry && touch ~/.1flow/telemetry/disabled

# Pontual, em um único commit:
SKIP_USAGE_TELEMETRY=true git commit -m "..."
```

Quando desabilitada, o marcador ainda pode ser emitido (é apenas uma linha de texto sem efeito na conversa), mas o coletor não o persiste.

## Marcador de Proveniência de Código (AIP)

Distinto do marcador semântico `[1flow-usage]` acima (que descreve a **execução do agente**), este marcador identifica **uma unidade de código** criada ou alterada por IA, para apoiar manutenção e investigação de incidentes.

### Formato obrigatório

Todo agente `fiserv-*` que **criar ou alterar** uma função, método ou classe de forma predominantemente gerada por IA **deve** adicionar, na sintaxe de comentário da linguagem do arquivo, imediatamente acima (ou dentro) da unidade afetada:

```
AIP-<identificador-unico> | generated by <modelo>
```

Exemplos:

```typescript
// AIP-550e8400 | generated by claude-sonnet-5
```

```python
# AIP-a1b2c3 | generated by gpt-5.3-codex
```

- **`<identificador-unico>`**: gerado pelo próprio agente com estratégia que evite colisão entre branches/sessões (ex.: prefixo curto de UUID) — nunca um contador sequencial simples
- **`<modelo>`**: o identificador do modelo **efetivamente usado nesta execução** — nunca o modelo configurado no front-matter do agente (`model:`), que é apenas uma preferência, não uma prova de execução. Quando o modelo real não puder ser confirmado, usar literalmente `unknown`
- Em formatos sem suporte a comentário (JSON, YAML de dados, etc.), **omitir o marcador no arquivo** — a contribuição ainda pode ser descrita apenas na mensagem do agente; não há obrigação de anotar

### O que isso NÃO é

- **Não** é uma diretiva de supressão de lint, cobertura, SAST ou SonarQube — o trecho marcado segue sujeito aos mesmos quality gates de qualquer código
- **Não** é prova de autoria de linha — é um sinal operacional, correlacionado (quando possível) com a telemetria estrutural da mesma sessão
- **Não** substitui os guardrails de segurança (GR-SEC-01/02/03) nem o DoD

### Como vira rastreabilidade (sem arquivo próprio)

No `pre-commit`, o coletor de telemetria (`.github/hooks/usage-telemetry/`) varre o diff staged em busca deste marcador e o registra em `blocks[].codeContributions[]` do **mesmo** artefato `.1flow/metrics/<branch-slug>.json` já usado para o marcador `[1flow-usage]` — nunca cria um arquivo por contribuição. Detalhes do formato armazenado (`id`, `operation`, `modelDeclared`, `evidenceStatus`, `detectedAt`) e da garantia de que nenhum caminho de arquivo é persistido: `.github/hooks/usage-telemetry/README.md`, seção "Proveniência de código assistido por IA".

Para localizar o código a partir de um `id`, use busca literal no repositório (ex.: `git grep -n "AIP-<id>"`) — o identificador já está fisicamente no arquivo.

## Referências

- `.github/hooks/usage-telemetry/` — implementação completa e autocontida (coletores, ADRs, schema e README de uso)
- `.github/hooks/usage-telemetry/README.md` — documentação de uso e dicionário de campos
- `.github/hooks/usage-telemetry/adr/0001-1flow-ai-usage-telemetry.md` — decisão arquitetural original
- `.github/hooks/usage-telemetry/adr/0002-telemetria-sem-agent-hooks.md` — evolução para coleta pull sem agent hooks
- `.github/hooks/usage-telemetry/adr/0005-telemetria-habilitada-por-padrao.md` — inversão opt-in → opt-out
- `.github/hooks/usage-telemetry/adr/0007-metricas-granulares-por-commit.md` — schema 3.0 (commits[]/pending), varredura request-a-request, janela merge-base no ledger de posse, remoção do fallback posicional
- `.github/hooks/usage-telemetry/adr/0010-blocos-incrementais-por-commit.md` — schema 4.0: `blocks[]` no lugar de `commits[]`/`pending`, carimbo do SHA em hook de post-commit, canonicalização de nome de agente e `quality.limitationCodes`
