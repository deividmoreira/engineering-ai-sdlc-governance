# Plano: Telemetria no Windows — CRLF do Python e paths

> No Windows, o `python.exe` nativo grava `\r\n` no stdout redirecionado, e os caminhos POSIX do Git Bash (`/c/...`) não são entendidos pelo Python nativo quando chegam dentro de arquivos. Com isso, `claims.json` fica vazio para sempre e nenhuma métrica é gerada, sem nenhum erro registrado. O plano porta para a fonte do framework as correções validadas na máquina Windows (paths simétricos, stdout LF/UTF-8 e strip defensivo de `\r`), estende essa proteção a todos os pontos que consomem stdout de Python e torna a suíte de testes executável e capaz de reproduzir o bug fora do Windows.

**Branch**: `feature/LBCO-1432` | **Data**: 2026-11-16 | **Requisito/Spec**: LBCO-1432 "Analise e ajuste de BOM no framework" + diagnóstico ao vivo em máquina Windows (repo consumidor `NovoTeste`)
**Classificação de Risco**: 🟡 Médio — bugfix em hooks distribuídos a todos os repos consumidores (regressão afetaria a telemetria em macOS/Linux/Windows)
**ADR necessário**: Não. Aplica decisões já tomadas em `docs/adr/0011-normalizacao-utf8-sem-bom-e-lf.md` e `.github/hooks/usage-telemetry/adr/0012-suporte-windows-e-lib-compartilhada.md`; adiciona um **adendo** ao ADR-0012 (usage-telemetry).
**Task Context**: Jira ao vivo `LBCO-1432` (source=live, sem descrição/critérios); arquivo local não consultado
**Arquivo do plano**: `docs/plans/feature__LBCO-1432_telemetria-windows-crlf-python-e-paths-plan_v1.md` (repo onefiserv-flow-framework)

> ⚠️ **Origem das correções**: as 3 alterações feitas na máquina Windows estão no repo **consumidor** `NovoTeste` (uma cópia instalada de `.github/hooks/usage-telemetry/`), não na fonte. Elas serão **sobrescritas** no próximo `1flow-sdlc update`. Este plano reimplementa as correções aqui, na fonte, e a Fase 7 valida a versão distribuída no mesmo ambiente Windows.

---

## Contexto Técnico

| Aspecto | Situação / decisão | Evidência ou pendência |
|---------|-------------------|-----------------------|
| Linguagem e versão | Bash 3.2+ (macOS) / Git Bash (MSYS2) no Windows; Python 3 embutido via heredoc; jq | `.github/hooks/lib/platform.sh`, `.github/hooks/usage-telemetry/lib/common.sh` |
| Dependências principais | `jq`, Python 3 (resolvido por `onef_python`), `cygpath` (somente Windows). Nenhuma dependência nova | `platform.sh` (`onef_python`, `onef_path_mixed`, wrapper `jq`) |
| Persistência | `~/.1flow/telemetry/{claims.json,turns/,collector.log}` (local) e `.1flow/metrics/<slug>.json` (versionado) | `aggregate.sh` Passos 3–4 |
| Testes e ferramentas | Suítes bash: `test-aggregate.sh` (49 cenários, incluindo o 48 *windows-sim*), `lib/test-platform.sh`, `test-install.sh` | `.github/hooks/**/test-*.sh` |
| Plataforma e tipo de projeto | Hooks de pre-commit distribuídos pelo CLI `1flow-sdlc` (`app/`) | `.github/hooks/pre-commit.d/10-usage-telemetry.sh` |
| Metas de performance | O pre-commit não pode piorar de forma perceptível no Windows. A conversão de paths deve ser feita **em lote** (uma chamada de `cygpath`), nunca com um fork por arquivo | A medir na Fase 7 (tempo do `aggregate.sh` antes/depois) |
| Restrições | Fail-open absoluto. Compatibilidade com bash 3.2. Sem `sed -i`. Nenhum path ou conteúdo de usuário no artefato versionado. Python ≥ 3.7 para `reconfigure` (com fallback por `try/except`) | ADR-0011, ADR-0012, `platform.sh` |
| Escala e escopo | Até `USAGE_TELEMETRY_MAX_SESSIONS` (50) transcripts por rodada; 5 arquivos de código + 2 de teste + docs | `aggregate.sh` L108 |

## Diagnóstico (causa raiz, a partir do código desta branch)

| # | Ponto | Defeito observado | Efeito |
|---|-------|-------------------|--------|
| D1 | `tel_workspace_storage_dirs()` (`common.sh` ~L573–722) | `repo_root` é convertido com `onef_path_mixed`, mas `storage_root` é repassado cru ao Python | Em parte dos cenários Windows, o `glob` em `workspaceStorage` não encontra nada e nenhum hash é resolvido |
| D2 | Heredoc de ordenação por mtime (`aggregate.sh` L141–150) | Caminhos POSIX lidos de **arquivo**: a conversão automática de argv do MSYS não se aplica a conteúdo de arquivo. `os.path.exists('/c/...')` dá falso, então mtime=0 para todos os arquivos. Além disso, `stderr` vai para `/dev/null` e não há fallback quando o Python falha | Os top-N deixam de ser os mais recentes (sessões novas ficam de fora quando há mais de 50). Falhas não são registradas |
| D3 | Mesmo heredoc, `print(f)` no stdout redirecionado | `python.exe` grava CRLF, então cada linha de `sorted_transcripts.txt` termina em `\r` | **Causa raiz**: `[[ -f "$transcript_path" ]]` (L170) falha para todas as sessões, `CANDIDATE_SESSION_IDS_FILE` fica vazio e `claims.json` fica `{"turns":{}}` para sempre, sem nenhum log |
| D4 | Saída de `tel_workspace_storage_dirs` (`print(m)`) consumida por `aggregate.sh` L121–129 e `repair-claims.sh` L107 | Mesma tradução para CRLF. Hoje só funciona porque o bash do MSYS2 tende a remover o CR na substituição `$(...)`, comportamento não garantido | Fragilidade latente: o hash com `\r` invalida `cs_dir` |
| D5 | `tel_extract_markers_all` (`common.sh` L828) | O stdout NDJSON sai com CRLF. Ainda é tolerado pelo `jq --slurpfile`, mas a codificação padrão do stdout no Windows é cp1252 | Risco de `UnicodeEncodeError` silencioso (`2>/dev/null`) |
| D6 | `tel_json_escape` (`common.sh` L500) e `dod-gate/subagent-reviewer-start.sh` L74 | `print(json.dumps(...))` emite CRLF. O stdin é decodificado em cp1252 | `\r` residual e acentos corrompidos no Windows |
| D7 | `test-aggregate.sh` (L24, L123, L1151, L1180, L1189, L1239, L1354, L1388, L1421, L1535) | Chama `python3` direto. No Windows, `python3` é o alias da Microsoft Store | A suíte trava (Cenário 4) e não dá para validar no Windows |

## Verificação de Governança

| Gate / padrão aplicável | Evidência antes do design | Resultado após o design | Ação necessária |
|------------------------|---------------------------|-------------------------|-----------------|
| GR-SEC-01 — nenhum secret | Sem secrets envolvidos | Conforme | — |
| GR-SEC-03 — sem PII/PCI em logs | `collector.log` é local. Paths podem conter nome de usuário | Conforme | As novas mensagens `tel_log_degraded` registram **apenas contagens e exit codes**, nunca paths ou stderr do Python (Fases 3 e 4) |
| GR-OPS-07 — logging estruturado | Hooks usam `tel_log_degraded` (padrão local, não Splunk) | N/A justificado: script local de pre-commit, não serviço | Manter o padrão `tel_log_degraded` |
| GR-OPS-01 — OpenAPI | Nenhum endpoint | N/A | — |
| GR-OPS-03 — resiliência | Nenhuma integração de rede | N/A. Fail-open preservado | — |
| ADR-0011 (UTF-8 sem BOM, LF) | Python stdout fora do padrão no Windows | Conforme após as Fases 2–4 | Adendo no ADR-0012 |
| ADR-0012 (portabilidade em `platform.sh`) | A conversão de paths existe só por item | Conforme: helper em lote em `platform.sh`, sem duplicação por grupo de hook | Fase 1 |
| Memória: `set -e` + `source` | `aggregate.sh`/`common.sh` sem `set -e` (usam `set -uo pipefail`) | Conforme | Não introduzir `set -e` |

## Arquitetura da Solução

**Mudança arquitetural**: Não. O fluxo pull (`aggregate.sh` → `extract-usage.sh` → `claims.jq` → `aggregate.jq`) e as fronteiras entre módulos ficam iguais. A mudança é de robustez na **fronteira bash ↔ Python nativo** dentro de componentes que já existem.

**Arquitetura atual**: `aggregate.sh` resolve os hashes (`tel_workspace_storage_dirs`), lista `chatSessions/*.jsonl`, ordena por mtime com Python, extrai turnos e marcadores (`extract-usage.sh`, `tel_extract_markers_all`), reivindica (`claims.jq`) e agrega (`aggregate.jq`). `platform.sh` concentra as diferenças de SO (wrapper de `jq` sem CRLF, `onef_python`, `onef_path_*`, `onef_sanitize_string`).

**Arquitetura proposta**: o mesmo fluxo, com 3 regras aplicadas de forma uniforme na fronteira com o Python:
1. **Entrada**: todo caminho que o Python nativo precisa abrir é passado na forma mista (`C:/...`), seja por argv ou por arquivo. Para listas, a conversão é feita em lote.
2. **Saída**: todo heredoc ou `-c` cujo stdout é consumido chama `sys.stdout.reconfigure(newline='\n', encoding='utf-8')` (com `try/except` para Python < 3.7) ou usa `sys.stdout.write` sem newline.
3. **Consumo**: o bash remove `\r` defensivamente ao ler linhas vindas do Python. Uma falha de ordenação vira log de degradação e cai no fallback, em vez de deixar o resultado vazio em silêncio.

| Componente / módulo | Responsabilidade | Alteração planejada | Interfaces / dependências |
|---------------------|------------------|---------------------|---------------------------|
| `.github/hooks/lib/platform.sh` | Portabilidade de SO | **alterado**: novo `onef_path_mixed_list <arquivo_entrada>` que emite `original\tmisto` por linha (um único `cygpath -m -f` quando disponível; identidade fora do Windows) | Consumido por `aggregate.sh` |
| `.github/hooks/usage-telemetry/lib/common.sh` | Libs da telemetria | **alterado**: `tel_workspace_storage_dirs` (`storage_root` simétrico, stdout LF/UTF-8, strip `\r` na saída da função), `tel_extract_markers_all` (path misto, stdout LF/UTF-8, leitura UTF-8), `tel_json_escape` (stdin UTF-8, stdout sem newline) | `aggregate.sh`, `repair-claims.sh`, `extract-usage.sh` |
| `.github/hooks/usage-telemetry/aggregate.sh` | Orquestração da coleta | **alterado**: Passo 1b com pares, falha não silenciosa e fallback; Passo 2 com strip de `\r` e contagem de caminhos inexistentes | `claims.jq` (sem mudança) |
| `.github/hooks/dod-gate/subagent-reviewer-start.sh` | Agent hook do reviewer | **alterado**: o mesmo padrão de `tel_json_escape` no escape de contexto | Harness de hooks do VS Code |
| `.github/hooks/usage-telemetry/repair-claims.sh` | Reparo do ledger | **preservado**: passa a receber hashes limpos de `tel_workspace_storage_dirs` | — |
| `claims.jq`, `aggregate.jq`, `extract-usage.*` | Ledger e agregação | **preservado** | — |

**Fluxos e contratos**: o schema do artefato `.1flow/metrics/*.json` não muda (schema 1.0, ADR-0011). Muda apenas o `collectorVersion` (`usage-telemetry@v10`).
**Aspectos transversais**: privacidade (os logs novos não incluem paths nem stderr do Python), fail-open (toda falha cai em fallback ou é ignorada) e performance (conversão em lote).
**Compatibilidade e transição**: macOS/Linux ficam idênticos (`cygpath` ausente → identidade; `reconfigure` não muda nada em POSIX). Rollout pelo `1flow-sdlc update`. Rollback: reverter o commit. Os `claims.json` vazios gerados antes da correção se recuperam sozinhos na rodada seguinte, porque a janela merge-base do bootstrap (ADR-0009) reivindica os turnos posteriores ao nascimento da branch.
**Decisões e alternativas**:
- *Escolhida*: abordagem híbrida (reconfigure + strip no consumidor), por decisão do usuário. Ataca a causa na origem e mantém uma rede de proteção no consumidor.
- *Rejeitada*: wrapper central `onef_py_run` com `| tr -d '\r'`. Não resolve o encoding cp1252 e esconderia um defeito de origem.
- *Rejeitada*: conversão por arquivo com `onef_path_mixed` em loop (implementação feita no Windows). Gera N forks de `cygpath` no pre-commit, o que pode custar segundos com 50+ sessões. Trocada pelo lote via `cygpath -f`.

### Diagrama de Arquitetura

N/A — sem mudança arquitetural: não há componentes, fronteiras, protocolos ou persistência novos. O delta é interno à fronteira bash ↔ Python.

## Estrutura do Projeto

```text
onefiserv-flow-framework/
├── .github/hooks/
│   ├── lib/
│   │   ├── platform.sh                     # alterado — onef_path_mixed_list (lote)
│   │   └── test-platform.sh                # alterado — testes de onef_path_mixed_list (com e sem cygpath)
│   ├── dod-gate/
│   │   └── subagent-reviewer-start.sh      # alterado — escape JSON com stdin UTF-8 e stdout sem CR
│   └── usage-telemetry/
│       ├── lib/common.sh                   # alterado — D1, D4, D5, D6
│       ├── aggregate.sh                    # alterado — D2, D3
│       ├── repair-claims.sh                # existente — sem mudança (beneficia-se de D4)
│       ├── test-aggregate.sh               # alterado — TEST_PY (D7) + cenários 50–54
│       ├── VERSION                         # alterado — usage-telemetry@v10
│       ├── README.md                       # alterado — seção "Suporte a Windows (Git Bash)": sintoma/diagnóstico
│       └── adr/0012-suporte-windows-e-lib-compartilhada.md   # alterado — adendo "stdout do Python nativo"
└── CHANGELOG.md                            # alterado — entrada Unreleased/Fixed
```

**Decisão de estrutura**: a conversão em lote fica em `platform.sh`, conforme o ADR-0012 (diferenças de SO num único lugar). As correções específicas da coleta ficam em `common.sh`/`aggregate.sh`. Não há arquivos novos.
**Artefatos do plano**: `/memories/session/plan.md` e este arquivo versionado.

## Controle de Complexidade

| Complexidade / desvio | Por que é necessário | Alternativa mais simples rejeitada e motivo | ADR / aprovação necessária |
|----------------------|----------------------|--------------------------------------------|----------------------------|
| Helper `onef_path_mixed_list` (lote) | Evitar N forks de `cygpath` no pre-commit do Windows | Loop com `onef_path_mixed` por arquivo: correto, mas lento com 50+ sessões | Não (coberto pelo ADR-0012) |

## Fases de Implementação

### Fase 1 — `platform.sh`: conversão de paths em lote

**Objetivo**: base para resolver D2 sem custo de N forks.
**Pré-requisitos**: nenhum.

1. Adicionar `onef_path_mixed_list <arquivo>` em `.github/hooks/lib/platform.sh`, logo após `onef_path_mixed`. A função emite em stdout uma linha `original<TAB>misto` para cada linha não vazia do arquivo:
   - com `cygpath`: uma única chamada `cygpath -m -f <arquivo>`, combinada linha a linha com o original via `paste`. Se a contagem de linhas divergir ou o `cygpath` falhar, cai no caminho por item (`onef_path_mixed`);
   - sem `cygpath` (macOS/Linux): identidade (`original<TAB>original`), sem subprocesso extra além de `awk`/`paste`;
   - remove `\r` das linhas de entrada antes de converter;
   - compatível com bash 3.2 e sem emitir nada ao ser carregada.
2. Testes em `.github/hooks/lib/test-platform.sh` (*paralelo ao passo 1 após definir a assinatura*): (a) sem `cygpath`, a saída é identidade e preserva espaços; (b) com stub de `cygpath` no PATH convertendo `/c/` em `C:/`, os pares saem corretos e há **uma única** invocação (o stub registra um contador); (c) entrada com CRLF.

**Arquivos a modificar**
- `.github/hooks/lib/platform.sh` — nova função
- `.github/hooks/lib/test-platform.sh` — 3 casos novos

**Verificação**
- `bash .github/hooks/lib/test-platform.sh` → todos os casos passam (inclusive os existentes).

---

### Fase 2 — `common.sh`: resolução de workspace, marcadores e escape JSON (D1, D4, D5, D6)

**Objetivo**: toda chamada a Python em `common.sh` recebe paths na forma mista e devolve stdout LF/UTF-8.
**Pré-requisitos**: nenhum (*paralelo à Fase 1*).

1. `tel_workspace_storage_dirs`:
   - converter `storage_root` com `onef_path_mixed` (simétrico ao `repo_root`, que já é convertido) — **D1**;
   - no heredoc, como primeira instrução após os imports: `try: sys.stdout.reconfigure(newline='\n', encoding='utf-8')` / `except (AttributeError, ValueError): pass`;
   - capturar a saída do Python numa variável e imprimir a versão sem `\r` (`${out//$'\r'/}`), assim `aggregate.sh` e `repair-claims.sh` recebem hashes limpos sem precisar mudar — **D4**.
2. `tel_extract_markers_all`:
   - repassar o transcript com `onef_path_mixed` (não depender da conversão automática de argv do MSYS, que pode ser desligada por `MSYS_NO_PATHCONV`/`MSYS2_ARG_CONV_EXCL`);
   - aplicar o mesmo `reconfigure` de stdout;
   - conferir que o `open()` do transcript usa `encoding='utf-8'` explicitamente, e ajustar se não usar — **D5**.
3. `tel_json_escape`: trocar o `-c` por um script que lê `sys.stdin.buffer.read().decode('utf-8', 'replace')` e escreve `sys.stdout.write(json.dumps(...))`, sem newline final (saída 100% ASCII, porque `ensure_ascii=True` é o padrão) — **D6**.
4. Revisar, de passagem, se há outro heredoc ou `-c` Python em `common.sh` (a busca atual mostra só esses 3) e aplicar o mesmo padrão.

**Arquivos a modificar**
- `.github/hooks/usage-telemetry/lib/common.sh` — `tel_workspace_storage_dirs`, `tel_extract_markers_all`, `tel_json_escape`

**Verificação**
- `bash .github/hooks/usage-telemetry/test-aggregate.sh`: os cenários 7, 9, 47 e 49 (resolução, marcadores, BOM, URI) continuam passando.
- Cenários novos 50 e 53 (Fase 5).

---

### Fase 3 — `aggregate.sh`: Passo 1b robusto e Passo 2 defensivo (D2, D3)

**Objetivo**: ordenação por mtime correta no Windows e nunca mais o modo "nada acontece" silencioso.
**Pré-requisitos**: Fase 1.

1. Passo 1b (L134–157): gerar `${WORK_DIR}/candidate_pairs.tsv` com `onef_path_mixed_list "$CANDIDATE_TRANSCRIPTS_FILE"` (fallback inline para identidade se a função não existir, por exemplo com `platform.sh` antigo).
2. Reescrever o heredoc para:
   - receber o arquivo de pares;
   - abri-lo com `encoding='utf-8'`;
   - tirar o mtime do caminho **misto**;
   - deduplicar pelo original e imprimir o **original** (a forma POSIX, que o bash entende);
   - aplicar o `reconfigure(newline='\n', encoding='utf-8')`.
3. Falha não silenciosa: guardar o exit code do Python. Se for ≠ 0, **ou** se a saída vier vazia com candidatos não vazios, chamar `tel_log_degraded "ordenacao por mtime falhou (rc=<n>) - fallback sort -u | head"` (apenas o rc, sem paths nem stderr) e aplicar o fallback que já existe (`sort -u | head -n "$MAX_SESSIONS"` sobre os originais).
4. Passo 2 (L169–181): normalizar `transcript_path="${transcript_path%$'\r'}"` antes do `[[ -f ]]` — **D3**.
5. Contar os caminhos não vazios descartados por `! -f` e, se a contagem for > 0, registrar **uma** linha `tel_log_degraded "N transcript(s) candidato(s) inexistente(s) apos ordenacao"` ao final do laço. Esse é o sinal que faltou no diagnóstico original.

**Arquivos a modificar**
- `.github/hooks/usage-telemetry/aggregate.sh` — Passos 1b e 2

**Verificação**
- Cenários 1–49 seguem passando (macOS/Linux sem regressão).
- Cenários 50–52 (Fase 5) passam.

---

### Fase 4 — `dod-gate/subagent-reviewer-start.sh` (D6)

**Objetivo**: mesmo padrão de escape JSON do `tel_json_escape`.
**Pré-requisitos**: nenhum (*paralelo às Fases 1–3*).

1. Na L74, trocar `print(json.dumps(sys.stdin.read()))` por leitura de stdin em UTF-8 (`buffer.read().decode('utf-8','replace')`) e `sys.stdout.write(json.dumps(...))`, sem newline.
2. Conferir que a resolução de `PYTHON_BIN` (L66+) já usa `onef_python` e ajustar se ainda não usar.

**Arquivos a modificar**
- `.github/hooks/dod-gate/subagent-reviewer-start.sh`

**Verificação**
- `bash .github/hooks/test-guards.sh` (se cobrir o dod-gate) passa. Execução manual com contexto contendo acentos produz JSON válido (`| jq empty`) sem `\r`.

---

### Fase 5 — Testes: portabilidade da suíte e reprodução do bug fora do Windows (D7)

**Objetivo**: reproduzir no macOS/Linux, de forma determinística, o defeito que só aparecia no Windows, e permitir rodar a suíte no Git Bash.
**Pré-requisitos**: Fases 1–3 (os cenários novos precisam falhar antes e passar depois).

1. `test-aggregate.sh`, topo: carregar `../lib/platform.sh` (com o guard `[[ -f ]] && source ... || true`) e resolver `TEST_PY="$(onef_python)"` (fallback: `command -v python3 || command -v python`). Trocar o SKIP de "python3 ausente" por "nenhum Python funcional". Substituir **todas** as chamadas `python3 -c` (L123, L1151, L1180, L1189, L1239, L1354, L1388, L1421, L1535) por `$TEST_PY -c`. O Cenário 48, que precisa do `python3` quebrado no PATH, continua resolvendo o Python real antes de alterar o PATH.
2. **Cenário 50 (windows-sim CRLF)**: cópia do arrange do Cenário 48 com dois stubs adicionais:
   - `python` que roda o Python real e converte o stdout para CRLF (`| awk '{printf "%s\r\n", $0}'`, preservando o exit code);
   - `cygpath` de identidade (aceita `-m`, `-u`, `-f`).

   Assert: a métrica é gerada com `totals.turns == 1` e `claims.json` com ≥ 1 turno. **Teste de controle**: confirmar localmente que o cenário falha sem as Fases 2–3 (registrar no PR).
3. **Cenário 51 (path com espaço)**: repo em `$FAKE_HOME/One Drive - Corp/Desktop/Novo Teste`, que reproduz o layout do OneDrive corporativo. Assert: hash resolvido e métrica gerada.
4. **Cenário 52 (falha da ordenação por mtime)**: stub `python` que sai com código 1 quando invocado como `python - <arquivo de pares> <N>` e delega todo o resto ao Python real. Assert: métrica ainda gerada (fallback) e `collector.log` contém "ordenacao por mtime falhou".
5. **Cenário 53 (`tel_json_escape` com stub CRLF)**: entrada `ação\r\n"x"`. A saída é exatamente o JSON ASCII esperado, sem `\r` final.
6. **Cenário 54 (sinal de transcript inexistente)**: lista ordenada com um caminho inexistente injetado (stub `python` que acrescenta uma linha falsa na saída). Assert: `collector.log` contém "transcript(s) candidato(s) inexistente(s)" e não contém o caminho literal (privacidade).

**Arquivos a modificar**
- `.github/hooks/usage-telemetry/test-aggregate.sh` — `TEST_PY` + cenários 50–54

**Verificação**
- `bash .github/hooks/usage-telemetry/test-aggregate.sh` → "Todos os cenários passaram." no macOS.
- `bash .github/hooks/usage-telemetry/test-install.sh` e `bash .github/hooks/lib/test-platform.sh` → sem regressão.

> Nota: os cenários "50/51" criados na máquina Windows **não** são aproveitados literalmente (estão no repo consumidor e nunca foram validados). A numeração aqui é a da fonte.

---

### Fase 6 — Documentação e versionamento

**Pré-requisitos**: Fases 1–5.

1. `README.md` (usage-telemetry), seção "Suporte a Windows (Git Bash)": incluir o sintoma ("`claims.json` com `turns` vazio e nenhuma métrica gerada"), a causa (CRLF/cp1252 do `python.exe` e paths POSIX em arquivo), como diagnosticar (`collector.log` agora registra a degradação) e a recomendação de rodar `1flow-sdlc update` para receber a correção.
2. `adr/0012-suporte-windows-e-lib-compartilhada.md`: seção **Adendo (2026-11, LBCO-1432)** com a regra "todo stdout de Python consumido pelo bash deve ser LF/UTF-8, e todo path enviado ao Python nativo, por argv ou arquivo, na forma mista; conversão de listas em lote".
3. `VERSION` (usage-telemetry): `usage-telemetry@v9` → `usage-telemetry@v10`. O Cenário 20 valida a fonte única.
4. `CHANGELOG.md`: entrada em Fixed descrevendo D1–D7, sem paths de usuário.

**Verificação**
- O Cenário 20 passa com a nova versão. Links relativos válidos.

---

### Fase 7 — Validação real no Windows

**Pré-requisitos**: Fases 1–6 commitadas e pacote do CLI gerado a partir desta branch.

1. No repo consumidor `NovoTeste` (Windows): descartar as edições locais nos 3 arquivos de `usage-telemetry` (e o `teste4.json` gerado durante o diagnóstico, se o usuário não quiser mantê-lo) e rodar `1flow-sdlc update --target .`.
2. Rodar `bash .github/hooks/usage-telemetry/aggregate.sh` no Git Bash e conferir:
   - `~/.1flow/telemetry/claims.json` com `turns` não vazio;
   - `.1flow/metrics/<slug>.json` gerado, sem BOM e sem CR;
   - nenhuma linha nova de degradação inesperada em `collector.log`.
3. Rodar `bash .github/hooks/usage-telemetry/test-aggregate.sh` no Git Bash: a suíte **não trava** no Cenário 4 e termina com sucesso.
4. Medir o tempo do `aggregate.sh` (`time`) antes e depois para confirmar que a conversão em lote não piorou o pre-commit.

**Verificação**
- As 4 evidências acima registradas na descrição do PR (sem paths pessoais).

---

### Fase Final — Validação DoD ⚠️ OBRIGATÓRIA

1. Concluídas todas as fases acima, invocar **obrigatoriamente**:
   ```
   @fiserv-dod Valide o DoD desta tarefa: Telemetria no Windows — CRLF do Python e paths
   ```
   Ou usar o botão **✅ Validate DoD** no agente `fiserv-plan`.
2. Aguardar decisão **APROVADO ✅**. Sem aprovação, a tarefa não está concluída.
3. Se **BLOQUEADO ❌**: corrigir os itens apontados e re-invocar `@fiserv-dod`.

---

## Rastreabilidade e Estratégia de Testes

| Requisito / critério de aceite | Fase / arquivos | Nível e cenário de teste | Comando / evidência esperada |
|-------------------------------|----------------|-------------------------|-----------------------------|
| R1 — `storage_root` e `repo_root` normalizados de forma simétrica (D1) | F2 / `common.sh` | Integração: Cenários 7, 51 | `test-aggregate.sh` verde |
| R2 — saída de Python sem CR no Windows (D3, D4, D5) | F2, F3 / `common.sh`, `aggregate.sh` | Integração: Cenário 50 (stub CRLF) | Métrica com `turns == 1` |
| R3 — ordenação por mtime real com paths POSIX no Windows (D2) | F1, F3 / `platform.sh`, `aggregate.sh` | Unitário: `test-platform.sh` (lote); integração: Cenário 50 | Pares corretos e 1 invocação de `cygpath` |
| R4 — falhas deixam de ser silenciosas | F3 / `aggregate.sh` | Integração: Cenários 52, 54 | Mensagens em `collector.log`, sem path literal |
| R5 — escape JSON em UTF-8, sem CR (D6) | F2, F4 / `common.sh`, `subagent-reviewer-start.sh` | Unitário: Cenário 53; manual no dod-gate | Saída idêntica ao esperado; `jq empty` OK |
| R6 — suíte executável no Windows (D7) | F5 / `test-aggregate.sh` | Execução real (F7) | Suíte termina no Git Bash |
| R7 — sem regressão em macOS/Linux | Todas | Cenários 1–49, `test-platform.sh`, `test-install.sh` | Todos verdes |
| R8 — performance do pre-commit preservada | F1, F3 | Medição manual (F7) | Tempo ≤ baseline |

---

## Definition of Done (DoD)

| # | Critério | Aplicável? | Como verificar |
|---|----------|------------|----------------|
| 1 | Cobertura ≥ 90% | ✅ (adaptado a shell) | Todas as funções e ramos alterados (D1–D7, incluindo os fallbacks) exercitados pelos cenários 50–54 e `test-platform.sh`. Sem ferramenta de cobertura de bash no repo, a evidência é a matriz da rastreabilidade |
| 2 | Segurança | ✅ sempre | `@fiserv-security`: GR-SEC-01..07, foco em privacidade do `collector.log` e ausência de `eval`/interpolação |
| 3 | Resiliência | N/A | Sem integração externa. Fail-open validado pelos Cenários 52/54 |
| 4 | OpenAPI | N/A | Sem endpoint |
| 5 | Code Review | ✅ sempre | `@fiserv-reviewer`: zero [BLOCKING] |
| 6 | TechDocs | ✅ sempre | `@fiserv-techdocs`: README usage-telemetry e adendo ADR-0012 |

> ⚠️ **Gate obrigatório**: ao concluir todas as fases, execute a **Fase Final — Validação DoD** acima ou use o botão **✅ Validate DoD**.
> A tarefa **NÃO está concluída** sem aprovação **APROVADO ✅** do `fiserv-dod`.

---

## TechDocs

**Feature slug**: `usage-telemetry-windows-crlf`
**O que documentar**:
- Sintoma, causa e diagnóstico da falha silenciosa no Windows
- Regra de fronteira bash ↔ Python (paths mistos na entrada; LF/UTF-8 na saída)
- Novas mensagens de degradação em `collector.log`
- Nenhuma variável de ambiente nova

**Arquivo principal**: `.github/hooks/usage-telemetry/README.md` (seção Windows) + adendo ADR-0012
**Atualizar também**: `CHANGELOG.md`

---

## Riscos e Guardrails

| Item | Detalhe |
|------|---------|
| Guardrails aplicáveis | GR-SEC-01, GR-SEC-03 (logs sem paths de usuário), ADR-0011, ADR-0012 |
| ADR necessário | Não. Adendo ao ADR-0012 (usage-telemetry) |
| Escalação | Nenhuma obrigatória. `fiserv-security` no DoD |
| SLO impact | Baixo: afeta só a coleta local. Melhora a disponibilidade da telemetria no Windows |
| Risco: Python < 3.7 sem `reconfigure` | Mitigado com `try/except` mais o strip de `\r` no consumidor |
| Risco: `cygpath -f` divergir em contagem de linhas | Mitigado com fallback por item (Fase 1) |
| Risco: correções locais no `NovoTeste` sobrescritas pelo update | Esperado. Fase 7 orienta descartar e reinstalar |
| Risco: `claims.json` vazio histórico | Recuperado na próxima rodada pela janela merge-base (ADR-0009). Turnos anteriores ao nascimento da branch continuam não reivindicáveis (comportamento correto) |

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

- **Incluído**: D1–D7, helper em lote em `platform.sh`, cenários 50–54, portabilidade da suíte, docs, VERSION, CHANGELOG e validação real no Windows.
- **Excluído deliberadamente**: diagnóstico de CRLF do Python no `1flow-sdlc doctor` (`app/src/doctor`), que pode virar melhoria futura. Também ficam de fora os arquivos `index.html` e `.github/**` pendentes no `NovoTeste`, que não estão relacionados a esta correção.
- **Suposições**:
  - O bash do MSYS2 remove CR em `$(...)`, o que explica por que D4 não apareceu no diagnóstico. O plano não depende disso.
  - O Python do Windows em uso é ≥ 3.7.
