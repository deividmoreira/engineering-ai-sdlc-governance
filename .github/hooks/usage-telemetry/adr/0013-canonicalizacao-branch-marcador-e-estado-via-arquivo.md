# ADR-0013: Estado do Extrator via Arquivo (Windows) e Canonicalização Tolerante de `branch=`

## Status
Aceita — emenda [ADR-0009](0009-atribuicao-por-nascimento-de-branch.md) (veto por branch/repo no
ledger de posse, mantido sem alteração para branch realmente diferente/branch base),
[ADR-0011](../../../../docs/adr/0011-normalizacao-utf8-sem-bom-e-lf.md) (sanitização BOM/CRLF, cuja implementação em
memória se mostrou quadrática para strings grandes) e
[ADR-0012](0012-suporte-windows-e-lib-compartilhada.md) (suporte a Windows, mesmo raciocínio de
`--slurpfile` em vez de `--argjson` já aplicado ao ledger).

## Contexto

Investigação de um usuário reportando que `fiserv-plan`, em máquina Windows, nunca aparecia em
"Por Agente"/"Por Modelo" no `.1flow/metrics/<branch-slug>.json`, enquanto `fiserv-implementation`
e `fiserv-techdocs` (mesma branch, mesma máquina) apareciam normalmente. Investigação revelou duas
causas-raiz independentes:

### 1. Limite de linha de comando do Windows em `extract-usage.sh`

`extract-usage.sh` repassava o estado acumulado da sessão (`PREV_STATE`, todos os tokens/
timing/`promptTokenDetails` de cada request já processado) e as chamadas estruturais de subagente
(`SUBAGENT_STATE`) como argumento de linha de comando (`--argjson`) ao `jq`. O limite de tamanho de
linha de comando do Windows (`CreateProcess`, ~32 KB) é sensivelmente menor que o `ARG_MAX` de
Linux/macOS (tipicamente na casa de MB) — a mesma classe de problema que a ADR-0012 já havia
corrigido para o ledger de posse (`claims.json`) em `aggregate.sh`, mas que não foi replicada para
`extract-usage.sh`. `fiserv-plan` é o agente que mais lança subagentes (2-3 `Explore` em paralelo,
além de `fiserv-architect`/`fiserv-security`) e tipicamente produz as sessões mais longas — por
isso o primeiro a estourar o limite na prática, mesmo quando outros agentes da mesma sessão
funcionavam normalmente.

Agravante: o cursor da sessão (`cursors/<sessionId>.state.json`, usado para não reprocessar linhas
já vistas) era gravado **antes** de `turns/<sessionId>.json` ser materializado. Quando a montagem
do `jq` falhava por causa do limite acima, o cursor já havia avançado — a próxima execução via
`TOTAL_LINES <= PREV_LINES` e saía sem reprocessar, perdendo a sessão **permanentemente**.

### 1b. Comportamento quadrático do bash em `onef_sanitize_string`/`tel_atomic_write` para strings grandes

Corrigir apenas o `--argjson` acima não foi suficiente: ao testar com uma sessão sintética de
~2-3 MB (reproduzindo o cenário real de uma sessão grande, agora processável graças à correção
1), `extract-usage.sh` passou a travar por **minutos** (observado: >19 minutos sem completar) em
`tel_atomic_write`, especificamente dentro de `onef_sanitize_string` — a função de
`hooks/lib/platform.sh` que remove BOM/CR de uma string em memória antes de gravar (ver ADR-0011).

Investigação isolou o problema a duas operações de *parameter expansion* do bash sobre strings
grandes com muitos caracteres estruturais de JSON (aspas/chaves/colchetes densos, como em
`promptTokenDetails`): `${input#$'\xef\xbb\xbf'}` (remoção de prefixo BOM) e, mais ainda,
`${input//$'\r'/}` (substituição global de CR) — ambas com comportamento **quadrático**
observado empiricamente nesta combinação de conteúdo/tamanho, mesmo sem nenhuma ocorrência real
de BOM/CR a remover. O sintoma só se manifestava quando a string grande atravessava **dois ou
mais escopos `local` aninhados** (`tel_atomic_write` chamando `onef_sanitize_string`, cada uma
com seu próprio parâmetro `local`) — testes isolados chamando `onef_sanitize_string` diretamente
no escopo de nível superior do shell, com conteúdo equivalente ou maior, sempre foram rápidos
(< 0.3s), o que inicialmente mascarou o problema.

### 2. `branch=` do marcador emitido em formatos inconsistentes, mesmo fora do Windows

Inspeção de transcritos locais revelou que agentes e subagentes já emitiram `branch=` em formatos
distintos da mesma branch real: `feature/LBCO-1242` (barra, não convertida — descartada
silenciosamente pela validação `SLUG_LOOSE_RE`, que não aceita `/`), `LBCO-1336`/`LBCO-1422`
(apenas a chave Jira), e `none`/`dev` (emitidos por subagentes genéricos como o `Explore`, que não
seguem o protocolo de `environment-preflight`). O ledger de posse (`claims.jq`, ADR-0009) trata
qualquer `branchSlug` declarado que divirja do slug atual como motivo de **veto** do `requestId`
correlacionado — e, como o marcador de um subagente é emitido dentro do mesmo turno/`requestId` do
agente pai, um único `branch=none` de um `Explore` vetava o turno inteiro do `fiserv-plan` que o
invocou. No artefato real da branch `feature/LBCO-1452`, `quality.vetoedMarkers` chegou a 94.

Causa adicional de confusão: `fiserv-plan.agent.md` já definia uma variável de nome **idêntico**
(`branchSlug`) para o slug de **nome de arquivo** do plano (`/` → `__`, ex.:
`feature__LBCO-1432`), distinto do slug de **telemetria** (`/` → `-`, ex.: `feature-LBCO-1432`,
`tel_branch_slug()`) — a colisão de nome induzia reaproveitar o valor errado no marcador.

## Decisão

### 1. Estado do extrator trafega por arquivo (`--slurpfile`), nunca por `--argjson`

`extract-usage.sh` materializa `PREV_STATE`, `SUBAGENT_STATE` e `MODEL_LIMITS` em arquivos
temporários (`WORK_DIR`, criado via `mktemp -d` com `trap 'rm -rf "$WORK_DIR"' EXIT`, mesmo padrão
já usado em `aggregate.sh`/`repair-claims.sh`) e os lê via `--slurpfile` em vez de `--argjson`.
`extract-usage.jq` passa a receber `$prevIn` (sempre um array de um elemento) e deriva o estado
real de `$prevIn[0] // null`.

### 2. Cursor transacional — só avança após os turnos serem gravados

A gravação de `cursors/<sessionId>.state.json` foi movida para **depois** de
`turns/<sessionId>.json` ser escrito com sucesso. Se a montagem falhar por qualquer motivo, o
cursor permanece no valor anterior e a próxima execução reprocessa as mesmas linhas — nenhuma
perda silenciosa e permanente.

### 3. Recuperação de cursor órfão

Se `cursors/<sessionId>.state.json` existe mas `turns/<sessionId>.json` não existe (efeito
residual de uma execução anterior a esta correção, ou remoção manual do arquivo de turnos), a
sessão é tratada como nunca processada (`PREV_LINES=0`, estado vazio) e reprocessada
integralmente — a existência do cursor nunca é, por si só, motivo para confiar que os turnos já
foram persistidos.

### 3b. `tel_atomic_write`/`tel_read_json_file` sanitizam sempre via arquivo/pipe, nunca em memória

`tel_atomic_write` deixou de chamar `onef_sanitize_string` sobre a string `$content` em memória.
Em vez disso, grava o conteúdo bruto no arquivo temporário (`printf '%s' "$content" > "$tmp"` —
sempre O(n), sem *parameter expansion* de padrão) e só então sanitiza o **arquivo** via
`onef_strip_bom_cr` (já existente, implementado inteiramente com `tail`/`tr` externos, nunca com
*parameter expansion* do bash). `tel_read_json_file` foi reescrita no mesmo espírito: lê o arquivo
direto para stdout via `tail -c +4 | tr -d '\r'` (com BOM) ou `tr -d '\r' < arquivo` (sem BOM),
nunca materializando o conteúdo em uma variável bash antes de sanitizar. `onef_sanitize_string`
em si também foi corrigida (limiar de 50000 caracteres: abaixo disso mantém a expansão de
parâmetro, que é instantânea para strings pequenas; acima, usa `tr -d '\r'` via subprocesso) para
os poucos chamadores restantes que seguem operando sobre strings pequenas em memória (ex.:
`tel_framework_version`, assinatura do cache de varredura em `aggregate.sh`).

### 4. Canonicalização de `branch=` no parser (`lib/common.sh`, `sanitize()`)

Antes de validar `branchSlug` contra `SLUG_LOOSE_RE`, o valor bruto de `branch=` é normalizado
pela mesma regra de `tel_branch_slug()`: remove prefixo `refs/heads/`, substitui `/` e demais
caracteres fora de `[A-Za-z0-9._-]` por `-`, remove `..`. Em seguida, valores reconhecidos como
**sentinela** (sem significado de branch real) são tratados como ausentes — nunca como uma branch
divergente: `none`, `null`, `unknown`, `undefined`, `na`/`n-a` (forma de `n/a` após a
normalização), `head` (detached sem branch resolvida) e `detached-<hex>`, comparação
case-insensitive.

### 5. `branchMatches($declared; $currentBranchSlug; $jiraKey)` — comparação tolerante para veto

Nova função, definida de forma idêntica em `claims.jq`, `aggregate.jq` e `repair-claims.jq` (não
unificada via `jq -L`/módulo — risco de resolução de caminho frágil no Git Bash/MSYS do Windows;
coberta por teste de paridade). Dois valores de branch são considerados equivalentes se:

- São iguais ignorando maiúsculas/minúsculas e tratando `__` como equivalente a `-` (cobre o slug
  de nome de arquivo do `fiserv-plan`/`fiserv-dod`); ou
- O valor declarado é exatamente a chave Jira da branch atual (`tel_jira_key`).

Branch **realmente** diferente — incluindo a branch base (`main`/`develop`/`master`) — continua
divergindo e vetando a reivindicação do turno; esta função **apenas amplia a igualdade** entre
formas equivalentes da mesma branch, nunca afrouxa o veto entre branches distintas (decisão
confirmada com o usuário: um turno feito em `main`/`develop` antes do `git checkout -b` continua
pertencendo à base, não à branch nova).

### 6. Veto decidido pelo último marcador do `requestId` (agente pai)

Quando mais de um marcador semântico correlaciona ao mesmo `requestId` (agente pai + subagentes
embutidos no mesmo turno), `claims.jq`/`repair-claims.jq` agrupam os marcadores por `requestId` e
consideram **apenas o de maior `ordinal`** — por contrato (`ai-usage-telemetry.instructions.md`),
o agente pai emite o próprio marcador por último, fechando o turno. Um subagente que não segue o
protocolo de branch (ex.: `Explore` emitindo `branch=none`/`dev`) deixa de vetar o turno inteiro do
agente pai. `aggregate.jq` (cross-check `quality.branchMarkerMismatches`) aplica a mesma regra de
agrupamento para manter o sinal de qualidade consistente com o que o ledger efetivamente vetou.

### 7. Renomeação de `branchSlug` → `planFileSlug` em `fiserv-plan.agent.md`

A variável de nome de arquivo do plano (`/` → `__`) foi renomeada para `planFileSlug`, eliminando a
colisão de nome com o `branchSlug` de telemetria (`/` → `-`). `fiserv-plan.agent.md` e
`fiserv-dod.agent.md` passam a explicitar, na própria seção de telemetria, que `branch=` do
marcador usa sempre a regra de telemetria — nunca o slug de nome de arquivo.

### 8. Bump de versão do coletor

`VERSION` avança de `usage-telemetry@v12` para `usage-telemetry@v13`, invalidando o
`scan-cache` por sessão (ver ADR do cache de varredura, cenário 61) e forçando reparse dos
marcadores já coletados com a nova canonicalização na próxima rodada.

## Alternativas consideradas

- **Não vetar turnos de `main`/`develop`**: rejeitada — decisão confirmada com o usuário de manter
  a proteção original da ADR-0009 (um turno feito antes do checkout pertence à base, não à branch
  nova).
- **Permitir que qualquer marcador correlacionado vete** (comportamento anterior): rejeitada — é
  exatamente a causa do veto indevido por subagentes genéricos.
- **Unificar `branchMatches` em um módulo `jq -L` compartilhado**: rejeitada — risco de resolução
  de caminho de módulo no Git Bash/MSYS (mesma classe de problema que motivou a ADR-0012);
  preferida a duplicação com teste de paridade.
- **Reprocessar automaticamente turnos já vetados/perdidos em branches antigas**: fora de escopo —
  o ledger é aditivo por design (nunca "desveta" retroativamente); `repair-claims.sh` já existe
  para esse reparo manual e documentado.

## Consequências

- Sessões grandes (muitos subagentes, muitos turnos) deixam de ser perdidas no Windows — e o
  mesmo cenário sintético (payload de ~3 MB) também expõe ambos os defeitos (ARG_MAX e o
  comportamento quadrático do bash) em macOS/Linux, permitindo cobertura de teste sem depender de
  uma máquina Windows real. Uma sessão de ~3 MB (300+ turnos) passa a ser processada em segundos
  em vez de travar indefinidamente.
- `branch=` em formatos antes descartados ou que vetavam incorretamente (`feature/X`,
  `feature__X`, `LBCO-X`, `FEATURE-lbco-x`) passa a ser aceito/tolerado; branch efetivamente
  diferente continua vetando.
- **Limitação conhecida, deliberadamente fora de escopo**: turnos já vetados ou perdidos
  permanentemente em versões anteriores a esta correção não são automaticamente "desvetados" —
  o ledger de posse é aditivo por design. Use `repair-claims.sh` (modo dry-run por padrão) para
  reavaliar e tombstonar retroativamente entradas contaminadas, se necessário.
- Custo de performance: 2-3 escritas de arquivo temporário adicionais por sessão com linhas novas
  em `extract-usage.sh` — não altera a complexidade algorítmica nem o número de processos `jq`
  lançados.

## Referências

- `.github/hooks/usage-telemetry/extract-usage.sh` / `extract-usage.jq` — estado via arquivo,
  cursor transacional, recuperação de cursor órfão
- `.github/hooks/usage-telemetry/lib/common.sh` — `sanitize()`, `canonicalize_branch()`,
  `tel_atomic_write()`, `tel_read_json_file()` (sanitização sempre via arquivo/pipe)
- `.github/hooks/lib/platform.sh` — `onef_sanitize_string()` (limiar de tamanho, caminho via
  `tr` para strings grandes), `onef_strip_bom_cr()` (sanitização de arquivo, reaproveitada por
  `tel_atomic_write`)
- `.github/hooks/usage-telemetry/claims.jq` / `aggregate.jq` / `repair-claims.jq` —
  `branchMatches()`, veto pelo último marcador por `requestId`
- `.github/instructions/ai-usage-telemetry.instructions.md` — formato único e obrigatório de
  `branch=`
- `.github/skills/environment-preflight/SKILL.md` — passo de slug de telemetria
- `.github/agents/fiserv-plan.agent.md` / `fiserv-dod.agent.md` — distinção entre slug de nome de
  arquivo e slug de telemetria
