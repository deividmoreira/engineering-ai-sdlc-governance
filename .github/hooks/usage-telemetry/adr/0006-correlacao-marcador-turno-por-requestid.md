# ADR-0006: Correlação Turno↔Marcador por `requestId` (Emenda à ADR-0003)

## Status
Aceita — **parcialmente superseded pela [ADR-0007](0007-metricas-granulares-por-commit.md)**:
o fallback posicional descrito no item 3 da Decisão (mistura sessão inteira para a heurística de
contagem da ADR-0003 quando qualquer marcador não resolve) foi **removido**. A partir da
ADR-0007, a varredura de marcadores passou a ser request-a-request (cobertura de `requestId`
próxima de 100%), permitindo resolução **por marcador, ciente de ambiguidade**, em vez de
degradar a sessão inteira. O restante desta ADR (join exato por `requestId`, atribuição por
span, item 4 de retroatividade) permanece válido e inalterado.

## Contexto

A [ADR-0003](0003-schema-metricas-1flow-v2.md) introduziu uma heurística **posicional** para
correlacionar turnos (tokens/créditos/tempo) aos marcadores semânticos (`[1flow-usage]
agent=... [/1flow-usage]`) que carregam o nome real do agente: por sessão, se o número de
turnos fosse **exatamente igual** ao número de marcadores, o turno *i* era atribuído ao agente
do marcador *i*; caso contrário, **nenhum** turno era atribuído (bucket `agentName: "unknown"`).

Essa heurística assumia implicitamente que a divergência de contagem só acontecia em sessões
com subagentes (1 turno visível gera N marcadores). Na prática, o caso **mais comum** de
divergência é outro, completamente diferente: **continuação automática de resposta** — quando
uma resposta longa consome múltiplas requisições (`requestId`s) do modelo, mas o agente emite
**um único** marcador no final da última requisição. Uma task real (`LBCO-1033`) evidenciou
isso: 1 mensagem de plano + 1 mensagem de implementação geraram **3 turnos e 2 marcadores** (2
turnos de continuação para a implementação, 1 marcador só). Resultado: `3 ≠ 2`, a heurística não
atribuía nada, e **100% dos créditos/tokens da sessão caíam em `unknown`** — inclusive o turno
de planejamento, que tinha correlação óbvia (1 turno, 1 marcador, mas a checagem era por
sessão inteira, não por sub-trecho).

Isso tornava o painel de telemetria da fase de Codificação (`CodingTelemetryPanel`) enganoso na
maioria das sessões reais com múltiplos agentes: `byAgent` mostrava os agentes reais
(`fiserv-plan`, `fiserv-implementation`) com todos os contadores zerados (vindos apenas dos
marcadores, sem turno correlacionado) e todo o consumo real concentrado em `unknown`.

## Decisão

### Join exato por `requestId`, com atribuição por SPAN de execução

1. **`tel_extract_markers_all`** (`lib/common.sh`) passa a varrer o transcript **linha a linha**
   (era em blob único) — sem perda de cobertura, já que o valor de texto do marcador nunca
   contém newline real (JSON escapa `\n`, então cada marcador cabe inteiro em uma linha do
   NDJSON). Ao processar cada linha, a função reconstrói incrementalmente um mapa
   `índice de request → requestId` a partir do próprio delta log (mesmo formato que
   `extract-usage.jq` já navega: `kind:0` popula do snapshot inicial, `kind:2` com
   `k=["requests"]` faz append, `kind:1` com `k=["requests", idx, "requestId"]` corrige um
   valor pontual). Quando a linha que carrega o marcador tem `k=["requests", idx, ...]`, o
   payload emitido ganha o campo opcional `requestId`. Quando o índice não resolve (ex.:
   marcador dentro de um snapshot `kind:0` completo, sem como saber de qual request do lote ele
   veio), o campo é **omitido** — nunca inventado.
2. **`aggregate.jq`** substitui a correlação por contagem por um algoritmo de **span de
   execução**, por sessão: os marcadores são resolvidos ao índice do turno com o mesmo
   `requestId`; o marcador no índice `idx_j` reivindica todo turno no intervalo
   `(idx_{j-1}, idx_j]` (com `idx_{-1} = -1`). Isso cobre, com a MESMA regra:
   - **continuação de resposta** (N turnos, 1 marcador): todos os turnos do span são atribuídos
     ao mesmo agente — corrige exatamente o caso reportado;
   - **subagentes** (1 turno, N marcadores no mesmo índice): o **último** marcador daquele
     índice (por `ordinal`) prevalece — é o agente pai, que emite seu próprio marcador por
     último ("ao final da resposta", conforme `ai-usage-telemetry.instructions.md"), mesmo que
     um subagente tenha emitido o seu antes;
   - **turno sem nenhum marcador**: permanece honestamente em `unknown` — nunca se adivinha.
3. **Fallback**: se **qualquer** marcador da sessão não tiver `requestId` resolvível (marcador
   reivindicado pelo ledger antes desta versão e ainda não enriquecido — ver item 4) ou seu
   `requestId` não corresponder a nenhum turno da sessão, a sessão inteira volta a usar a
   heurística de contagem exata da ADR-0003 (nunca uma mistura de exato + posicional dentro da
   mesma sessão — isso adicionaria uma segunda camada de suposição sobre um resultado parcial).
4. **Retroatividade sem migração de ledger**: como `tel_extract_markers_all` **re-varre o
   transcript inteiro a cada execução** (nunca incrementalmente), o `requestId` volta a ficar
   disponível a cada rodada para qualquer sessão cujo transcript ainda exista localmente.
   `aggregate.sh` passa esse NDJSON recém-extraído para `aggregate.jq` (`--slurpfile
   markerLines`), que o usa **apenas para enriquecer** (nunca para reivindicar) os marcadores já
   possuídos pelo ledger de posse (`claims.jq`), casando por `<sessionId>#<ordinal>`. O ledger
   continua sendo a única fonte de **posse** (qual branch/repo reivindicou o quê); nenhuma
   migração de `~/.1flow/telemetry/claims.json` foi necessária.
5. **Transparência no schema**: `quality.agentAttribution` (`exact` / `positional` / `none`) e
   `byAgent[].attributionSource` (`turns` / `marker-only`) tornam o método de atribuição visível
   tanto para consumidores automatizados quanto para o painel de telemetria — que passa a
   mostrar "—" (em vez de zeros) e um selo "somente marcador" para itens sem nenhum turno
   correlacionado, e um rótulo explícito "não atribuído" para o bucket `unknown`.

## Alternativas consideradas

1. **Dividir proporcionalmente os créditos entre os turnos do span, ponderando por tokens** —
   Rejeitada: introduziria uma estimativa sobre um join que já é exato (o span inteiro pertence
   genuinamente ao mesmo agente na continuação; dividir seria menos correto, não mais).
2. **Tratar cada continuação como uma invocação separada do mesmo agente** (uma entrada de
   `byAgent` por turno em vez de somada) — Rejeitada: `byAgent[].invocations` já significa
   "quantos turnos este agente gerou"; separar por turno destruiria essa semântica sem ganho.
3. **Migrar o ledger de posse para incluir `requestId` retroativamente em uma rodada única** —
   Rejeitada: exigiria reprocessar todo o histórico de `claims.json` e arriscaria corromper o
   watermark anti-retroativo (ver ADR-0002). A reextração naturalmente contínua (item 4) resolve
   o mesmo problema sem tocar no ledger.
4. **Sempre atribuir ao PRIMEIRO marcador do índice em caso de múltiplos marcadores no mesmo
   turno** — Rejeitada: inverteria a semântica correta para o caso de subagentes (o subagente
   emitiria por primeiro, o pai por último; atribuir ao primeiro creditaria o subagente, que não
   é quem o usuário percebe como "dono" da invocação).

## Consequências

### Positive

- Corrige o caso mais comum de falha de atribuição (continuação de resposta) — o bug relatado
  em `LBCO-1033` deixa de ocorrer para sessões cujo transcript local ainda existe.
- Subagentes agora são corretamente atribuídos ao agente pai, em vez de indistintamente somados
  em `unknown`.
- Retroatividade automática, sem exigir do usuário nenhuma ação manual nem recriação do ledger.
- `quality.agentAttribution`/`byAgent[].attributionSource` tornam o método de atribuição
  auditável e permitem que a UI explique — em vez de apenas exibir — resultados parciais.
- Nenhuma mudança na superfície de dados lida para privacidade: `requestId` é o mesmo
  identificador opaco que `extract-usage.jq` já persiste por turno desde a ADR-0001; a varredura
  de marcador continua restrita à mesma allowlist de campos (`agent`, `outcome`, `skills`,
  `handoff`, `risk`, `blocking`, `files`).

### Negative

- Sessões cujo transcript local já foi apagado (rotação do VS Code, limpeza manual) permanecem
  sem correção retroativa — o ledger guarda o marcador, mas sem `requestId` para enriquecê-lo.
  Documentado em `quality.knownLimitations`, não mascarado.
- Três implementações independentes da mesma navegação de delta log (shell em
  `tel_extract_markers_all`, jq em `aggregate.jq`/`claims.jq`, e o já existente `extract-usage.jq`)
  — mitigado por testes de regressão dedicados cobrindo os mesmos casos
  (`test-aggregate.sh`, cenários 11 e 22–25).
- A checagem de fallback é por sessão inteira (não por span individual): um único marcador sem
  `requestId` degrada a sessão inteira para a heurística de contagem, mesmo que os demais
  marcadores tivessem `requestId` resolvível. Decisão consciente (item 3) para nunca misturar
  métodos de atribuição dentro da mesma sessão.

## Conformidade

- **GR-SEC-03**: nenhum dado novo de conteúdo é lido ou persistido. `tel_extract_markers_all`
  continua sendo a única rotina que toca texto de resposta, e apenas para localizar o
  prefixo/sufixo literal do marcador — a mudança para varredura linha a linha não altera o que é
  lido, apenas quando o offset de linha é correlacionado a um índice de request já conhecido.
- **GR-SEC-01**: nenhum secret é lido, logado ou persistido.
- **GR-OPS-07**: sem mudança nos logs estruturados do coletor (`collector.log`).

## Referências

- [ADR-0002](0002-telemetria-sem-agent-hooks.md) — arquitetura pull sem agent hooks
- [ADR-0003](0003-schema-metricas-1flow-v2.md) — schema 2.0 e a heurística posicional original
  (seção correspondente marcada como superseded por esta ADR)
- `.github/instructions/ai-usage-telemetry.instructions.md` — allowlist e gramática do marcador
- `.github/hooks/usage-telemetry/test-aggregate.sh` — cenários 11 (subagente) e 22–25
  (continuação, idempotência, turno órfão, fallback legado)
