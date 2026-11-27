# Plano: Otimização da coleta de telemetria no pre-commit (Etapa 1)

> Hoje o pre-commit fica mais lento à medida que o uso do Copilot cresce na máquina. O principal motivo é uma busca recursiva (`find`) em todo o `workspaceStorage` do VS Code, repetida para cada sessão de chat, somada à revarredura de transcripts que não mudaram. A Etapa 1 remove essas causas sem alterar regras de atribuição, formato do artefato nem compatibilidade com macOS, Linux e Windows. Para isso, usa caminhos derivados (O(1)), um cache de varredura por sessão e instrumentação de tempo.

**Branch**: `feature/LBCO-1452` | **Data**: 2026-11-25 | **Requisito/Spec**: Jira LBCO-1452 — "[Framework] Diminuir o tempo de preparação de commit que cresce com o uso"
**Classificação de Risco**: 🟡 Médio (refatoração interna de scripts distribuídos via presets em três sistemas operacionais; sem endpoint, auth ou dado PCI/PII)
**ADR necessário**: Não. Não há mudança de semântica de atribuição nem de schema; o cache local é detalhe de implementação. Fica registrado no README do coletor.
**Task Context**: Jira consultado ao vivo (`LBCO-1452`, status Development, sem descrição); nenhum arquivo local de contexto
**Arquivo do plano**: `docs/plans/feature__LBCO-1452_otimizacao-coleta-telemetria-pre-commit-plan_v1.md` (repo onefiserv-flow-framework)

---

## Contexto Técnico

| Aspecto | Situação / decisão | Evidência ou pendência |
|---|---|---|
| Linguagem e versão | Bash (compatível com 3.2 do macOS e com Git Bash/MSYS), `jq`, Python 3 via `onef_python` | `.github/hooks/usage-telemetry/*.sh`, `.github/hooks/lib/platform.sh` |
| Dependências principais | Sem dependência nova. Usa apenas `wc -c`, `date -r`/`stat` (com fallback) e `jq`, que já são usados na cadeia | `platform.sh` (`onef_file_mtime_human` já usa `date -r`) |
| Persistência | Estado local fora do repo em `~/.1flow/telemetry/` (`turns/`, `cursors/`, `claims.json`). **Novo**: `scan-cache/` | `tel_home()` em `lib/common.sh` |
| Testes e ferramentas | Suítes shell standalone e Vitest (sem mudança em TS) | `test-aggregate.sh` (cenários 1–54), `lib/test-platform.sh`, `test-install.sh`, `cd app && npm test` |
| Plataforma | Git pre-commit em macOS/Linux (bash) e Windows (Git Bash) | `pre-commit-dispatcher.sh` → `10-usage-telemetry.sh` → `pre-commit-step.sh` → `aggregate.sh` |
| Metas de performance | (1) Zero chamadas `find` sobre `workspaceStorage` no caminho do commit. (2) Rodada sem sessões alteradas não executa `extract-usage.sh` nem o scan Python de marcadores. (3) Tempo por etapa registrado em `collector.log` | Medição antes/depois na Fase 1 e na Fase 5 |
| Restrições | Fail-open (nunca bloqueia commit); saída byte a byte idêntica para a mesma entrada; macOS/Linux/Windows; sem máquina Windows real para validação (decisão do usuário) | ADR-0002, 0012 e 0011 (telemetria) |
| Escala e escopo | Medido nesta máquina: `workspaceStorage` = **5,9 GB / 17.130 arquivos**; uma busca `find` global ≈ **0,6 s** (macOS, cache de disco quente); **26 sessões** só no hash deste workspace; `turns/` = 245 arquivos (1,8 MB); `claims.json` = 852 KB | Comandos `du`/`find`/`time` executados no Discovery |

### Causa raiz (fatos observados no código)

| # | Gargalo | Local | Custo por commit |
|---|---|---|---|
| G1 | `tel_find_workspace_file` faz `find` recursivo em **todo** o `workspaceStorage`, de todos os workspaces da máquina, a cada sessão candidata (até 50) para localizar o transcript estrutural | `lib/common.sh` L473–483; `extract-usage.sh` L73 | ~0,6 s × sessões (≈ 15 s com 26 sessões; até ≈ 30 s no teto de 50). Estimativa derivada da medição unitária |
| G2 | Mesmo `find` global para `debug-logs/<id>/models.json`, por modelo, em toda sessão com linhas novas | `resolve-model-limits.sh` L39 | ~0,6 s × modelos × sessões alteradas |
| G3 | `extract-subagents.jq` (`jq -s` no arquivo inteiro) roda **antes** do early-exit do cursor e descarta o resultado quando não há linha nova | `extract-usage.sh` L73–76 vs L99 | 1 `jq` completo por sessão |
| G4 | `tel_extract_markers_all` reabre o `.jsonl` completo de cada sessão em um processo Python novo, mesmo sem mudança | `aggregate.sh` L245; `lib/common.sh` L849 | 1 processo Python por sessão |
| G5 | O cache de `onef_python` se perde porque é chamado dentro de `$(...)` (subshell), o que gera uma checagem extra de Python a cada uso | `lib/common.sh` L495/598/856; `platform.sh` L93 | 1 processo Python extra por sessão (bem mais caro no Windows) |
| G6 | Passo 4 lê **todos** os `turns/*.json` e o ledger inteiro | `aggregate.sh` L334 | Cresce com o histórico. **Fora desta etapa** (Etapa 2: índice + retenção) |

A premissa do caminho derivado foi validada no layout real do VS Code: `workspaceStorage/<hash>/chatSessions/<id>.jsonl`, `…/<hash>/GitHub.copilot-chat/transcripts/<id>.jsonl` e `…/<hash>/GitHub.copilot-chat/debug-logs/<id>/models.json` ficam sob o **mesmo** `<hash>`. Confirmado no hash `efb5c110…` desta máquina.

## Verificação de Governança

| Gate / padrão aplicável | Evidência antes do design | Resultado após o design | Ação necessária |
|---|---|---|---|
| GR-SEC-01 (sem secrets) | Scripts não manipulam credenciais | Conforme | Nenhuma |
| GR-SEC-03 (sem PII/PCI em logs) | `collector.log` já evita caminhos literais (cenário 54) | Conforme: `collector.timing` registra **só contagens e segundos**. O cache guarda apenas campos da allowlist do marcador (os mesmos já presentes no `claims.json`) | Cenário de privacidade novo (Fase 5) |
| GR-OPS-07 (log estruturado) | `tel_log_degraded` usa `event.category=telemetry event.action=collector.degraded` | Conforme: novo `tel_log_timing` com `event.action=collector.timing` | Fase 1 |
| GR-OPS-01 (OpenAPI) | Sem endpoint | N/A: não há API | — |
| GR-OPS-03 (resiliência externa) | Sem integração externa | N/A: tudo local | — |
| Fail-open (ADR-0002/0005) | Toda falha resulta em `exit 0` + log | Conforme: qualquer falha de cache ou assinatura vira *cache miss*, que é o comportamento atual | Cenário de cache corrompido (Fase 5) |
| Portabilidade (ADR-0012) | `platform.sh` centraliza diferenças entre sistemas | Conforme: novo `onef_file_mtime_epoch` com cascata `date -r` → `stat -c` → `stat -f` → vazio (vazio = miss) | Testes em `test-platform.sh` |
| Encoding (ADR-0011) | `tel_atomic_write` sanitiza BOM/CR | Conforme: o cache é gravado via `tel_atomic_write` e a assinatura tem CR removido na leitura | Fase 4 |

## Arquitetura da Solução

**Mudança arquitetural**: Não. Não há componente, fronteira, protocolo ou contrato novo. O artefato `.1flow/metrics/*.json`, o ledger e as regras de atribuição (ADR-0007/0009) continuam idênticos. A mudança fica restrita à forma de **localizar** arquivos e de **evitar reprocessar** entrada que não mudou.

**Arquitetura atual**: `aggregate.sh` resolve os hashes do workspace (Python), ordena transcripts por mtime e, para cada um (até 50), chama `extract-usage.sh` (processo bash novo) e `tel_extract_markers_all` (processo Python novo). `extract-usage.sh` faz `find` global para o transcript estrutural, roda `extract-subagents.jq` e só então verifica o cursor. Com linhas novas, `resolve-model-limits.sh` faz mais um `find` global por modelo.

**Arquitetura proposta (por sessão candidata)**:

| Passo | Hoje | Etapa 1 |
|---|---|---|
| Localizar transcript estrutural e `models.json` | `find` em todo o `workspaceStorage` | `${transcript%/chatSessions/*}` → caminho direto (O(1)); arquivo ausente é tratado como ausente, **sem fallback global** |
| Sessão sem mudança desde a rodada anterior | Novo bash + `jq` estrutural + `jq` do cursor + Python de marcadores | Comparação da assinatura `bytes\|mtime\|VERSION` e reaproveitamento dos marcadores em cache, **sem processo novo** |
| Sessão com mudança | Igual ao de hoje | Mesmo fluxo de hoje, com caminho derivado e `extract-subagents.jq` só depois do cursor |
| Resolução do Python | Checagem a cada `$(onef_python)` | Aquecida uma vez no shell pai; subshells herdam o cache |

| Componente / módulo | Responsabilidade | Alteração planejada | Interfaces / dependências |
|---|---|---|---|
| `.github/hooks/usage-telemetry/aggregate.sh` | Orquestra a coleta | Alterado: aquecimento do `onef_python`; assinatura e cache por sessão; `--storage-dir` repassado; `tel_log_timing` por etapa | `lib/common.sh`, `extract-usage.sh` |
| `.github/hooks/usage-telemetry/extract-usage.sh` | Extrai turnos (cursor incremental) | Alterado: aceita `--storage-dir`; derivação do transcript estrutural; `extract-subagents.jq` após o early-exit; repassa `--storage-dir` | `resolve-model-limits.sh` |
| `.github/hooks/usage-telemetry/resolve-model-limits.sh` | Limites de contexto por modelo | Alterado: aceita `--storage-dir` e usa caminho direto | — |
| `.github/hooks/usage-telemetry/lib/common.sh` | Funções compartilhadas | Alterado: `tel_find_workspace_file <rel> [storage_dir]`; novos `tel_storage_dir_of_transcript`, `tel_scan_signature`, `tel_log_timing` | `platform.sh` |
| `.github/hooks/lib/platform.sh` | Portabilidade entre sistemas | Alterado: novo `onef_file_mtime_epoch` | — |
| `~/.1flow/telemetry/scan-cache/` | Estado local (fora do repo) | Novo: `<sid>.sig` + `<sid>.markers.ndjson` | Escrita via `tel_atomic_write` |

**Fluxos e contratos**: a CLI de `extract-usage.sh` e `resolve-model-limits.sh` ganha o parâmetro **opcional** `--storage-dir`. Sem ele, mantém o comportamento antigo (`find` global), preservando a compatibilidade com invocação manual de depuração. A saída (`turns/<id>.json`, NDJSON de marcadores, `.1flow/metrics/*.json`) é **idêntica**.

**Aspectos transversais**:
- Privacidade: o cache contém só os campos já sanitizados pela allowlist do marcador; `collector.timing` não registra caminho nem `sessionId`.
- Concorrência (multi-root com dois commits simultâneos): ordem de escrita markers → sig, ambas atômicas. Uma leitura intermediária resulta em *miss*, ou seja, recálculo, nunca em dado errado.

**Compatibilidade e transição**:
- O cache nasce vazio, então a primeira rodada após o update tem o custo atual menos G1/G2/G5.
- O `VERSION` entra na assinatura, então trocar de versão invalida tudo automaticamente.
- Rollback: reverter os commits. `scan-cache/` fica órfão e inofensivo e pode ser removido manualmente.

**Decisões e alternativas**:

| Decisão | Alternativa rejeitada | Motivo |
|---|---|---|
| Sem fallback para `find` global quando o `storage_dir` é conhecido | Fallback global se o arquivo derivado não existir | Sessões sem transcript estrutural são comuns (20 transcripts para 26 sessões no hash medido); o fallback reintroduziria o custo. Um arquivo de outro hash seria, de qualquer forma, uma associação errada |
| Assinatura `bytes\|mtime\|VERSION` | Hash de conteúdo (sha) | Hash exige ler o arquivo inteiro, que é justamente o custo a eliminar. O transcript é append-only, então tamanho + mtime detectam mudança. mtime indisponível conta como *miss* (mais lento, mas correto) |
| Aquecer `onef_python` no shell pai | Exportar variável de ambiente com o Python resolvido | Variável exportada pode vazar para outros contextos; o aquecimento usa a herança natural de variáveis por subshell sem mudar `platform.sh` |
| Watchdog fora desta etapa | Teto de tempo com `kill` | Decisão do usuário: `kill` de processo nativo (`jq.exe`/`python.exe`) a partir do Git Bash não é confiável no Windows |

### Diagrama de Arquitetura

N/A: sem mudança arquitetural (componentes, fronteiras e contratos preservados). O delta por sessão está detalhado na tabela "Arquitetura proposta" acima.

## Estrutura do Projeto

```text
onefiserv-flow-framework/
├── .github/hooks/
│   ├── lib/
│   │   ├── platform.sh                 # alterado — onef_file_mtime_epoch
│   │   └── test-platform.sh            # alterado — cenários do mtime portável
│   └── usage-telemetry/
│       ├── aggregate.sh                # alterado — cache por sessão, --storage-dir, aquecimento do python, timing
│       ├── extract-usage.sh            # alterado — --storage-dir, subagentes após cursor
│       ├── resolve-model-limits.sh     # alterado — --storage-dir
│       ├── lib/common.sh               # alterado — find escopado, assinatura, tel_log_timing
│       ├── test-aggregate.sh           # alterado — cenários 55–62
│       ├── VERSION                     # alterado — usage-telemetry@v10 → v11
│       └── README.md                   # alterado — seção "Desempenho do pre-commit" + scan-cache
├── CHANGELOG.md                        # alterado — entrada em Unreleased
└── docs/plans/
    └── feature__LBCO-1452_otimizacao-coleta-telemetria-pre-commit-plan_v1.md   # novo — este plano
```

**Decisão de estrutura**: tudo permanece dentro de `.github/hooks/usage-telemetry/` + `hooks/lib/platform.sh`, respeitando o layout portável (ADR-0004, emendada pela ADR-0012). Nenhum arquivo novo é distribuído, então `app/manifest/assets-manifest.json` não muda.
**Artefatos do plano**: `/memories/session/plan.md` (sessão) e este arquivo versionado.

## Controle de Complexidade

| Complexidade / desvio | Por que é necessário | Alternativa mais simples rejeitada e motivo | ADR / aprovação |
|---|---|---|---|
| Novo estado local `scan-cache/` | Sem ele, toda sessão parada continua custando 1 bash + 1 Python por commit (G3/G4/G5) | Só corrigir G1/G2: resolve o pior custo, mas mantém o crescimento linear por sessão, que é o mais sentido no Windows (criar processo no MSYS é caro) | Não. Registrado no README |

## Fases de Implementação

### Fase 1 — Instrumentação e baseline

**Objetivo e critérios de aceite atendidos**: CA-05 (tempo observável por etapa) e linha de base para comparar antes e depois.
**Pré-requisitos**: nenhum.

1. `lib/common.sh`: criar `tel_log_timing <etapa> <segundos> [chave=valor numérico…]`, gravando `event.category=telemetry event.action=collector.timing stage=<etapa> seconds=<n> …`. Aceita apenas `[a-z_]+=[0-9]+`, nunca caminho ou id.
2. `aggregate.sh`: medir com `$SECONDS` (portável no bash 3.2 e no Git Bash) as etapas `resolve_storage`, `sort`, `extract` (com `sessions=` e `skipped=`), `claims`, `aggregate` e `total`.
3. Baseline sem efeito colateral no ledger real: copiar `~/.1flow/telemetry` para um `USAGE_TELEMETRY_HOME` temporário e rodar `time bash .github/hooks/usage-telemetry/aggregate.sh` duas vezes seguidas (fria e "sem novidades"). Registrar os números. O arquivo `.1flow/metrics/feature-LBCO-1452.json` gerado pela medição não deve ser versionado.

**Arquivos a modificar**
- `.github/hooks/usage-telemetry/lib/common.sh` — `tel_log_timing`
- `.github/hooks/usage-telemetry/aggregate.sh` — pontos de medição

**Verificação**
- `bash .github/hooks/usage-telemetry/test-aggregate.sh`: 54/54 sem regressão.
- `grep 'collector.timing' "$USAGE_TELEMETRY_HOME/collector.log"`: há linhas por etapa, sem `/` nem id de sessão.
- `pre-commit-step.sh` continua ecoando **apenas** `collector.degraded` (timing não polui o terminal do commit).

---

### Fase 2 — Caminho derivado (elimina G1/G2)

**Objetivo e critérios de aceite atendidos**: CA-01 (zero `find` sobre `workspaceStorage` no commit) e CA-04 (saída idêntica).
**Pré-requisitos**: Fase 1 (para medir o ganho).

1. `lib/common.sh`: criar `tel_storage_dir_of_transcript <path>`, uma derivação **puramente textual** `${path%/chatSessions/*}`. Retorna vazio se o sufixo não casar (resultado igual à entrada). Funciona com caminho POSIX do Git Bash (`/c/...`), com prefixo contendo `\` (APPDATA sem `cygpath`) e com espaços (OneDrive).
2. `lib/common.sh`: `tel_find_workspace_file <rel> [storage_dir]`. Com `storage_dir`, retorna `${storage_dir}/${rel}` se existir (`-f`), senão vazio, **sem find**. Sem o segundo argumento, mantém o `find` legado.
3. `extract-usage.sh`: novo `--storage-dir`. Se ausente, deriva de `--transcript-path` via o passo 1. Usar nas buscas de `chatSessions/` (fallback) e do transcript estrutural. *Depende de 1–2.*
4. `resolve-model-limits.sh`: novo `--storage-dir`. `extract-usage.sh` repassa o valor. *Paralelo com 3.*
5. `aggregate.sh`: passar `--storage-dir "$cs_dir/.."` (diretório do hash já resolvido no Passo 1) para `extract-usage.sh`.

**Arquivos a modificar**
- `.github/hooks/usage-telemetry/lib/common.sh`, `extract-usage.sh`, `resolve-model-limits.sh`, `aggregate.sh`

**Verificação**
- Novo cenário 55 (*find-spy*): `find` falso no `PATH` registra os argumentos. Após `aggregate.sh`, **nenhuma** chamada contém `workspaceStorage`. O transcript estrutural e o `models.json` do mesmo hash são usados, mesmo existindo um arquivo "isca" com o mesmo nome relativo em **outro** hash.
- Novo cenário 56: `extract-usage.sh` e `resolve-model-limits.sh` chamados manualmente **sem** `--storage-dir` continuam funcionando (compatibilidade).
- Novo cenário 57 (unitário): `tel_storage_dir_of_transcript` com `/c/Users/a b/…/workspaceStorage/h/chatSessions/s.jsonl`, `C:\Users\x\AppData\Roaming/Code/User/workspaceStorage/h/chatSessions/s.jsonl` e um caminho sem `chatSessions` (resultado vazio).
- Cenário 11b continua passando (subagentes estruturais detectados).

---

### Fase 3 — Reordenação e aquecimento do Python (elimina G3/G5)

**Objetivo e critérios de aceite atendidos**: CA-02 (sessão sem linha nova não roda `jq` estrutural) e CA-04.
**Pré-requisitos**: Fase 2.

1. `extract-usage.sh`: mover a localização do transcript estrutural e o `extract-subagents.jq` para **depois** do early-exit `TOTAL_LINES <= PREV_LINES` (L99). `SUBAGENT_STATE` só é consumido na materialização.
2. `aggregate.sh`: logo após `source lib/common.sh`, chamar `onef_python >/dev/null 2>&1 || true` **fora de subshell**, para popular `_ONEF_PYTHON_CHECKED`/`_ONEF_PYTHON_RESOLVED` no shell pai. As chamadas `$(onef_python)` em `tel_extract_markers_all` e `tel_json_escape` passam a acertar o cache. *Paralelo com 1.*

**Arquivos a modificar**
- `.github/hooks/usage-telemetry/extract-usage.sh`, `aggregate.sh`

**Verificação**
- Cenários 11b, 12, 22–25 (atribuição e idempotência) e 48 (windows-sim com `python3` quebrado) sem regressão.
- Novo cenário 58: `python`-spy conta as execuções da checagem `-c 'import sys'`, que deve acontecer **no máximo uma vez** por rodada de `aggregate.sh`.

---

### Fase 4 — Cache de varredura por sessão (elimina o custo de sessões paradas, G3/G4)

**Objetivo e critérios de aceite atendidos**: CA-02 (sessão inalterada não abre processo), CA-03 (sessão alterada sempre é reprocessada) e CA-04.
**Pré-requisitos**: Fases 2–3.

1. `platform.sh`: criar `onef_file_mtime_epoch <arquivo>`, que imprime epoch em segundos. Cascata: `date -r f +%s` (GNU, Git Bash e macOS moderno) → `stat -c %Y` (GNU) → `stat -f %m` (BSD) → vazio com retorno 1. Valida a saída com `^[0-9]+$` e remove `\r`.
2. `lib/common.sh`: criar `tel_scan_signature <transcript>`, que retorna `<bytes>|<mtime>|<TEL_COLLECTOR_VERSION>`. Usa `wc -c` com espaços removidos. Retorna vazio se qualquer parte faltar, o que força *miss*.
3. `aggregate.sh` (loop do Passo 2), por sessão:
   - calcular a assinatura;
   - se a assinatura **não é vazia**, é igual a `scan-cache/<sid>.sig` e `<sid>.markers.ndjson` existe: **não** chamar `extract-usage.sh` nem `tel_extract_markers_all`, anexar o conteúdo do cache a `NEW_MARKERS_NDJSON` e contar `skipped`;
   - caso contrário: fluxo atual. Em caso de sucesso, gravar `<sid>.markers.ndjson` e depois `<sid>.sig` via `tel_atomic_write`. Se `extract-usage.sh` falhar, **não** gravar a assinatura, para tentar de novo na próxima rodada. *Depende de 1–2.*
4. A assinatura lida do arquivo tem CR/BOM removidos (`onef_strip_bom_cr`). Se o arquivo de cache for ilegível, trata como *miss*.

**Arquivos a modificar**
- `.github/hooks/lib/platform.sh`, `.github/hooks/usage-telemetry/lib/common.sh`, `aggregate.sh`

**Verificação**
- Novo cenário 59: duas rodadas seguidas sem mudança. Na segunda, o spy de `extract-usage.sh` registra 0 chamadas, `collector.timing … skipped=N` é igual ao número de sessões, e o artefato é **byte a byte idêntico**, exceto `generatedAt`.
- Novo cenário 60: append de turno + marcador no transcript entre rodadas. O cache é invalidado, o turno e o marcador são reivindicados (mesma expectativa do cenário 28).
- Novo cenário 61: troca do `VERSION` invalida todo o cache. Cache corrompido (assinatura com lixo, `markers.ndjson` ausente) resulta em *miss*, rescan e `exit 0`, sem falhar o commit.
- Novo cenário 62 (privacidade): `scan-cache/*.markers.ndjson` contém apenas chaves da allowlist (`agent`, `outcome`, `skills`, …, `requestId`, `sessionId`, `ordinal`), sem texto de prompt ou resposta.
- `test-platform.sh`: `onef_file_mtime_epoch` com `date` real; com `date` stub falhando (cai em `stat`); com tudo falhando (vazio + retorno 1); com saída contendo `\r` (sanitizada).

---

### Fase 5 — Portabilidade, documentação e versão

**Objetivo e critérios de aceite atendidos**: CA-06 (macOS/Linux/Windows), CA-07 (documentação + changelog).
**Pré-requisitos**: Fases 1–4.

1. Estender o cenário 48 (windows-sim: `uname` MINGW + `jq` com CRLF + `python3` quebrado) para rodar `aggregate.sh` **duas vezes**: a segunda deve pular todas as sessões e produzir artefato idêntico, sem CR/BOM. Garante que assinatura e cache sobrevivem ao `jq` com CRLF.
2. `VERSION`: `usage-telemetry@v10` → `usage-telemetry@v11`.
3. `README.md` do coletor: nova seção "Desempenho do pre-commit" (o que é cacheado, onde, como invalidar, como ler `collector.timing`, como limpar `scan-cache/`) e atualização do layout de `~/.1flow/telemetry/`.
4. `CHANGELOG.md` (Unreleased): entrada da seção "Changelog simples" abaixo.
5. Medição pós-mudança: repetir o procedimento da Fase 1.3 e registrar o antes e depois no PR.

**Arquivos a modificar**
- `.github/hooks/usage-telemetry/test-aggregate.sh`, `VERSION`, `README.md`; `CHANGELOG.md`

**Verificação**
- `bash .github/hooks/usage-telemetry/test-aggregate.sh`: todos os cenários (1–62) passam.
- `bash .github/hooks/lib/test-platform.sh` e `bash .github/hooks/usage-telemetry/test-install.sh`: passam.
- `bash -n` em todos os `.sh` alterados; `shellcheck` se disponível.
- `cd app && npm test`: sem regressão (inclui testes que executam a cadeia real de hooks).
- Validação no Windows: **apenas** via windows-sim automatizado (sem máquina Windows disponível). Registrado como risco residual.

---

### Fase Final — Validação DoD ⚠️ OBRIGATÓRIA

1. Concluídas todas as fases acima, invocar **obrigatoriamente**:
   ```
   @fiserv-dod Valide o DoD desta tarefa: Otimização da coleta de telemetria no pre-commit (Etapa 1) — LBCO-1452
   ```
   Ou usar o botão **✅ Validate DoD**.
2. Aguardar decisão **APROVADO ✅**. Sem aprovação, a tarefa não está concluída.
3. Se **BLOQUEADO ❌**: corrigir os itens apontados e re-invocar `@fiserv-dod`.

---

## Rastreabilidade e Estratégia de Testes

| Requisito / critério de aceite | Fase / arquivos | Nível e cenário de teste | Comando / evidência esperada |
|---|---|---|---|
| CA-01: nenhum `find` sobre `workspaceStorage` no commit | F2: `common.sh`, `extract-usage.sh`, `resolve-model-limits.sh`, `aggregate.sh` | Integração: cenário 55 (*find-spy* + isca em outro hash) | `test-aggregate.sh` → PASS; spy sem ocorrência de `workspaceStorage` |
| CA-02: sessão inalterada não abre processo de extração | F3/F4: `extract-usage.sh`, `aggregate.sh` | Integração: cenários 58, 59 | spy = 0 chamadas; `skipped=N` |
| CA-03: sessão alterada sempre reprocessada (sem perda de turno ou marcador) | F4 | Integração: cenários 60, 61 + regressão 28 | turno e marcador reivindicados |
| CA-04: artefato e atribuição idênticos ao comportamento atual | F2–F4 | Regressão: cenários 1–54 + 59 (byte a byte, exceto `generatedAt`) | 54/54 sem regressão |
| CA-05: tempo por etapa observável, sem dado sensível | F1 | Integração + privacidade: cenário 62 e asserção de `collector.timing` | linhas sem `/` nem id |
| CA-06: macOS/Linux/Windows | F2/F4/F5: `platform.sh` | Unitário: `test-platform.sh`, cenário 57; integração windows-sim (48 estendido) | PASS em macOS (local) e Linux (se houver CI); Windows via simulação |
| CA-07: documentação e changelog | F5 | Revisão | README + CHANGELOG atualizados |
| Fail-open preservado | F4 | Cenário 61 (cache corrompido) + 16/17 (opt-out) | `exit 0`, commit não bloqueado |

---

## Definition of Done (DoD)

| # | Critério | Aplicável? | Como verificar |
|---|---|---|---|
| 1 | Cobertura ≥ 90% | ✅ (shell, por cenários) | Toda função nova ou alterada (`tel_log_timing`, `tel_storage_dir_of_transcript`, `tel_find_workspace_file` com base, `tel_scan_signature`, `onef_file_mtime_epoch`, ramos hit/miss/corrompido) exercitada por ao menos um cenário. Shell não tem instrumentação de cobertura, então o critério é rastreado pela tabela acima. `cd app && npm test` sem regressão |
| 2 | Segurança | ✅ sempre | `@fiserv-security`: GR-SEC-01/03 (cache e log sem conteúdo nem caminho); nenhuma avaliação aritmética de valor vindo do cache sem validação `^[0-9]+$` (mesmo padrão do ALTO-01) |
| 3 | Resiliência | N/A | Sem integração externa; fail-open coberto pelo cenário 61 |
| 4 | OpenAPI | N/A | Sem endpoint |
| 5 | Code Review | ✅ sempre | `@fiserv-reviewer`: zero [BLOCKING]; revisão reforçada de portabilidade (bash 3.2, Git Bash) |
| 6 | TechDocs | ✅ sempre | `@fiserv-techdocs`: `.github/hooks/usage-telemetry/README.md` (seção "Desempenho do pre-commit") |

> ⚠️ **Gate obrigatório**: ao concluir todas as fases, execute a **Fase Final — Validação DoD** ou use o botão **✅ Validate DoD**.
> A tarefa **NÃO está concluída** sem aprovação **APROVADO ✅** do `fiserv-dod`.

---

## TechDocs

**Feature slug**: `telemetry-commit-performance`
**O que documentar**:
- Por que o pre-commit ficava mais lento com o uso e o que foi mudado
- Novo estado local `~/.1flow/telemetry/scan-cache/` (conteúdo, invalidação, limpeza manual segura)
- Como ler `collector.timing` no `collector.log` para diagnóstico
- Novo parâmetro opcional `--storage-dir` de `extract-usage.sh` e `resolve-model-limits.sh`

**Arquivo principal**: `.github/hooks/usage-telemetry/README.md` (mantém a feature autocontida, conforme ADR-0004)
**Atualizar também**: `CHANGELOG.md`

---

## Riscos e Guardrails

| Item | Detalhe |
|---|---|
| Guardrails aplicáveis | GR-SEC-01, GR-SEC-03, GR-OPS-07; fail-open (ADR-0002/0005); portabilidade (ADR-0012); encoding (ADR-0011) |
| ADR necessário | Não |
| Escalação | Nenhuma obrigatória; `fiserv-security` no DoD |
| SLO impact | Baixo (positivo): reduz a latência do commit; não altera os dados coletados |
| Risco: sem máquina Windows para validação real | Médio. Mitigação: só primitivas já usadas na cadeia (`wc -c`, `date -r`, fallback `stat`), derivação textual de caminho testada com prefixos Windows, windows-sim em duas rodadas. Assinatura vazia sempre vira *miss*, ou seja, no pior caso o Windows fica tão lento quanto hoje, mas correto |
| Risco: o VS Code mudar o layout do `workspaceStorage` | Baixo. Arquivo derivado ausente significa "sem transcript estrutural" ou "sem limites de modelo" (campos opcionais), sem perda de turnos ou créditos. Detectável pelos testes de integração |
| Risco: transcript reescrito com mesmo tamanho no mesmo segundo | Muito baixo. O transcript é append-only; o cache é invalidado no próximo append |
| Fora de escopo (crescimento residual) | `turns/*.json` e `claims.json` continuam crescendo (G6) e serão tratados na Etapa 2 ou substituídos pela task de envio via API |

---

## Fluxo SDLC desta Tarefa

```
fiserv-plan (este plano)
  ↓ ▶ Start Implementation
fiserv-implementation (implementação SDLC)
  ↓ ✅ Validate DoD
fiserv-dod  →  fiserv-tester → fiserv-security → fiserv-reviewer → fiserv-techdocs
  ↓ 🚀 Release Check
fiserv-release
```

---

## Decisões e Escopo

- **Incluído**: G1–G5 (`find` global, ordem do `jq` estrutural, revarredura de sessões paradas, cache do Python) e instrumentação de tempo.
- **Excluído deliberadamente**:
  - Watchdog/teto de tempo (decisão do usuário: `kill` não é confiável no Windows).
  - Retenção ou poda de `turns/` e `claims.json`, índice reverso e lote único Python (Etapa 2).
  - Marcadores incrementais por offset (risco com snapshots `kind:0`).
  - Worker em background.
  - **Envio de métricas via API**, em task futura que poderá reduzir ou remover o JSON versionado. Esta etapa atua só no lado de **leitura e extração**, que continuará necessário com qualquer destino (JSON ou API), então não cria dívida para essa migração.
- **Suposições**:
  - VS Code mantém `chatSessions`, `transcripts` e `debug-logs` sob o mesmo hash (validado no macOS).
  - Transcripts de chat são append-only entre compactações.
  - A suíte windows-sim é representativa o suficiente na ausência de máquina Windows.

---

## Changelog simples (para `CHANGELOG.md`)

```markdown
### Corrigido
- Telemetria de uso de IA (`usage-telemetry@v11`): o `git commit` deixa de ficar mais lento à medida que o uso do Copilot cresce. Arquivos do chat passam a ser localizados diretamente (sem varrer todo o armazenamento do VS Code) e sessões sem alteração não são reprocessadas a cada commit. Mesmos dados coletados, mesmo comportamento em macOS, Linux e Windows. (LBCO-1452)
```

## Changelog técnico (stakeholders)

**O que aconteceu.** A cada `git commit`, o framework 1Flow consolida localmente as métricas de uso de IA (tokens, créditos, agentes) a partir do histórico de chat do VS Code. Essa etapa roda de forma síncrona no pre-commit, então o desenvolvedor espera ela terminar antes de concluir o commit.

**Por que piorava com o tempo.** Para cada sessão de chat (até 50 por commit), o coletor procurava arquivos auxiliares varrendo **todo** o armazenamento do VS Code da máquina, não só o do projeto. Nesta máquina de referência são 5,9 GB e cerca de 17 mil arquivos, e cada varredura leva ≈ 0,6 s. Além disso, sessões antigas que não tinham mudado eram relidas por completo a cada commit. Quanto mais o desenvolvedor usa o Copilot (em qualquer projeto), mais sessões e mais arquivos existem, e o commit fica mais lento. No Windows o efeito é maior, porque criar processos e varrer o disco ali é mais caro.

**O que muda (Etapa 1).**
1. Os arquivos auxiliares de cada sessão são localizados diretamente na pasta do próprio projeto, eliminando as varreduras globais.
2. Sessões que não mudaram desde o último commit são reconhecidas por uma assinatura leve (tamanho + data de modificação + versão do coletor) e não são reprocessadas.
3. Pequenos desperdícios foram eliminados: leitura desnecessária antes de saber se há dado novo e verificação repetida do interpretador Python.
4. O tempo de cada etapa passa a ser registrado no log local, permitindo medir o ganho e detectar regressões.

**O que não muda.** Os números coletados, as regras de atribuição de uso por branch, o formato do arquivo de métricas e a garantia de que a telemetria **nunca bloqueia** um commit. Nenhum conteúdo de prompt ou resposta é armazenado no cache, apenas os mesmos identificadores que já eram registrados.

**Riscos e mitigação.** A mudança é local, reversível e fail-open: em qualquer dúvida (cache ausente, corrompido ou indisponível) o coletor volta ao comportamento atual. Validada por suíte automatizada com simulação de Windows; não houve validação em máquina Windows física.

**Próximos passos.** Esta etapa remove as causas de lentidão que crescem com o uso do VS Code. O histórico local de atribuição (`turns/` e o ledger) continua crescendo devagar e será tratado na próxima etapa ou superado pela task de **envio das métricas direto via API**, que deve reduzir ou eliminar o arquivo JSON versionado. O trabalho desta etapa (localização e extração eficientes) será reaproveitado por essa futura integração.
