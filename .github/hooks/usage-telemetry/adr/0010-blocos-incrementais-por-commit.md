# ADR-0010: Blocos incrementais por commit (schema 4.0)

## Status

Aceita — 2026-09-02.

Atualizada — 2026-09-02 (emenda): modelo simplificado sem `post-commit`.

Substitui parcialmente [ADR-0007](0007-metricas-granulares-por-commit.md) (o par
`commits[]`/`pending` vira `blocks[]`) e
estende [ADR-0008](0008-fidelidade-marcador-e-turnos-incompletos.md) e
[ADR-0009](0009-atribuicao-por-nascimento-de-branch.md), que permanecem válidas no que diz
respeito a estados de turno e ao ledger de posse.

## Contexto

A [ADR-0007](0007-metricas-granulares-por-commit.md) introduziu granularidade por commit no
artefato `.1flow/metrics/<branch-slug>.json` através do par `commits[]` + `pending`, usando
**carimbo diferido**: como o hook roda no `pre-commit`, o SHA do commit que está sendo criado
ainda não existe, então o trabalho ficava em `pending` e só virava uma entrada de `commits[]`
na execução seguinte.

O consumo real desse artefato pelo frontend (`CodingTelemetryPanel`, seção
"Telemetria de Uso de IA (1Flow)") expôs sete problemas concretos:

1. **O trabalho mais recente é invisível.** O seletor de escopo é populado exclusivamente a
   partir de `commits[]`. Como o commit mais novo está sempre em `pending` — e `pending` nunca
   gera uma opção no seletor — o usuário nunca consegue inspecionar o que acabou de fazer. O
   componente inclusive já continha um ramo tratando a chave `'pending'`, inalcançável na
   prática (código morto).
2. **Blocos sem identidade estável.** Cada entrada tinha apenas `commitSha` + `committedAt`.
   Sem chave própria, sem ordem explícita e sem ligação com o commit anterior, não há como
   mapear o histórico para linhas de uma tabela relacional sem inventar a chave no momento da
   ingestão.
3. **Estatísticas de git só no topo.** `aggregate.sh` calculava `git diff --shortstat` uma
   única vez sobre `merge-base..HEAD` e atribuía o resultado a `totals`. Todo
   `commits[].totals.filesTouched/linesAdded/linesRemoved` permanecia zerado.
4. **Prosa estática no lugar de dado.** `quality.knownLimitations[]` carregava dezesseis
   parágrafos de texto explicativo, idênticos em todo artefato de todo repositório
   (aproximadamente 8 KB por arquivo), renderizados na íntegra na UI.
5. **Timestamps de tipos divergentes no mesmo par.** `window.firstEventAt` era epoch em
   milissegundos (número) enquanto `window.lastEventAt` era string ISO 8601. O mesmo ocorria
   em `session.startedAt`/`session.endedAt`.
6. **Identidade de agente não canônica.** `byAgent[]` continha simultaneamente `copilot`,
   `github-copilot` e `vscode:agent` para o mesmo modo nativo; `explore` e `fiserv-explore`
   para o mesmo subagente; e `fiserv-test`, que não corresponde a nenhum agente existente (o
   correto é `fiserv-tester`). Além disso, `agentKind` era derivado por exclusão
   (`não começa com "vscode:"` ⇒ `fiserv`), classificando `copilot`, `explore` e
   `github-copilot` incorretamente como agentes corporativos.
7. **Campos permanentemente nulos.** `quality.sourceFormatVersion` e `byAgent[].agentSource`
   nunca receberam valor útil e nunca foram consumidos.

O objetivo declarado para a próxima etapa é persistir estas métricas em banco e oferecer um
dashboard com drill-down por feature → task → agente/modelo. Manter os sete pontos acima
significaria carregar cada um deles para dentro do modelo relacional.

## Decisão

### 1. `blocks[]` substitui `commits[]` + `pending`

O artefato passa a ter uma **única** lista de blocos. O trabalho deixa de depender de
metadados de commit por bloco para navegação. Todo bloco é identificado por `blockId` e
`sequence`, ambos estáveis.

```jsonc
{
  "blockId": "blk-000005",          // estável desde o nascimento, nunca muda
  "sequence": 5,                     // monotônico por branch, nunca reutilizado
  "blockOrigin": "collector",       // "collector" | "migrated-schema2" | "migrated-schema3"
  "totals": { "…": "…" },
  "byModel": [],
  "byAgent": [],
  "sessions": [],
  "contextProfile": { "…": "…" },   // novo: por bloco
  "sdlc": { "…": "…" }               // novo: por bloco
}
```

A chave natural para o banco é `(repository, branch, sequence)`. `blockId` é derivado
deterministicamente de `sequence` (`"blk-" + zero-padded(6)`) e existe para ser referenciado
sem carregar as três colunas.

Blocos históricos são **congelados**: nunca são recomputados, mesmo que os turnos que os
compõem voltem a aparecer no transcript local. A cada execução, o coletor cria no máximo um
novo bloco com os turnos ainda não presentes nos blocos já persistidos (idempotência por
`requestId`, conforme ADR-0007).

O topo do arquivo (`totals`, `byModel`, `byAgent`, `contextProfile`, `sdlc`, `window`)
permanece **cumulativo e recalculado do zero** a cada execução — é o resumo acumulado da
branch inteira.

### 2. Sem carimbo de `post-commit`

Na versão emendada, o fluxo fica exclusivamente no `pre-commit`. O arquivo de métricas não
carrega `commitSha` por bloco; a navegação e persistência usam `blockId`/`sequence` como
identidade estável.

### 3. Estatísticas de git por bloco

- Bloco incremental, no `pre-commit`: `git diff --cached --shortstat` — exatamente o diff que
  está prestes a virar commit.
- `totals` do topo: permanece `merge-base..HEAD`, que é o diff **líquido** da branch. Não é a
  soma dos blocos, e isso é intencional: um arquivo alterado em três commits conta uma vez no
  líquido e três vezes na soma.

### 4. Normalizações

- **Timestamps**: todos ISO 8601 UTC (`window.*`, `session.*`, `turn.*`), via `turnTimeToIso`,
  que aceita epoch em milissegundos ou string e auto-cura artefatos antigos.
- **Nome canônico de agente**: `fiserv-test` → `fiserv-tester`; `fiserv-explore` → `explore`;
  `copilot`/`github-copilot` → `vscode:agent`.
- **`agentKind` derivado do nome canônico**, por allowlist explícita, nunca por exclusão:
  `fiserv-*` ⇒ `fiserv`; `vscode:*` e `explore` ⇒ `vscode-native`; qualquer outro ⇒ `unknown`.
- **`contextOverflow`**: quando a utilização de janela de contexto reportada pelo transcript
  ultrapassa 100 % (observado: 128,22 %), o valor bruto é **preservado** e um booleano
  `contextOverflow: true` é adicionado ao item de `byModel`. O dado incoerente é sinalizado,
  nunca mascarado — a causa raiz está na captura do VS Code e está fora do escopo desta ADR.
- **`contextProfile`**: os percentuais são renormalizados para somar 100 (antes somavam
  102,46 % por serem médias independentes de amostras de tamanhos diferentes).

### 5. Limitações viram códigos

`quality.knownLimitations[]` (prosa) é substituído por `quality.limitationCodes[]`, uma lista
de identificadores curtos e estáveis:

| Código | Significado |
|---|---|
| `no-agent-hooks` | Agent hooks do VS Code desabilitados por policy corporativa (ADR-0002) |
| `transcript-unstable` | O formato do transcript de chat não é API estável do VS Code |
| `marker-span-attribution` | Atribuição de agente por span de marcador, com zonas ambíguas em `unknown` (ADR-0007) |
| `ledger-branch-ownership` | Posse por ledger ancorado no nascimento da branch (ADR-0009) |
| `multiroot-first-claim` | Em workspace multi-root, o primeiro commit reivindica o turno disputado |
| `max-sessions-cap` | `MAX_SESSIONS` limita quantos transcripts são varridos por rodada |
| `marker-veto-only` | `branch=`/`repo=` no marcador apenas vetam posse, nunca concedem (ADR-0009) |
| `turn-state-includes-failed` | `totals.*` inclui turnos cancelados/com erro desde o schema 3.1 (ADR-0008) |
| `migrated-legacy-block` | Há ao menos um bloco cuja separação por commit não é recuperável |
| `context-utilization-overflow` | Ao menos um modelo reportou utilização de contexto acima de 100 % |

Os dois últimos são **condicionais** — só aparecem quando efetivamente aplicáveis àquele
artefato. O texto completo de cada código vive no `README.md` deste diretório e no mapa de
rótulos do frontend; o artefato carrega apenas o identificador.

### 6. Remoções (breaking)

`pending`, `sessions[]` no topo (legado 2.0/1.1), `commits[]`, `quality.knownLimitations`,
`quality.sourceFormatVersion`, `byAgent[].agentSource` e `commits[].migratedFromSchema2` (este
último absorvido por `blockOrigin`). Campos de bloco dependentes de carimbo (`commitState`,
`commitSha`, `parentSha`, `committedAt`, `stampedAt`) tornam-se opcionais legados.

### 7. Migração automática

Na primeira execução sobre um artefato 3.x, o coletor converte `commits[]` → `blocks[]`
(`blockOrigin: "migrated-schema3"`, `sequence` atribuído pela ordem de `committedAt`) e
`pending` → bloco `staged`. Um artefato 2.0/1.1 com `sessions[]` no topo continua virando um
único bloco, agora com `blockOrigin: "migrated-schema2"`. Nenhuma separação por commit
anterior à ADR-0007 é recuperável retroativamente — isso é sinalizado pelo `blockOrigin` e
pelo código `migrated-legacy-block`.

## Consequências

- (+) O trabalho mais recente passa a ser visível e navegável no instante do commit, em vez de
  aparecer apenas um commit depois.
- (+) O artefato ganha chave natural, ordem explícita e encadeamento por `parentSha` — pronto
  para ingestão relacional sem heurística no consumidor.
- (+) Cada bloco carrega suas próprias estatísticas de git, `contextProfile` e `sdlc`, o que
  torna o drill-down por commit correto (antes, selecionar um commit ainda exibia o perfil de
  contexto e o SDLC da branch inteira).
- (+) Redução de aproximadamente 8 KB por artefato pela remoção da prosa estática.
- (−) **Breaking change.** Consumidores do schema 3.x precisam de uma camada de compatibilidade.
  O frontend passa a projetar `commits[]`/`pending` para `blocks[]` em memória ao ler um
  artefato antigo, de modo que branches abertas antes desta versão continuem renderizando.
- (−) O bloco não traz `commitSha` no próprio artefato; consumidores devem relacionar com o
  commit analisado por contexto externo (ex.: registro capturado no frontend ou persistência
  em banco).
- (+) Elimina a complexidade operacional de `post-commit` e os efeitos colaterais de arquivo
  alterado logo após commit.

## Alternativas consideradas

- **Manter o carimbo diferido e apenas expor `pending` no seletor.** Menor mudança, mas
  mantém o atraso de um commit para o SHA e continua sem identidade estável de bloco — o
  problema de fundo para a persistência em banco permaneceria.
- **Schema 3.3 puramente aditivo.** Zero risco de quebra, mas carregaria timestamps de tipos
  mistos, aliases de agente e campos permanentemente nulos para dentro do modelo relacional,
  onde o custo de corrigir é muito maior.
- **Reprocessar retroativamente os artefatos já commitados.** Descartado: os transcripts
  locais que originaram aqueles dados podem já ter sido removidos (`MAX_SESSIONS`), e
  reescrever histórico versionado produziria diffs enormes sem ganho de fidelidade.
