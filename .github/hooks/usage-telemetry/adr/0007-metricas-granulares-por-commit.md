# ADR-0007: Métricas Granulares por Commit, Fim do Fallback Posicional e Janela Merge-Base no Ledger de Posse

## Status
Aceita — emenda [ADR-0002](0002-telemetria-sem-agent-hooks.md) (janela merge-base no ledger de
posse) e [ADR-0003](0003-schema-metricas-1flow-v2.md) (schema 3.0); torna parcialmente
superseded a [ADR-0006](0006-correlacao-marcador-turno-por-requestid.md) (remove o fallback
posicional descrito em seu item 3).

## Contexto

Três limitações concretas do coletor, todas expostas ao revisar o arquivo real gerado para a
task `LBCO-1033` após a correção da ADR-0006:

1. **Sem granularidade por commit**: `.1flow/metrics/<branch-slug>.json` guarda apenas um
   acumulado da branch inteira (`totals`/`byModel`/`byAgent`/`sessions[]` no topo). Não é
   possível responder "quanto custou o commit X" — apenas "quanto custou a branch até agora".
2. **Fallback posicional ainda presente**: mesmo após a ADR-0006, um único marcador sem
   `requestId` resolvível (ex.: reivindicado antes daquela correção, ou cujo turno pertence a
   outra branch) derrubava a sessão **inteira** de volta para a heurística de contagem exata da
   ADR-0003 — a origem raiz era a varredura de marcador em `tel_extract_markers_all` tratar a
   linha `kind:0` (snapshot completo, potencialmente com vários `requests[]`) como um blob único,
   sem conseguir dizer de qual request do lote um marcador específico veio.
3. **Dois vetores de perda de dados no ledger de posse (`claims.jq`)**:
   - **Bootstrap**: a primeira execução em uma máquina fixa `watermark = agora` e não reivindica
     nenhum turno anterior — todo histórico local prévio ao primeiro commit com o coletor fica
     órfão para sempre.
   - **Marcador órfão**: um marcador só é elegível se a sessão tiver turno com
     `completedAt > watermark`. Se o VS Code gravar o marcador (ao final da resposta) **depois**
     de um commit que já avançou o watermark além daquele turno, o marcador nunca mais se torna
     elegível — mesmo que o turno em si já pertença à branch.

Adicionalmente, o hook roda no **pre-commit**, quando `HEAD` ainda é o commit **pai** do que está
sendo criado — uma restrição estrutural que qualquer desenho de granularidade por commit precisa
respeitar: o SHA do commit N nunca está disponível durante a própria execução que grava os dados
de N.

## Decisão

### 1. Cobertura total de `requestId` — varredura request-a-request

`tel_extract_markers_all` (`lib/common.sh`) para de varrer a linha `kind:0` como blob único e
passa a iterar `v.requests[]` **item a item**, serializando e varrendo cada request
isoladamente — o índice é conhecido por construção, então o `requestId` é sempre resolvível.
`kind:2` (append) e `kind:1` (correção pontual) já resolviam o índice corretamente e permanecem
inalterados. Resultado: cobertura de `requestId` próxima de 100% nos marcadores extraídos.

### 2. `commits[]` por carimbo diferido + `pending`

- `aggregate.sh` resolve `HEAD_COMMIT` (`git rev-parse --short HEAD`, vazio no primeiro commit
  do repositório) e `HEAD_COMMITTED_AT`, e os passa a `aggregate.jq`.
- **Carimbo diferido**: como o hook roda no pre-commit, o que se carimba a cada execução é o
  **HEAD atual** (que já existe) — o trabalho gravado como `pending` na execução anterior
  finalmente ganha um `commitSha` real. O trabalho do commit que está sendo criado agora só será
  carimbado na **próxima** execução do hook, quando HEAD já tiver avançado até ele.
- **Upsert por `commitSha`**: nunca duplica ao reexecutar o hook antes do commit se efetivar
  (ex.: outro hook do pre-commit falha e o processo é reexecutado) — cobre também a maioria dos
  casos de `git commit --amend`.
- `pending` passa a conter apenas os turnos reivindicados por esta branch que ainda não estão em
  nenhum `commits[].sessions[].turns[]`.
- `totals`/`byModel`/`byAgent`/`contextProfile`/`window` no **topo** do arquivo continuam sendo o
  acumulado da branch inteira (recomputados do zero a cada execução, nunca incrementados) — é o
  "resumo geral com o acumulado do commit para trás" pedido, preservando compatibilidade com
  consumidores que só leem o topo.
- `sessions[]` **deixa de existir no topo**: o detalhe de turnos agora vive em
  `commits[].sessions[]` e `pending.sessions[]`.
- **Migração automática 2.0 → 3.0**: o `sessions[]` legado do arquivo já commitado vira **uma
  única** entrada de `commits[]` (`commitSha = scope.baseCommit`, `migratedFromSchema2: true`) —
  a separação por commit anterior a esta versão não é recuperável retroativamente, e isso é
  documentado, não escondido.
- `tel_metrics_is_empty()` (`lib/common.sh`) — que decide se o arquivo é estagiado no commit — é
  atualizado para considerar `commits[]`/`pending.sessions[]` (schema 3.0) além de `sessions[]`
  (schema 2.0/1.1, compatibilidade). Sem essa correção o arquivo seria considerado sempre vazio
  e **nunca mais seria commitado** — um risco de regressão silenciosa identificado e corrigido
  na mesma mudança que remove `sessions[]` do topo.

### 3. Fim do fallback posicional — resolução por marcador, ciente de ambiguidade

Com cobertura de `requestId` próxima de 100% (item 1), o fallback da ADR-0006 deixa de ser
necessário e é removido. `resolveAgentsForSession` passa a resolver **por marcador**, nunca mais
degradando a sessão inteira:

- marcador resolvido a um índice de turno → reivindica o span `(último resolvido, idx]`, como na
  ADR-0006;
- marcador **irresolúvel** (sem `requestId`, ou `requestId` de um turno que não pertence a esta
  branch) → registra ambiguidade; o intervalo correspondente fica em `agentName: null`
  (`unknown`), e o **próximo** marcador resolvido reivindica apenas o próprio índice (não recupera
  retroativamente o trecho ambíguo);
- múltiplos marcadores no mesmo índice (subagentes) → o de maior `ordinal` prevalece (agente
  pai), inalterado da ADR-0006.

`quality.agentAttribution` passa a ter o enum `exact` / `partial` / `none` (`positional` é
removido do vocabulário ativo, mas o frontend mantém compatibilidade de leitura para artefatos
antigos). `partial` substitui `positional` como sinal de "houve degradação parcial" — a
diferença semântica é que agora **apenas o trecho ambíguo** vira `unknown`, nunca a sessão
inteira.

### 4. Janela merge-base no ledger de posse (`claims.jq`)

- `aggregate.sh` calcula o timestamp do merge-base já resolvido para as estatísticas de diff
  (`git log -1 --format=%ct <merge-base>` → epoch ms) e passa como `--argjson branchStartMs`.
- Em `claims.jq` §2, o turno passa a ser elegível se
  `completedAtMs > watermarkMs OU completedAtMs >= branchStartMs` (e ainda não reivindicado por
  ninguém) — corrige o bootstrap sem despejar histórico de branches/tasks anteriores ao
  nascimento desta branch. Ausência de merge-base (`branchStartMs = null`) mantém apenas o
  predicado de watermark (fail-open).
- Em `claims.jq` §3, a elegibilidade do marcador deixa de depender do watermark da sessão e
  passa a depender de **posse do turno**: um marcador é elegível se algum turno daquela sessão
  já pertence a esta branch no ledger atualizado nesta mesma rodada — fecha a janela do vetor
  "marcador órfão" sem afrouxar a proteção anti-retroativa (o ledger continua aditivo e nunca
  reatribui um turno já possuído por outra branch).

### 5. Frontend: navegação por commit

`CodingTelemetryPanel` ganha um segundo seletor (independente do seletor de captura existente,
que troca entre snapshots do arquivo inteiro salvos no localStorage): "Acumulado da branch" +
uma entrada por `commits[]` (SHA curto, data, créditos) + "Em andamento" (`pending`, quando há
sessões pendentes). Ao trocar a seleção, KPIs/Por Modelo/Por Agente/Sessões passam a refletir
apenas aquele escopo. Artefatos sem `commits[]` (schema 2.0/1.1) continuam renderizando
exatamente como antes, sem esse seletor adicional — o array `sessions[]` legado no topo do
schema é mantido como tipo depreciado (nunca mais emitido, apenas lido) exatamente para isso.

## Alternativas consideradas

1. **Carimbar o commit com um hook de post-commit** (em vez de carimbo diferido no pre-commit
   seguinte) — Rejeitada: exigiria um segundo hook e ainda assim teria uma janela de corrida com
   o pre-commit da rodada seguinte; o carimbo diferido resolve com a mesma infraestrutura já
   existente (um único hook), ao custo de um commit de atraso — aceitável e documentado.
2. **Teto de retenção em `commits[]`** (ex.: manter apenas os últimos N) — Rejeitada nesta
   versão por decisão explícita do usuário: reter todos os commits da branch. Mitigado por
   `commits[].sessions[]` reaproveitar exatamente os mesmos turnos que hoje já vivem em
   `sessions[]` no topo — o crescimento de armazenamento não muda de ordem de grandeza.
3. **Resolver o cap `MAX_SESSIONS=50`** (transcripts além dos N mais recentes nunca são
   varridos) — Fora de escopo desta ADR; permanece documentado em `quality.knownLimitations`
   como limitação conhecida, não uma regressão introduzida aqui.
4. **Persistir o histórico por commit em um banco de dados** em vez do próprio JSON versionado
   — Rejeitada: quebraria a arquitetura "pull local, sem infraestrutura externa" de todas as ADRs
   anteriores (0001/0002/0004) sem necessidade — o volume de dados por branch não justifica.

## Consequências

### Positive

- Permite responder "quanto custou este commit" e "quanto custou a branch inteira" a partir do
  mesmo arquivo, sem duplicar a extração de turnos.
- Fim do fallback posicional: um único marcador problemático deixa de contaminar sessões
  inteiras — apenas o trecho genuinamente ambíguo fica `unknown`. Validado com dados reais desta
  mesma branch: `byAgent` passou a resolver corretamente `fiserv-plan`, `fiserv-implementation`,
  `fiserv-architect`, `fiserv-test` etc., com apenas um pequeno resíduo em `unknown` (contra
  100% em `unknown` antes da correção).
- Fecha dois vetores de perda de dados de uma vez: bootstrap (turnos órfãos por nascimento de
  branch) e marcador tardio (perdido depois que o watermark avança).
- Migração automática, sem exigir nenhuma ação manual do usuário, e sem quebrar consumidores que
  só leem o topo do arquivo (que permanece o acumulado da branch).

### Negative

- **Breaking change de schema** no artefato versionado (`sessions[]` sai do topo). Mitigado por
  migração automática 2.0 → 3.0 e por o frontend tolerar ambos os formatos.
- Carimbo diferido introduz um atraso de "um commit" entre o trabalho acontecer e ele aparecer
  em `commits[]` com um SHA real — documentado, não escondido; `pending` deixa claro que aquele
  trabalho ainda não foi carimbado.
- `git commit --amend` pode, em cenários específicos (reescrita de HEAD sem a rodada
  intermediária do hook), levar a uma entrada de `commits[]` referenciando um SHA que deixou de
  existir no histórico da branch — limitação conhecida, coberta por teste dedicado, sem
  mitigação automática nesta versão.
- Sem teto de retenção, `commits[]` cresce indefinidamente com a idade da branch — aceito como
  decisão explícita; o volume por turno é o mesmo que já existia em `sessions[]`.

## Conformidade

- **GR-SEC-01/GR-SEC-03**: a varredura request-a-request lê exatamente o mesmo campo de
  resposta que a varredura em blob já lia — nenhum campo novo de conteúdo é persistido; a
  allowlist e a busca literal (nunca regex/eval) do marcador permanecem intactas.
- **GR-OPS-07**: sem mudança nos logs estruturados do coletor (`collector.log`).
- Fail-open preservado em toda a cadeia: `branchStartMs` ausente mantém o comportamento anterior
  (watermark puro); `headCommit` vazio (primeiro commit do repositório) não carimba nada, apenas
  acumula em `pending`.

## Referências

- [ADR-0002](0002-telemetria-sem-agent-hooks.md) — arquitetura pull sem agent hooks; esta ADR
  emenda a seção de bootstrap/watermark do ledger de posse
- [ADR-0003](0003-schema-metricas-1flow-v2.md) — schema 2.0; esta ADR introduz o schema 3.0
  (`commits[]`/`pending`, remoção de `sessions[]` do topo)
- [ADR-0006](0006-correlacao-marcador-turno-por-requestid.md) — join exato por `requestId` e
  atribuição por span (mantidos); o fallback posicional do item 3 é removido por esta ADR
- `.github/instructions/ai-usage-telemetry.instructions.md` — regras de emissão do marcador
  (reforçadas nesta mudança: sempre emitir mesmo em erro, uma única vez na última linha,
  subagente antes do pai)
- `.github/hooks/usage-telemetry/test-aggregate.sh` — cenários de carimbo diferido, upsert por
  `commitSha`, janela merge-base, marcador tardio, migração 2.0→3.0
