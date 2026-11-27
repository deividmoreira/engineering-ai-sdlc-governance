# Plano: Corrigir coleta de telemetria no Windows e canonicalizar branch do marcador

> No Windows, sessões com muitos turnos/subagentes (típicas do `fiserv-plan`) perdem todos os turnos porque `extract-usage.sh` passa estado sem teto via `--argjson` (limite ~32 KB do CreateProcess) e avança o cursor antes de materializar os turnos. Em todos os SOs, o campo `branch=` do marcador `[1flow-usage]` é emitido em formatos inconsistentes (`feature/X`, `LBCO-X`, `none`, `dev`) e marcadores de subagentes vetam o turno do agente pai. A correção move dados para arquivo (`--slurpfile`), torna o cursor transacional, canonicaliza/compara a branch de forma tolerante e faz o veto ser decidido só pelo último marcador do `requestId`.

**Branch**: `feature/LBCO-1452` | **Data**: 2026-11-26 | **Framework**: `v2.0.16` | **Requisito/Spec**: análise de causa-raiz na conversa (métricas do `fiserv-plan` ausentes em "Por Agente"/"Por Modelo" no Windows)
**Classificação de Risco**: 🟡 Médio
**ADR necessário**: Sim — `.github/hooks/usage-telemetry/adr/0013-canonicalizacao-branch-marcador-e-estado-via-arquivo.md` (emenda ADR-0009 e ADR-0012)
**Task Context**: Jira ao vivo `LBCO-1452` ("[Framework] Diminuir o tempo de preparação de commit que cresce com o uso", status Development Complete, sem descrição) — sem arquivo de contexto local
**Arquivo do plano**: `docs/plans/feature__LBCO-1452_correcao-coleta-telemetria-windows-e-branch-marcador-plan_v1.md` (repo onefiserv-flow-framework)

---

## Contexto Técnico

| Aspecto | Situação / decisão | Evidência ou pendência |
|---------|-------------------|-----------------------|
| Linguagem e versão | Bash (3.2+/Git Bash), jq, Python 3 embutido em heredoc | `.github/hooks/usage-telemetry/*.sh`, `lib/common.sh` |
| Dependências principais | jq, python3/python/py -3 (via `onef_python`), git — nenhuma nova | `lib/common.sh`, `hooks/lib/platform.sh` |
| Persistência | `~/.1flow/telemetry/{cursors,turns,scan-cache,claims.json}` e `.1flow/metrics/<slug>.json` | `extract-usage.sh` L94-L253, `aggregate.sh` |
| Testes e ferramentas | `bash .github/hooks/usage-telemetry/test-aggregate.sh` (65 cenários, sandbox com HOME falso) | `test-aggregate.sh`, README L240 |
| Plataforma e tipo de projeto | Git pre-commit hook distribuído pelo CLI `onefiserv-ai-flow` (diretório inteiro `hooks/usage-telemetry` no manifest) | `app/manifest/assets-manifest.json` L52 |
| Metas de performance | Não regredir o tempo do pre-commit otimizado na LBCO-1452 (cenários 55-63); escrita extra de 2-3 arquivos temporários por sessão alterada | `tel_log_timing` em `collector.log` |
| Restrições | Fail-open (nunca bloquear commit); privacidade (só allowlist do marcador); compatibilidade Windows/macOS/Linux | ADR-0005, ADR-0012, instructions de telemetria |
| Escala e escopo | Apenas coletor de telemetria + instruções de agentes; sem mudança de schema de métricas | — |

### Causa-raiz observada

1. **Windows — limite de linha de comando**: `extract-usage.sh` L138 (`--argjson prev "$PREV_STATE"`) e L201-L202 (`--argjson limits`, `--argjson structuralSubagentCalls "$SUBAGENT_STATE"`) passam estado que cresce com a sessão. No Windows o `jq.exe` nativo recebe no máximo ~32 KB de linha de comando; `aggregate.sh` L371-L378 já corrigiu isso para o ledger (ADR-0012), mas `extract-usage.sh` não.
2. **Perda permanente**: o cursor é gravado em L147-L148 **antes** de montar `turns/<sessionId>.json` (L200-L253). Se a montagem falhar, o early-exit de L110-L113 nunca mais reprocessa a sessão.
3. **Branch do marcador inconsistente (todos os SOs)** — evidência nos transcripts locais desta máquina: `branch=feature/LBCO-1242` (descartado silenciosamente pelo regex), `branch=LBCO-1336`/`LBCO-1422` (só chave Jira → veto), `branch=none`/`dev` (emitidos por subagentes `explore` → veto), além de `vetoedMarkers=94` em `.1flow/metrics/feature-LBCO-1452.json`.
4. **Veto pelo subagente**: `claims.jq` L140-L151 veta o `requestId` se **qualquer** marcador correlacionado divergir. Subagentes (Explore) embutem o marcador no request do pai, então `branch=none` de um Explore veta o turno inteiro do `fiserv-plan`.
5. **Colisão de nome**: `fiserv-plan.agent.md` L149 define `branchSlug` com `/`→`__` (para nome de arquivo); o mesmo nome do campo de telemetria (`branchSlug`, `/`→`-`) induz o modelo a reutilizar o valor errado.

## Verificação de Governança

| Gate / padrão aplicável | Evidência antes do design | Resultado após o design | Ação necessária |
|------------------------|---------------------------|-------------------------|-----------------|
| GR-SEC-01 (sem secrets) | Coletor não manipula secrets | Conforme | — |
| GR-SEC-03 (sem PII/PCI em logs) | `collector.log` só registra motivos genéricos | Conforme — novos logs não incluem caminho de arquivo nem valor de branch declarado | Fase 1/2: mensagens de log sem dados de usuário |
| Privacidade do marcador (allowlist) | Parser descarta rótulos desconhecidos | Conforme — canonicalização não adiciona campos | Fase 2 |
| GR-OPS-07 (logging estruturado) | `tel_log_degraded` com `event.category=telemetry` | Conforme | Reusar `tel_log_degraded` |
| GR-OPS-01 (OpenAPI) | Sem endpoint | N/A — sem API | — |
| GR-OPS-03 (resiliência externa) | Sem integração externa | N/A | — |
| Fail-open (ADR-0005/0012) | Toda falha do coletor sai com exit 0 | Conforme — cursor transacional mantém fail-open | Fase 1 |
| Encoding UTF-8 sem BOM/LF (ADR-0011) | `tel_atomic_write` | Conforme | Arquivos temporários via `printf '%s'` |

## Arquitetura da Solução

**Mudança arquitetural**: Não — sem novos componentes, fronteiras ou persistência; muda o transporte interno de dados (argv → arquivo) e uma regra de comparação/veto já existente.
**Arquitetura atual**: `aggregate.sh` → `extract-usage.sh` (por sessão: cursor → `extract-usage.jq` → `turns/<id>.json`) + `tel_extract_markers_all` (Python, marcadores) → `claims.jq` (ledger de posse + veto por branch/repo) → `aggregate.jq` (métricas, `branchMarkerMismatches`). `repair-claims.sh/.jq` reaplica o veto retroativamente.
**Arquitetura proposta**: mesmos componentes; (a) `extract-usage.sh` materializa estado em arquivos temporários lidos por `--slurpfile`; (b) cursor só avança após `turns/<id>.json` gravado; (c) o parser Python normaliza `branch=` para a forma `tel_branch_slug()` e descarta sentinelas; (d) `claims.jq`, `aggregate.jq` e `repair-claims.jq` usam a mesma função `branchMatches` e decidem o veto pelo último marcador (maior `ordinal`) do `requestId`.

| Componente / módulo | Responsabilidade | Alteração planejada | Interfaces / dependências |
|---------------------|------------------|---------------------|---------------------------|
| `.github/hooks/usage-telemetry/extract-usage.sh` | Extração incremental por sessão | alterado — estado via arquivo, cursor transacional, recuperação | `extract-usage.jq`, `turns/`, `cursors/` |
| `.github/hooks/usage-telemetry/extract-usage.jq` | Fold do transcript | alterado — lê estado anterior de `$prevIn[0]` | `--slurpfile prevIn` |
| `.github/hooks/usage-telemetry/lib/common.sh` (`sanitize()` Python) | Parser do marcador | alterado — canonicalização de `branch=` e sentinelas | `tel_extract_markers_all`, scan-cache |
| `.github/hooks/usage-telemetry/claims.jq` | Ledger de posse + veto | alterado — `branchMatches` + veto pelo último marcador | `aggregate.sh` (`--arg jiraKey`) |
| `.github/hooks/usage-telemetry/aggregate.jq` | Métricas / cross-check | alterado — `branchMarkerMismatches` usa `branchMatches` | `aggregate.sh` |
| `.github/hooks/usage-telemetry/repair-claims.{sh,jq}` | Reparo manual | alterado — mesma regra de comparação/veto | `--arg jiraKey` |
| `.github/hooks/usage-telemetry/VERSION` | Versão do coletor | alterado — `v12` → `v13` (invalida scan-cache, Cenário 61) | `TEL_COLLECTOR_VERSION` |
| Instruções/agentes | Contrato do marcador | alterado — regra única de `branch=` | `ai-usage-telemetry.instructions.md`, `environment-preflight`, `fiserv-plan`, `fiserv-dod` |

**Fluxos e contratos**: o formato do marcador e o schema de métricas **não mudam**. `branchSlug` persistido passa a estar sempre na forma canônica de `tel_branch_slug()`; valores antes descartados (`feature/X`) passam a ser aceitos após normalização; sentinelas (`none`, `null`, `unknown`, `undefined`, `na`, `n-a`, `-`, `HEAD`, `detached-*`) passam a ser tratadas como ausentes.
**Regra `branchMatches(declarado, atual)`** (comparação apenas para veto/cross-check): verdadeiro se (i) iguais ignorando maiúsculas/minúsculas e tratando `__` ≡ `-`, ou (ii) o declarado é exatamente a chave Jira da branch atual (`tel_jira_key`). Branch base (`main`/`develop`/`master`) **continua vetando** (decisão do usuário — ADR-0009 mantida).
**Regra de veto**: por `requestId`, considera somente o marcador de maior `ordinal` (agente pai, conforme span da ADR-0007). Se ele não declara branch/repo (ou declara sentinela), não há veto, mesmo que um subagente tenha declarado outro valor.
**Aspectos transversais**: privacidade inalterada (nenhum campo novo; arquivos temporários em `WORK_DIR`/`mktemp`, removidos ao final); performance: +2-3 escritas de arquivo temporário por sessão com linhas novas.
**Compatibilidade e transição**: bump de `VERSION` invalida o scan-cache e força reparse dos marcadores com a nova canonicalização. Sessões cujo cursor avançou sem `turns/<id>.json` (perda no Windows) são detectadas e reprocessadas do zero. Turnos já vetados no ledger não são "desvetados" automaticamente (ledger aditivo) — documentar uso de `repair-claims.sh` e a limitação. Rollback: reverter o commit; cursores/turns continuam compatíveis (mesmo formato).
**Decisões e alternativas**: (1) `--slurpfile` em vez de `--rawfile`/stdin — padrão já adotado em `aggregate.sh`/`claims.jq`; (2) canonicalizar no parser (fonte única, cache por sessão independe de branch) + `branchMatches` duplicada nos 3 `.jq` com teste de paridade, em vez de `include` via `jq -L` (risco de caminho MSYS no Windows); (3) rejeitada: remover o veto por branch (perderia a proteção da ADR-0009); (4) rejeitada: não-veto para branch base (usuário optou por manter ADR-0009).

### Diagrama de Arquitetura

N/A — sem mudança arquitetural (mesmos componentes e fluxo; mudam transporte interno e regra de comparação).

## Estrutura do Projeto

```text
onefiserv-flow-framework/
├── .github/
│   ├── hooks/usage-telemetry/
│   │   ├── extract-usage.sh          # alterado — estado via arquivo, cursor após turns, recuperação
│   │   ├── extract-usage.jq          # alterado — $prevIn[0]
│   │   ├── claims.jq                 # alterado — branchMatches + veto pelo último marcador
│   │   ├── aggregate.jq              # alterado — branchMarkerMismatches com branchMatches
│   │   ├── aggregate.sh              # alterado — repassa --arg jiraKey a claims.jq
│   │   ├── repair-claims.jq          # alterado — mesma regra de veto
│   │   ├── repair-claims.sh          # alterado — repassa --arg jiraKey
│   │   ├── lib/common.sh             # alterado — sanitize(): canonicalização de branch
│   │   ├── VERSION                   # alterado — usage-telemetry@v13
│   │   ├── README.md                 # alterado — troubleshooting Windows + regra de branch
│   │   ├── test-aggregate.sh         # alterado — cenários 66-71
│   │   └── adr/0013-canonicalizacao-branch-marcador-e-estado-via-arquivo.md  # novo
│   ├── instructions/ai-usage-telemetry.instructions.md   # alterado — regra única de branch=
│   ├── skills/environment-preflight/SKILL.md             # alterado — passo de slug de telemetria
│   └── agents/
│       ├── fiserv-plan.agent.md      # alterado — branchSlug → planFileSlug; nota no marcador
│       └── fiserv-dod.agent.md       # alterado — nota: branch_slug (arquivo) ≠ branch= (marcador)
└── CHANGELOG.md                      # alterado — entrada da correção
```

**Decisão de estrutura**: correções localizadas nos arquivos que já detêm cada responsabilidade; nenhum arquivo novo além da ADR (diretório `hooks/usage-telemetry` já distribuído integralmente pelo manifest).
**Artefatos do plano**: `/memories/session/plan.md` (sessão) e este arquivo versionado.

## Controle de Complexidade

| Complexidade / desvio | Por que é necessário | Alternativa mais simples rejeitada e motivo | ADR / aprovação necessária |
|----------------------|----------------------|--------------------------------------------|----------------------------|
| `branchMatches` duplicada em 3 arquivos `.jq` | `claims.jq`, `aggregate.jq` e `repair-claims.jq` rodam isoladamente | `include` via `jq -L` — caminho de módulo frágil no Git Bash/MSYS | ADR-0013 + cenário de paridade |

## Fases de Implementação

### Fase 1 — Estado do extrator via arquivo e cursor transacional (Windows)

**Objetivo e critérios de aceite atendidos**: CA-1 (turnos de sessões grandes materializados no Windows), CA-2 (nenhuma perda permanente por falha de montagem).
**Pré-requisitos**: nenhum.

1. Em `extract-usage.sh`, gravar `PREV_STATE` em arquivo temporário e trocar `--argjson prev` (L138) por `--slurpfile prevIn`; em `extract-usage.jq`, derivar `$prev` de `($prevIn[0] // null)` — atenção: `--slurpfile` sempre embrulha em array.
2. Gravar `SUBAGENT_STATE` e `MODEL_LIMITS` em arquivos temporários e trocar `--argjson structuralSubagentCalls`/`--argjson limits` (L201-L202) por `--slurpfile`, ajustando o programa jq inline para `[0]` (*depende do passo 1 apenas pelo padrão*).
3. Mover a gravação do cursor (L147-L148) para **depois** de `tel_atomic_write "$TURNS_FILE"` bem-sucedido; se a montagem falhar, não avançar o cursor e registrar `tel_log_degraded` sem caminho/conteúdo.
4. Recuperação: se `CURSOR_FILE` existe mas `TURNS_FILE` não existe, tratar como `PREV_LINES=0`/`PREV_STATE=null` (reprocessa a sessão inteira) e registrar o evento por contagem no `collector.log`.
5. Garantir limpeza dos temporários em todos os caminhos de saída (padrão `rm -f` já usado em L139).

**Arquivos a modificar**
- `.github/hooks/usage-telemetry/extract-usage.sh` — passos 1-5
- `.github/hooks/usage-telemetry/extract-usage.jq` — leitura de `$prevIn[0]`

**Verificação**
- Cenário 66: sessão sintética com `PREV_STATE` e `SUBAGENT_STATE` > 1,2 MB (excede `ARG_MAX` também em macOS/Linux, reproduzindo o defeito fora do Windows) → `turns/<id>.json` contém todos os turnos e `collector.log` sem `extract-usage.jq falhou`.
- Cenário 67: forçar falha na montagem de turns → cursor não avança; restaurar e rodar de novo → turnos recuperados. Cursor existente sem `turns/<id>.json` → sessão reprocessada.
- Regressão: cenários 55-63 (performance/scan-cache LBCO-1452) continuam passando.

---

### Fase 2 — Canonicalização de `branch=` e veto pelo marcador do agente pai

**Objetivo e critérios de aceite atendidos**: CA-3 (variações de formato da mesma branch não vetam), CA-4 (subagente não veta turno do pai), CA-5 (branch realmente diferente, inclusive base, continua vetando).
**Pré-requisitos**: nenhum (*paralelo com Fase 1*).

1. Em `lib/common.sh`, função Python `sanitize()` (bloco `branch = raw.get('branch', '')`): remover prefixo `refs/heads/`, aplicar a mesma regra de `tel_branch_slug()` (`/`→`-`, remover `..`, caracteres fora de `[A-Za-z0-9._-]`→`-`) **antes** de validar com `SLUG_LOOSE_RE`; descartar sentinelas (`none`, `null`, `unknown`, `undefined`, `na`, `n-a`, `-`, `HEAD`, `detached-*`, comparação case-insensitive).
2. Definir `branchMatches($declared)` (case-insensitive, `__`≡`-`, ou igual a `$jiraKey` quando não vazio) em `claims.jq`, `aggregate.jq` (seção 7c, L713-L724) e `repair-claims.jq` (L100-L110), com comentário apontando para a ADR-0013 e para as outras duas cópias.
3. Em `claims.jq` (seção 2b, L140-L151): construir `$vetoedRequestIds` agrupando marcadores por `requestId` e usando somente o de maior `ordinal`; vetar apenas se esse marcador declarar `branchSlug`/`repoName` que não casam (`branchMatches` / igualdade de repo).
4. Aplicar a mesma regra "último marcador decide" em `repair-claims.jq` (`$markerDeclByRequestId`, L77-L80) de forma explícita (ordenar por `ordinal` antes de `from_entries`).
5. Repassar `--arg jiraKey "$JIRA_KEY"` de `aggregate.sh` para `claims.jq` (L391-L399) e `aggregate.jq` (L550-L575), e de `repair-claims.sh` para `repair-claims.jq` (calculando via `tel_jira_key`).
6. Bump de `.github/hooks/usage-telemetry/VERSION` para `usage-telemetry@v13` para invalidar o scan-cache e reparsear marcadores.

**Arquivos a modificar**
- `.github/hooks/usage-telemetry/lib/common.sh` — `sanitize()`
- `.github/hooks/usage-telemetry/claims.jq` — `branchMatches`, veto pelo último marcador
- `.github/hooks/usage-telemetry/aggregate.jq` — `branchMarkerMismatches`
- `.github/hooks/usage-telemetry/aggregate.sh` — `--arg jiraKey`
- `.github/hooks/usage-telemetry/repair-claims.jq` / `repair-claims.sh` — mesma regra
- `.github/hooks/usage-telemetry/VERSION`

**Verificação**
- Cenário 68 (tabela): na branch `feature/LBCO-9001`, marcadores com `branch=` `feature/LBCO-9001`, `feature__LBCO-9001`, `FEATURE-lbco-9001`, `LBCO-9001`, `refs/heads/feature/LBCO-9001` → turno reivindicado, `vetoedTurns=0`, `branchMarkerMismatches=0`; `none`, `unknown`, `detached-abc1234`, `HEAD` → reivindicado (sentinela); `feature-LBCO-9002`, `main`, `LBCO-9002` → vetado.
- Cenário 69: mesmo `requestId` com marcador `agent=explore branch=dev` seguido de `agent=fiserv-plan branch=feature-LBCO-9001` → reivindicado e atribuído a `fiserv-plan`; ordem inversa de declaração (pai diverge) → vetado.
- Cenário 70: paridade — as três cópias de `branchMatches` produzem o mesmo resultado para a tabela do cenário 68 (executar cada `.jq` com `-n` e a mesma entrada).
- Regressão: cenário de veto existente (L1089-L1103), cenário 64 (`version=`) e cenário 61 (invalidação por versão) passam.

---

### Fase 3 — Padronização do `branch=` nos agentes e instruções

**Objetivo e critérios de aceite atendidos**: CA-6 (agentes emitem um único formato documentado; subagentes não-`fiserv-*` não emitem marcador).
**Pré-requisitos**: nenhum (*paralelo com Fases 1-2*).

1. `.github/instructions/ai-usage-telemetry.instructions.md`: na linha da tabela `branch` e em "Regras invioláveis", explicitar a derivação (`/`→`-`, ex.: `feature/LBCO-1033` → `feature-LBCO-1033`), proibir `__`, chave Jira isolada e sentinelas (`none`, `n/a`, `unknown`, `main` por suposição) — se não resolvida, omitir o rótulo; declarar que apenas agentes `fiserv-*` emitem o marcador (Explore e modos nativos não emitem); mencionar a tolerância do coletor (Fase 2) como defesa, não como contrato.
2. `.github/skills/environment-preflight/SKILL.md`: na seção A, novo passo "slug de telemetria" aplicado apenas ao `branch=` do marcador, referenciando a tabela de slugs existente (L84-L90); deixar claro que a linha `Branch:` (seção B) segue com o nome original.
3. `.github/agents/fiserv-plan.agent.md`: renomear o `branchSlug` de nome de arquivo (L40, L149-L152, L182, L251) para `planFileSlug`; na seção "Telemetria de Uso 1Flow" (L393-L395) acrescentar uma frase: `branch=` usa a regra de telemetria (`/`→`-`), nunca o `planFileSlug`.
4. `.github/agents/fiserv-dod.agent.md`: na seção de telemetria, mesma frase distinguindo `branch_slug` (relatório, `__`) de `branch=` (marcador, `-`). Sem alteração de frontmatter (`tools:`/`model:`), respeitando `agent-model-policy` e `agent-tools-policy`.

**Arquivos a modificar**
- `.github/instructions/ai-usage-telemetry.instructions.md`
- `.github/skills/environment-preflight/SKILL.md`
- `.github/agents/fiserv-plan.agent.md`
- `.github/agents/fiserv-dod.agent.md`

**Verificação**
- `grep -n "branchSlug" .github/agents/fiserv-plan.agent.md` → nenhuma ocorrência referente ao nome de arquivo.
- Validação de frontmatter/skills existente: `bash scripts/validate-skills.sh` e testes do CLI `cd app && npx vitest run tests/frontmatterValidation.test.ts`.
- Teste manual: executar `fiserv-plan` em sessão nova com Explore e conferir o marcador final `branch=feature-LBCO-1452`.

---

### Fase 4 — Documentação, ADR e testes consolidados

**Objetivo e critérios de aceite atendidos**: CA-7 (decisão rastreável e suíte verde).
**Pré-requisitos**: Fases 1-3.

1. Criar `.github/hooks/usage-telemetry/adr/0013-canonicalizacao-branch-marcador-e-estado-via-arquivo.md` (contexto com a evidência acima, decisão, alternativas rejeitadas, consequências — incluindo a limitação de turnos já vetados no ledger e o uso de `repair-claims.sh`).
2. `README.md` do coletor: seção de troubleshooting Windows (`collector.log`: `extract-usage.jq falhou`, `nao foi possivel montar turns`) e regra de canonicalização de `branch=`; atualizar índice de ADRs (L3).
3. Cenário 71 (guarda estática): `extract-usage.sh` não contém `--argjson` para `prev`, `structuralSubagentCalls` nem `limits`.
4. `CHANGELOG.md`: entrada de correção.

**Arquivos a modificar**
- `.github/hooks/usage-telemetry/adr/0013-...md` (novo)
- `.github/hooks/usage-telemetry/README.md`
- `.github/hooks/usage-telemetry/test-aggregate.sh` (cenários 66-71)
- `CHANGELOG.md`

**Verificação**
- `bash .github/hooks/usage-telemetry/test-aggregate.sh` → exit 0, todos os cenários (1-71) ✅.
- `bash .github/hooks/usage-telemetry/test-install.sh` → exit 0.
- Validação em máquina Windows (Git Bash): commit numa branch com sessão `fiserv-plan` com subagentes → `fiserv-plan` presente em `byAgent[]` e seu modelo em `byModel[]`; `collector.log` sem falhas de extração.

---

### Fase Final — Validação DoD ⚠️ OBRIGATÓRIA

1. Concluídas todas as fases acima, invocar **obrigatoriamente**:
   ```
   @fiserv-dod Valide o DoD desta tarefa: Corrigir coleta de telemetria no Windows e canonicalizar branch do marcador
   ```
   Ou usar o botão **✅ Validate DoD** no agente `fiserv-plan`.
2. Aguardar decisão **APROVADO ✅** — sem aprovação, a tarefa não está concluída
3. Se **BLOQUEADO ❌**: corrigir os itens apontados e re-invocar `@fiserv-dod`

---

## Rastreabilidade e Estratégia de Testes

| Requisito / critério de aceite | Fase / arquivos | Nível e cenário de teste | Comando / evidência esperada |
|-------------------------------|----------------|-------------------------|-----------------------------|
| CA-1 Sessões grandes materializadas (Windows) | F1 / `extract-usage.sh`, `.jq` | Integração — Cenário 66 (> 1,2 MB) | `test-aggregate.sh` ✅ 66; validação manual Windows |
| CA-2 Sem perda permanente por falha | F1 / `extract-usage.sh` | Integração — Cenário 67 | cursor não avança; reprocessa ao recuperar |
| CA-3 Formatos equivalentes não vetam | F2 / `common.sh`, `claims.jq`, `aggregate.jq` | Integração — Cenário 68 | `vetoedTurns=0`, `branchMarkerMismatches=0` |
| CA-4 Subagente não veta o pai | F2 / `claims.jq`, `repair-claims.jq` | Integração — Cenário 69 | turno reivindicado e atribuído a `fiserv-plan` |
| CA-5 Branch diferente/base continua vetando | F2 | Integração — Cenário 68 (casos negativos) + cenário existente L1089 | vetado |
| CA-6 Formato único documentado | F3 / instruções e agentes | Revisão + validação de frontmatter | `validate-skills.sh`, vitest frontmatter ✅ |
| CA-7 Paridade e guarda | F2/F4 | Cenários 70 e 71 | ✅ |
| Não regressão de performance (LBCO-1452) | F1 | Cenários 55-63 | ✅ |

---

## Definition of Done (DoD)

| # | Critério | Aplicável? | Como verificar |
|---|----------|------------|----------------|
| 1 | Cobertura ≥ 90% | ✅ (suíte bash) | `test-aggregate.sh` cobre todos os caminhos alterados (cenários 66-71) |
| 2 | Segurança | ✅ sempre | `@fiserv-security` — GR-SEC-01..07, privacidade da allowlist |
| 3 | Resiliência | N/A | Sem integração externa; fail-open preservado |
| 4 | OpenAPI | N/A | Sem endpoint |
| 5 | Code Review | ✅ sempre | `@fiserv-reviewer` — zero [BLOCKING] |
| 6 | TechDocs | ✅ sempre | `@fiserv-techdocs` — README do coletor + ADR-0013 |

> ⚠️ **Gate obrigatório**: ao concluir todas as fases, execute a **Fase Final — Validação DoD** acima ou use o botão **✅ Validate DoD**.
> A tarefa **NÃO está concluída** sem aprovação **APROVADO ✅** do `fiserv-dod`.

---

## TechDocs

**Feature slug**: `usage-telemetry-branch-e-windows`
**O que documentar**:
- Por que estado do extrator trafega por arquivo (limite de linha de comando do Windows)
- Regra canônica de `branch=` e a tolerância do coletor (`branchMatches`, sentinelas)
- Regra "último marcador do `requestId` decide o veto"
- Troubleshooting via `~/.1flow/telemetry/collector.log` e uso de `repair-claims.sh`

**Arquivo principal**: `.github/hooks/usage-telemetry/README.md` (documentação canônica do coletor)
**Atualizar também**: índice de ADRs no README

---

## Riscos e Guardrails

| Item | Detalhe |
|------|---------|
| Guardrails aplicáveis | GR-SEC-01, GR-SEC-03, GR-OPS-07, fail-open (ADR-0005/0012), UTF-8/LF (ADR-0011) |
| ADR necessário | Sim — `.github/hooks/usage-telemetry/adr/0013-canonicalizacao-branch-marcador-e-estado-via-arquivo.md` |
| Escalação | nenhuma (sem novo serviço/endpoint/dado sensível) |
| SLO impact | Baixo — pre-commit ganha poucas escritas de arquivo temporário |
| Risco: afrouxar veto | `branchMatches` só amplia igualdade para formas equivalentes da mesma branch; branch diferente e branch base continuam vetando (CA-5) |
| Risco: reprocessamento em massa | Recuperação (F1 passo 4) só dispara para sessões com cursor sem turns; limitada por `USAGE_TELEMETRY_MAX_SESSIONS` |
| Limitação | Turnos já vetados/perdidos em branches antigas não voltam automaticamente — documentar `repair-claims.sh` |

---

## Fluxo SDLC desta Tarefa

```
fiserv-plan (este plano)
  ↓ ▶ Start Implementation
fiserv-implementation (implementação SDLC)
  ↓ ✅ Validate DoD
fiserv-dod  →  fiserv-tester → fiserv-security → fiserv-architect → fiserv-reviewer → fiserv-techdocs
  ↓ 🚀 Release Check
fiserv-release
```

---

## Decisões e Escopo

- **Incluído**: argv→arquivo e cursor transacional em `extract-usage.sh`; canonicalização/sentinelas de `branch=`; `branchMatches` (case, `__`, chave Jira); veto pelo último marcador do `requestId`; padronização nas instruções e nos agentes `fiserv-plan`/`fiserv-dod`; ADR-0013; testes 66-71.
- **Excluído deliberadamente**: não-veto para branch base (usuário manteve ADR-0009); mudança de schema de métricas; reprocessamento automático de turnos já vetados no ledger; outros `--argjson` com payload limitado em `aggregate.sh` (identity/scope/diffStats — tamanho fixo).
- **Suposições**: implementação na branch `feature/LBCO-1452` (confirmado pelo usuário, apesar do card estar em Development Complete); o transcript do subagente é embutido no request do pai (base do cenário 11 existente).

---
_ai generated by fiserv-plan v2.0.16_
