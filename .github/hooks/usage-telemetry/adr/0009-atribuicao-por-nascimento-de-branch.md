# ADR-0009: Nascimento Real da Branch e Veto por Branch/Repo no Ledger de Posse

## Status
Aceita — emenda [ADR-0007](0007-metricas-granulares-por-commit.md) (janela merge-base no ledger
de posse) e [ADR-0008](0008-fidelidade-marcador-e-turnos-incompletos.md) (branch=/repo= no
marcador nunca são fonte de posse).

## Contexto

Um artefato real (`feature/LBCO-1033-telemetry`, `ai-sdlc-workflow-ui`) reportou
`totals.copilotCredits = 2574.97`, quando o custo real observado no painel do GitHub Copilot para
o trabalho efetivamente feito nesta branch era de aproximadamente 4,4 créditos — uma
superatribuição de mais de 500x. Investigação revelou duas causas raiz distintas, ambas na
arquitetura introduzida pela ADR-0007:

### 1. `branchStartMs` ancorado na data do commit do merge-base, não no nascimento da branch

`aggregate.sh` calculava `BRANCH_START_MS` como o timestamp do **commit** apontado por
`git merge-base HEAD develop|main|master`. Quando a branch atual não tem nenhum commit próprio
ainda (`scope.baseCommit == scope.headCommit`, caso comum logo após `git checkout -b`), essa data
é a do **último commit de develop** — que pode ser dias ou semanas anterior ao início real do
trabalho, caso a base não receba commits com frequência. Combinado com a regra de elegibilidade
de `claims.jq` (`completedAt > watermark OR completedAt >= branchStartMs`, sem nenhum teto
superior), isso reabre **todo o histórico de chat local não reivindicado** desde aquela data —
inclusive turnos de trabalho legítimo em outras branches/tasks.

### 2. `branch=`/`repo=` do marcador eram apenas um contador, nunca um filtro

A ADR-0008 deliberadamente tornou `branch=`/`repo=` auto-declarados no marcador semântico
somente informativos (`quality.branchMarkerMismatches`), nunca fonte de posse — para evitar que
um marcador alucinado pelo próprio modelo pudesse **roubar** um turno de outra branch. Essa
garantia estava correta, mas foi lida de forma mais ampla do que o necessário: o marcador também
não conseguia **vetar** a posse de um turno que já ia ser reivindicado por outro motivo (a janela
temporal). No artefato real, `quality.branchMarkerMismatches: 21` documentava a divergência sem
qualquer efeito — os 21 marcadores continuavam contribuindo créditos/tokens para a branch errada.

### 3. Posse de marcador por sessão inteira, não por turno individual

`claims.jq` §3 considerava um marcador elegível se **qualquer** turno da mesma sessão de chat já
pertencesse à branch atual — não o turno específico correlacionado por `requestId`. Uma sessão
com um único turno nosso arrastava todos os demais marcadores daquela sessão (de outros agentes,
possivelmentedse outros turnos de outra branch). Sintoma direto no artefato real:
`sdlc.dodRuns: 13` contra `byAgent[].invocations` de `fiserv-dod` = 1.

## Decisão

### 1. `tel_branch_start_ms()` — cascata de nascimento real da branch

Nova função em `lib/common.sh`, substituindo o cálculo inline de `BRANCH_START_MS` em
`aggregate.sh`:

1. **Reflog da branch** (`git reflog show --date=unix <branch>`, entrada mais antiga ainda
   presente) — aproxima o instante do checkout/criação local da branch nesta máquina; é o sinal
   mais fiel disponível sem agent hooks.
2. **Primeiro commit exclusivo da branch** (`<merge-base>..HEAD`, mais antigo) — usado quando não
   há reflog (clone raso, `git gc`, worktree novo).
3. **Data do commit do merge-base** — fallback original da ADR-0007, mantido apenas quando os
   passos anteriores não produzem nada.
4. **Teto de lookback** (`ONEFLOW_CLAIM_MAX_LOOKBACK_H`, default 48h): a janela **nunca** recua
   além de "agora menos o teto", substituindo o resultado de qualquer passo anterior que aponte
   para uma data mais antiga. É a proteção que fecha o vetor de dados real (merge-base antigo).

O resultado (`scope.branchStartMs`/`scope.branchStartSource`) é auditável no próprio artefato —
nunca mais um `branchStartMs` silencioso.

### 2. Veto (nunca concessão) por `branch=`/`repo=` do marcador

Generaliza-se o desempate multi-root já existente (`repo=`, ADR-0008/plano de
fidelidade/rastreabilidade) para também cobrir `branch=`. Regra, em `claims.jq`:

> Um marcador com `requestId` resolvido cujo `branchSlug`/`repoName` declarado **diverge** do
> branch/repo atuais **veta** a reivindicação daquele requestId específico nesta rodada — nunca
> de outros turnos da mesma sessão.

Esta é uma assimetria deliberada, preservando integralmente a garantia da ADR-0008: um marcador
alucinado ou desatualizado consegue, no máximo, **abrir mão** de um turno que seria reivindicado
por nós — jamais **capturar** um turno que pertence a outra branch/repo pela janela temporal.
Ausência de ambos os campos opcionais no marcador não veta nada (fail-open, idêntico ao
comportamento anterior quando não há marcador correlacionável).

Contagem por rodada (`quality.vetoedTurns`/`quality.vetoedMarkers`, nunca cumulativa) torna o
efeito do veto auditável no artefato, análogo a `quality.branchMarkerMismatches`.

### 3. Posse de marcador por `requestId` individual

`claims.jq` §3 deixa de checar "algum turno da sessão pertence a nós" e passa a checar
diretamente `claimedByUs($turnsAfterThisRound[marker.requestId])` quando o marcador tem
`requestId` resolvido. O fallback por sessão inteira é mantido **apenas** para marcadores sem
`requestId` resolvido (minoria, ver ADR-0007) — documentado como limitação conhecida, já que
esses não podem ser vetados pelo mecanismo do item 2 (não há requestId para associar o veto).

## Alternativas consideradas

1. **Apenas apertar o teto de lookback, sem cascata de reflog/first-commit** — Rejeitada: um teto
   fixo sozinho é arbitrário e prejudicaria branches de vida longa (> 48h) que legitimamente
   começaram há mais tempo; a cascata usa o sinal mais fiel disponível antes de recorrer ao teto.
2. **Usar exclusivamente o reflog, sem fallback para merge-base** — Rejeitada: reflog está
   ausente em clones novos, após `git gc`, ou em worktrees criados por automação — um fallback
   fail-open é necessário para não deixar de reivindicar nada nesses ambientes.
3. **Tornar `branch=`/`repo=` fonte plena de posse (concessão, não apenas veto)** — Rejeitada
   explicitamente: violaria a garantia central da ADR-0008 (um campo auto-declarado pelo próprio
   modelo, potencialmente alucinado, não pode ganhar autoridade de atribuição positiva).
4. **Excluir mismatches em `aggregate.jq` em vez de vetar em `claims.jq`** — Rejeitada: excluir
   apenas na agregação deixaria o turno indevido permanentemente "possuído" no ledger global
   (nunca reivindicável por ninguém mais), enquanto vetar em `claims.jq` impede a posse desde a
   origem, sem afetar a elegibilidade de outras branches.

## Consequências

### Positive
- Fecha a superatribuição real observada (2574,97 → ordem de grandeza correta).
- `quality.vetoedTurns`/`vetoedMarkers` e `scope.branchStartSource` tornam auditável exatamente
  por que um turno foi ou não incluído — nunca mais um número sem explicação.
- Corrige a contaminação cruzada de `sdlc.dodRuns` vs. `byAgent[].invocations`.

### Negative
- **Breaking change semântico** (não de schema): totais recalculados após esta correção
  divergem numericamente de artefatos gerados por versões anteriores do coletor, para a mesma
  branch. Documentado em `quality.knownLimitations`, não escondido.
- Requer um passo de **reparo manual** (`repair-claims.sh`) para o ledger global já contaminado
  por execuções anteriores a esta versão — a correção de código sozinha não desfaz turnos já
  gravados no ledger antes dela.
- Marcadores sem `requestId` resolvido continuam vulneráveis ao fallback por sessão (não vetável
  por branch/repo) — limitação conhecida, de escopo estritamente menor que o problema original.

## Conformidade
- **GR-SEC-01/GR-SEC-03**: nenhum campo novo de conteúdo de usuário; `branchSlug`/`repoName` já
  eram capturados e validados por regex desde a ADR-0008.
- **GR-OPS-07**: `tel_log_degraded` inalterado; nenhum novo caminho de falha silenciosa.
- Fail-open preservado: ausência de `date`/`git reflog`/merge-base em qualquer combinação resulta
  em `branchStartMs: null, branchStartSource: "none"` — equivalente a não aplicar nenhuma janela
  adicional (apenas o watermark).

## Referências
- [ADR-0007](0007-metricas-granulares-por-commit.md) — janela merge-base original (emendada aqui)
- [ADR-0008](0008-fidelidade-marcador-e-turnos-incompletos.md) — branch=/repo= como cross-check
  (a garantia de "nunca fonte de posse" é preservada; apenas passa a também vetar)
- `.github/hooks/usage-telemetry/repair-claims.sh` — reparo do ledger já contaminado
- `.github/hooks/usage-telemetry/test-aggregate.sh` — cenários de reflog, teto de lookback, veto
  por branch, posse de marcador por requestId e reparo idempotente
