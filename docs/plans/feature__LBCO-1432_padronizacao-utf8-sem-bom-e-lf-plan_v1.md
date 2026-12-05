# Plano: Padronização UTF-8 sem BOM e LF

> JSONs do DoD (`docs/reports/dod/*.json`) e da telemetria (`.1flow/metrics/*.json`) estão sendo gerados com BOM (e potencialmente CRLF) em máquinas Windows, o que quebra parsers da plataforma e do próprio framework (`jq`, `json.loads`). A abordagem é defesa em camadas: escrita segura nos writers, normalização automática no pre-commit, leitores tolerantes, bloco gerenciado no `.gitattributes` dos repos consumidores, checks no `doctor` e no CI e instrução explícita aos agentes.

**Branch**: `feature/LBCO-1432` | **Data**: 2026-11-12 | **Requisito/Spec**: Jira LBCO-1432 — "Analise e ajuste de BOM no framework" (sem descrição) + relato do usuário
**Classificação de Risco**: 🟡 Médio (muda comportamento de hook de pre-commit e passa a escrever arquivo na raiz do repo consumidor)
**ADR necessário**: Sim — `docs/adr/0011-normalizacao-utf8-sem-bom-e-lf.md`
**Task Context**: Jira ao vivo `LBCO-1432` (Nível — consulta live, sem arquivo local)
**Arquivo do plano**: `docs/plans/feature__LBCO-1432_padronizacao-utf8-sem-bom-e-lf-plan_v1.md` (repo onefiserv-flow-framework)

---

## Contexto Técnico

| Aspecto | Situação / decisão | Evidência ou pendência |
|---------|-------------------|-----------------------|
| Linguagem e versão | Bash (hooks/CI), jq, Python 3 embutido em shell, TypeScript/Node ≥ 18 (CLI `1flow-sdlc`) | `.github/hooks/**`, `ci-hooks/*.sh`, `app/package.json` |
| Dependências principais | Nenhuma nova. Somente utilitários POSIX (`head`, `od`, `tail`, `tr`) e Node `fs/promises` | — |
| Persistência | Arquivos versionados: `.1flow/metrics/<branch-slug>.json` (hook) e `docs/reports/dod/<branch_slug>.json` (agente `fiserv-dod`) | `lib/common.sh` `tel_atomic_write` (L478-489); `fiserv-dod.agent.md` L276-292 |
| Testes e ferramentas | Vitest (`cd app && npm test`); testes shell standalone | `app/tests/*.test.ts`; `.github/hooks/usage-telemetry/test-aggregate.sh`; `ci-hooks/tests/test-telemetry-evidence-check.sh` |
| Plataforma e tipo de projeto | Framework de governança distribuído via CLI npm; hooks rodam em macOS/Linux e Windows (Git Bash) | `app/src/copy/copyEngine.ts` (copia binária, sem transformação) |
| Metas de performance | Normalizador de pre-commit restrito aos arquivos staged dos dois globs — custo desprezível | N/A — sem SLO |
| Restrições | Portável (BSD/GNU/MSYS); fail-open em hooks; não reescrever conteúdo do usuário fora do bloco gerenciado | relato do usuário / ADR-0009 |
| Escala e escopo | Repos consumidores do framework + este repo | — |

**Causas prováveis observadas/inferidas** (a confirmar na implementação):
- DoD JSON: criado pelo agente; em Windows, escrita via PowerShell 5.1 (`Out-File`/`Set-Content -Encoding UTF8`/`>`) gera BOM; criação via editor herda `files.eol=auto` (CRLF) e eventual `files.encoding=utf8bom` do usuário.
- Telemetria: `jq.exe` no Windows emite CRLF por padrão; conteúdo capturado via `$(...)` em Git Bash preserva `\r`; arquivo editado/salvo manualmente pode ganhar BOM.
- Agravante: `aggregate.sh` L303-310 descarta e **recria** o arquivo de métricas se `jq empty` falhar — um BOM hoje provoca **perda do histórico** de `blocks[]`.
- `load_json_tolerant` (`lib/common.sh` L574-580) abre com `encoding='utf-8'`, que não remove BOM (ex.: `.code-workspace` salvo com BOM no Windows quebra a resolução de workspaceStorage).
- **`.gitattributes` não remove BOM** — resolve apenas EOL. BOM exige tratamento nos writers/normalizador.

## Verificação de Governança

| Gate / padrão aplicável | Evidência antes do design | Resultado após o design | Ação necessária |
|------------------------|---------------------------|-------------------------|-----------------|
| GR-SEC-01 (secrets) | Nenhum secret envolvido | Conforme | — |
| GR-SEC-03 (PII/PCI em logs) | Logs do normalizador citam apenas caminho de arquivo do framework | Conforme | Não logar conteúdo do arquivo (F3) |
| GR-OPS-07 (logging estruturado) | Hooks usam `tel_log_degraded` | Conforme | Reusar padrão existente (F2/F3) |
| GR-OPS-01 (OpenAPI) | Sem endpoint | N/A — sem API | — |
| GR-OPS-03 (resiliência) | Sem integração externa | N/A — sem integração | — |
| Fail-open de hooks (ADR-0002/0009) | Hooks de telemetria nunca bloqueiam | Conforme — normalizador sempre `exit 0` | F3 |
| Não sobrescrever conteúdo do usuário | Copy engine só escreve em `.github/` | Conforme com ressalva — escrita só dentro de bloco delimitado no `.gitattributes` | ADR-0011 (F1) |

## Arquitetura da Solução

**Mudança arquitetural**: Sim — novo passo na cadeia de pre-commit e o CLI passa a gerenciar um bloco fora de `.github/` (raiz `.gitattributes`).
**Arquitetura atual**: writers (`tel_atomic_write`, agente `fiserv-dod`) gravam sem garantia de encoding/EOL; dispatcher `.github/hooks/pre-commit-dispatcher.sh` executa `pre-commit.d/10-usage-telemetry.sh` e `20-dod-gate.sh`; leitores (`aggregate.sh`, `pre-commit-step.sh`, `telemetry-evidence-check.sh`, Python em `lib/common.sh`) assumem UTF-8 puro; CLI (`init`, `update --target`, `doctor`) só lida com `.github/` e a cadeia de hooks.
**Arquitetura proposta**: 4 camadas independentes — (1) prevenção nos writers; (2) normalização automática no commit; (3) tolerância nos leitores; (4) detecção (`doctor`/CI) + política Git de EOL via bloco gerenciado.

| Componente / módulo | Responsabilidade | Alteração planejada | Interfaces / dependências |
|---------------------|------------------|---------------------|---------------------------|
| `.github/hooks/usage-telemetry/lib/common.sh` | Escrita/leitura da telemetria | alterado — `tel_atomic_write` remove BOM e `\r`; novo `tel_read_json_file`; Python com `utf-8-sig` | `aggregate.sh`, `pre-commit-step.sh` |
| `.github/hooks/json-normalize/normalize.sh` | Normalizar JSON staged do framework (BOM/CRLF) e re-stage | novo | `git`, utilitários POSIX, `jq` opcional |
| `.github/hooks/pre-commit.d/15-normalize-1flow-json.sh` | Delegar ao normalizador (padrão do `20-dod-gate.sh`) | novo | dispatcher |
| `app/src/gitattributes/managedBlock.ts` | Criar/atualizar/verificar bloco `1flow-sdlc` no `.gitattributes` raiz | novo | `init`, `update --target`, `doctor` |
| `app/src/encoding/scanEncoding.ts` | Detectar/corrigir BOM/CRLF em JSON do framework e CRLF em `.sh` de hooks | novo | `doctor` (`--fix`) |
| `app/src/cli/index.ts`, `app/src/update/runLocalUpdate.ts`, `app/src/doctor/runDoctor.ts` | Orquestração | alterado — chamam os módulos acima | `--check`/`--fix`/`--json` |
| `ci-hooks/telemetry-evidence-check.sh` | Gate de CI | alterado — BOM reprova, CRLF avisa | `.1flow/metrics/*.json`, `docs/reports/dod/*.json` |
| `.github/agents/fiserv-dod.agent.md`, `.github/instructions/ai-usage-telemetry.instructions.md` | Contrato do agente | alterado — regra "UTF-8 sem BOM + LF" | — |
| `app/manifest/assets-manifest.json` | Distribuição | alterado — `hooks/json-normalize` + `pre-commit.d/15-*` como dependências de `hooks/usage-telemetry` e `hooks/dod-gate` | resolveSelection |

**Fluxos e contratos**: commit → dispatcher → `10-usage-telemetry` (grava métricas já sanitizadas e faz `git add`) → `15-normalize-1flow-json` (varre staged `.1flow/metrics/*.json` e `docs/reports/dod/*.json`; remove BOM/CR; `git add` somente se o arquivo não tiver alterações unstaged; caso contrário, apenas avisa) → `20-dod-gate`. Formato dos JSON inalterado (schemas intactos).
**Aspectos transversais**: fail-open em todo o caminho de hook; nenhum conteúdo de arquivo em log; CI é o ponto de bloqueio (BOM).
**Compatibilidade e transição**: arquivos existentes com BOM passam a ser lidos (leitores tolerantes) e corrigidos no próximo commit/`doctor --fix`. Ao adicionar o bloco `.gitattributes`, arquivos já commitados com CRLF nos paths cobertos aparecem como alterados após `git add --renormalize`; documentar. Rollback: remover bloco entre marcadores e o passo `15-*`; nenhuma migração de dados.
**Decisões e alternativas**: escolhido bloco gerenciado na raiz (vs. `.gitattributes` aninhados — não cobririam `docs/reports/dod/` sem criar arquivos em diretórios do usuário; vs. só documentar — não preventivo). Normalizador corrige e re-stage (vs. bloquear — atrito desnecessário para problema mecânico). Registrar em ADR-0011.

### Diagrama de Arquitetura

```mermaid
flowchart LR
    agent["Agente fiserv-dod<br/>(regra UTF-8 sem BOM + LF)"] -->|"cria"| dod[("docs/reports/dod/*.json")]
    agg["aggregate.sh<br/>tel_atomic_write sanitiza"] -->|"grava + git add"| met[("·1flow/metrics/*.json")]
    subgraph precommit["pre-commit-dispatcher.sh"]
      t10["10-usage-telemetry"] --> n15["15-normalize-1flow-json (NOVO)"] --> d20["20-dod-gate"]
    end
    t10 --> agg
    n15 -->|"remove BOM/CR + re-stage"| dod
    n15 -->|"remove BOM/CR + re-stage"| met
    cli["1flow-sdlc init / update / doctor"] -->|"bloco gerenciado (NOVO)"| ga[(".gitattributes raiz")]
    cli -->|"scan/fix BOM-CRLF (NOVO)"| dod
    cli -->|"scan/fix BOM-CRLF (NOVO)"| met
    ga -->|"eol=lf no index/checkout"| git[("Repositório Git")]
    ci["CI telemetry-evidence-check.sh"] -->|"BOM = reprova / CRLF = aviso"| git
    git -->|"leitura"| platform["Plataforma 1Flow (backend já remove BOM)"]
```

**Delta arquitetural**: adicionados o passo `15-normalize-1flow-json`, o módulo de bloco gerenciado e o scanner de encoding no CLI; alterados writer/leitores da telemetria, gate de CI e contrato do agente DoD; preservados dispatcher, ordem 10/20, schemas JSON e copy engine.

## Estrutura do Projeto

```text
onefiserv-flow-framework/
├── .gitattributes                                   # novo — política LF do próprio framework
├── .github/
│   ├── agents/fiserv-dod.agent.md                   # alterado — regra de encoding na persistência
│   ├── instructions/ai-usage-telemetry.instructions.md # alterado — nota curta de encoding
│   └── hooks/
│       ├── pre-commit-dispatcher.sh                 # alterado — comentário de ordem (10/15/20)
│       ├── pre-commit.d/15-normalize-1flow-json.sh  # novo — delega ao normalizador
│       ├── json-normalize/
│       │   ├── normalize.sh                         # novo — lógica de normalização
│       │   ├── test-normalize.sh                    # novo — testes shell
│       │   └── README.md                            # novo — uso e bypass
│       └── usage-telemetry/
│           ├── lib/common.sh                        # alterado — sanitização + utf-8-sig
│           ├── aggregate.sh                         # alterado — leitura via tel_read_json_file
│           ├── pre-commit-step.sh                   # alterado — leitura via tel_read_json_file
│           ├── test-aggregate.sh                    # alterado — cenários BOM/CRLF
│           └── README.md                            # alterado — seção encoding
├── app/
│   ├── manifest/assets-manifest.json                # alterado — dependências do normalizador
│   ├── src/
│   │   ├── gitattributes/managedBlock.ts            # novo
│   │   ├── encoding/scanEncoding.ts                 # novo
│   │   ├── cli/index.ts                             # alterado — init aplica bloco
│   │   ├── update/runLocalUpdate.ts                 # alterado — check/repair do bloco
│   │   └── doctor/runDoctor.ts                      # alterado — check/fix encoding + bloco
│   ├── tests/
│   │   ├── gitattributesManagedBlock.test.ts        # novo
│   │   ├── scanEncoding.test.ts                     # novo
│   │   ├── runDoctor.test.ts                        # alterado
│   │   ├── runLocalUpdate.test.ts                   # alterado
│   │   └── manifestIntegrity.test.ts                # alterado — dependências novas
│   └── docs/Install-doc.md                          # alterado — bloco gerenciado e renormalize
├── ci-hooks/
│   ├── telemetry-evidence-check.sh                  # alterado
│   └── tests/test-telemetry-evidence-check.sh       # alterado — cenários BOM/CRLF
├── docs/adr/0011-normalizacao-utf8-sem-bom-e-lf.md  # novo
└── CHANGELOG.md                                     # alterado
```

**Decisão de estrutura**: normalizador em diretório próprio (`hooks/json-normalize/`) porque é compartilhado por telemetria e DoD; o `pre-commit.d/` contém apenas o delegador (o dispatcher executa todo `*.sh` dali — testes não podem morar nele). Módulos TS novos seguem o padrão um-diretório-por-capacidade de `app/src/`.
**Artefatos do plano**: `/memories/session/plan.md` e `docs/plans/feature__LBCO-1432_padronizacao-utf8-sem-bom-e-lf-plan_v1.md`.

## Controle de Complexidade

| Complexidade / desvio | Por que é necessário | Alternativa mais simples rejeitada e motivo | ADR / aprovação necessária |
|----------------------|----------------------|--------------------------------------------|----------------------------|
| CLI escreve fora de `.github/` (raiz `.gitattributes`) | Única forma de impor EOL para `.1flow/` e `docs/reports/dod/` | `.gitattributes` aninhados — exigiriam criar arquivos em diretórios do usuário e não cobrem tudo | ADR-0011 |
| Normalizador re-stage automático | Corrige problema mecânico sem atrito | Bloquear commit — atrito; avisar — não corrige | ADR-0011 |

## Fases de Implementação

### Fase 1 — Política do próprio framework + ADR

**Objetivo e critérios de aceite atendidos**: CA-05 (repo do framework com LF garantido) e registro da decisão.
**Pré-requisitos**: nenhum (paralelo com F2).

1. Criar `.gitattributes` na raiz: `* text=auto eol=lf`; `*.sh`, `*.json`, `*.md`, `*.jq`, `*.yml`, `*.ts` como `text eol=lf`; extensões binárias usuais (`*.png`, `*.jpg`, `*.pdf`, `*.docx`, `*.xlsx`, `*.zip`) como `binary`.
2. Rodar `git add --renormalize .` e avaliar o diff; se houver arquivos convertidos, commitá-los em commit isolado (`chore: renormalize line endings`).
3. Criar `docs/adr/0011-normalizacao-utf8-sem-bom-e-lf.md` (contexto Windows, camadas, bloco gerenciado, alternativas rejeitadas, limitação: `.gitattributes` não trata BOM).

**Arquivos a modificar**
- `.gitattributes` — novo
- `docs/adr/0011-normalizacao-utf8-sem-bom-e-lf.md` — novo

**Verificação**
- `git ls-files --eol | grep -v 'i/lf' | grep -v 'i/-text'` → vazio.
- `git check-attr -a -- .github/hooks/pre-commit-dispatcher.sh` → `text: set`, `eol: lf`.

---

### Fase 2 — Telemetria: escrita segura e leitura tolerante

**Objetivo e critérios de aceite atendidos**: CA-01 (métricas nunca gravadas com BOM/CRLF), CA-03 (métricas legadas com BOM não são recriadas/perdidas).
**Pré-requisitos**: nenhum (paralelo com F1).

1. `lib/common.sh` `tel_atomic_write`: remover BOM inicial e todo `\r` do conteúdo antes de gravar (expansão de parâmetro bash — sem dependências; JSON válido nunca contém `\r` literal).
2. `lib/common.sh`: novo `tel_read_json_file <arquivo>` que imprime o conteúdo sem BOM e sem `\r` (base para validação e leitura).
3. `aggregate.sh` L303-310: validar/carregar `PREV_METRICS` via `tel_read_json_file` (`jq empty` sobre o conteúdo sanitizado) — elimina a recriação indevida (*depende do passo 2*).
4. `pre-commit-step.sh` ~L69: mesma troca para a leitura do arquivo de métricas (*depende do passo 2*).
5. Python embutido em `lib/common.sh`: `load_json_tolerant` (L574) e o leitor de transcript (~L900) abrem com `encoding='utf-8-sig'`.
6. `test-aggregate.sh`: cenários (a) métrica anterior com BOM é preservada e regravada sem BOM; (b) métrica anterior com CRLF regravada com LF; (c) `.code-workspace` com BOM resolvido corretamente.

**Arquivos a modificar**
- `.github/hooks/usage-telemetry/lib/common.sh`, `aggregate.sh`, `pre-commit-step.sh`, `test-aggregate.sh`

**Verificação**
- `bash .github/hooks/usage-telemetry/test-aggregate.sh` → todos os cenários (novos e existentes) passam.
- Arquivo gerado: `head -c 3 <metrics> | od -An -tx1` ≠ `ef bb bf` e `grep -c $'\r'` = 0.

---

### Fase 3 — Normalizador de pre-commit (DoD + telemetria)

**Objetivo e critérios de aceite atendidos**: CA-02 (nenhum JSON do framework commitado com BOM/CRLF, inclusive o do DoD).
**Pré-requisitos**: F2 (ordem 10 → 15 depende de a telemetria já ter feito `git add`).

1. `hooks/json-normalize/normalize.sh`: listar staged (`git diff --cached --name-only --diff-filter=ACM -z`) nos globs `.1flow/metrics/*.json` e `docs/reports/dod/*.json`; detectar BOM (3 primeiros bytes) e CR (`LC_ALL=C`); corrigir via arquivo temporário + `mv` (portável BSD/GNU/MSYS, sem `sed -i`); se `jq` disponível, validar resultado e, se inválido, restaurar original e avisar.
2. Re-stage (`git add -- <arquivo>`) **somente** se não houver alterações unstaged no arquivo (`git diff --quiet -- <arquivo>`); caso contrário, não altera e emite aviso orientando `1flow-sdlc doctor --fix`.
3. Sempre `exit 0`; mensagens via stderr citando apenas o caminho; bypass por `SKIP_1FLOW_JSON_NORMALIZE=true`.
4. `pre-commit.d/15-normalize-1flow-json.sh`: delegador no padrão de `20-dod-gate.sh`; atualizar comentário de ordem em `pre-commit-dispatcher.sh`.
5. `app/manifest/assets-manifest.json`: adicionar `hooks/json-normalize` e `hooks/pre-commit.d/15-normalize-1flow-json.sh` às dependências de `hooks/usage-telemetry` e `hooks/dod-gate`.
6. `hooks/json-normalize/test-normalize.sh`: repo git temporário cobrindo BOM, CRLF, BOM+CRLF, arquivo limpo (não toca), parcialmente staged (não re-stage), JSON inválido (restaura), arquivo fora dos globs (ignora), bypass.
7. `hooks/json-normalize/README.md`: comportamento, bypass, limitações.

**Arquivos a modificar**
- `.github/hooks/json-normalize/{normalize.sh,test-normalize.sh,README.md}` — novos
- `.github/hooks/pre-commit.d/15-normalize-1flow-json.sh` — novo (executável)
- `.github/hooks/pre-commit-dispatcher.sh` — comentário
- `app/manifest/assets-manifest.json`

**Verificação**
- `bash .github/hooks/json-normalize/test-normalize.sh` → todos passam (macOS e Linux; Windows Git Bash validação manual).
- `cd app && npm test -- manifestIntegrity resolveSelection` → dependências resolvidas.

---

### Fase 4 — CLI: bloco gerenciado `.gitattributes` e scan de encoding

**Objetivo e critérios de aceite atendidos**: CA-04 (repos consumidores recebem política LF sem perder conteúdo próprio), CA-06 (`doctor` detecta e corrige).
**Pré-requisitos**: F1 (ADR); paralelo com F3.

1. `app/src/gitattributes/managedBlock.ts`: `ensureGitattributesBlock(targetRoot, { checkOnly })` retornando status `created | updated | unchanged | missing | outdated | error`. Bloco delimitado por marcadores, anexado ao final (prevalece sobre regras anteriores do usuário), idempotente, preserva todo conteúdo fora dos marcadores, grava UTF-8 sem BOM. Padrões do bloco:
   ```text
   # >>> 1flow-sdlc (gerenciado pelo 1flow-sdlc — não editar entre os marcadores) >>>
   .github/agents/** text=auto eol=lf
   .github/instructions/** text=auto eol=lf
   .github/skills/** text=auto eol=lf
   .github/prompts/** text=auto eol=lf
   .github/templates/** text=auto eol=lf
   .github/hooks/** text=auto eol=lf
   .github/hooks/**/*.sh text eol=lf
   .1flow/** text=auto eol=lf
   docs/reports/dod/*.json text eol=lf
   # <<< 1flow-sdlc <<<
   ```
2. `app/src/encoding/scanEncoding.ts`: varrer `docs/reports/dod/*.json`, `.1flow/metrics/*.json` (BOM e CRLF) e `.github/hooks/**/*.sh` (CRLF); modo `fix` regrava sem BOM/CR (Node `fs` com `utf8`).
3. `cli/index.ts` (init, após cópia, fora de `--dry-run`): aplicar bloco; falha vira aviso (assets preservados), espelhando tratamento dos hooks.
4. `update/runLocalUpdate.ts`: incluir `gitattributes` no resultado (`--check` verifica; sem `--check` repara) e compor `ok`; aplicar quando houver recibo de instalação/assets 1Flow. Isso faz o `hooks-preflight` dos agentes reparar o bloco automaticamente.
5. `doctor/runDoctor.ts`: novos itens "Bloco .gitattributes 1Flow" e "Encoding de artefatos 1Flow" (BOM em JSON ou CRLF em `.sh` → falha; CRLF em JSON → apenas detalhe); `--fix` aplica bloco + correção; `--json` expõe os itens.
6. Testes: `gitattributesManagedBlock.test.ts` (ausente → cria; com conteúdo do usuário → anexa; 2ª execução → `unchanged`; bloco desatualizado → `updated`; arquivo do usuário com CRLF/BOM preservado fora do bloco; `checkOnly` não escreve); `scanEncoding.test.ts`; ajustes em `runDoctor.test.ts`, `runLocalUpdate.test.ts` e `cliCommandsIntegration.test.ts`.

**Arquivos a modificar**
- `app/src/gitattributes/managedBlock.ts`, `app/src/encoding/scanEncoding.ts` — novos
- `app/src/cli/index.ts`, `app/src/update/runLocalUpdate.ts`, `app/src/doctor/runDoctor.ts`
- `app/tests/*` listados

**Verificação**
- `cd app && npm test` → verde; cobertura do delta ≥ 90% (`npx vitest run --coverage`).
- Manual: `1flow-sdlc init` em repo vazio e em repo com `.gitattributes` próprio; `1flow-sdlc update --target . --check --json` antes/depois; `1flow-sdlc doctor --fix` com JSON contendo BOM.

---

### Fase 5 — Gate de CI

**Objetivo e critérios de aceite atendidos**: CA-07 (merge request com JSON do framework contendo BOM é reprovado).
**Pré-requisitos**: nenhum (paralelo com F3/F4).

1. `ci-hooks/telemetry-evidence-check.sh`: para arquivos alterados em `.1flow/metrics/*.json` e `docs/reports/dod/*.json`, BOM → REPROVADO com instrução (`1flow-sdlc doctor --fix`); CRLF → aviso não bloqueante.
2. `ci-hooks/tests/test-telemetry-evidence-check.sh`: cenários BOM (reprova), CRLF (aviso, passa), limpo (passa).

**Arquivos a modificar**
- `ci-hooks/telemetry-evidence-check.sh`, `ci-hooks/tests/test-telemetry-evidence-check.sh`

**Verificação**
- `bash ci-hooks/tests/test-telemetry-evidence-check.sh` → todos passam.

---

### Fase 6 — Contrato dos agentes e documentação

**Objetivo e critérios de aceite atendidos**: CA-08 (agentes instruídos a gravar UTF-8 sem BOM + LF).
**Pré-requisitos**: F3/F4 (referenciar comandos reais).

1. `fiserv-dod.agent.md` (seção "Persistência obrigatória em arquivo"): gravar o JSON com a ferramenta de criação/edição de arquivo do editor, em UTF-8 **sem BOM** e LF; proibido gerar via redirecionamento/`Out-File`/`Set-Content` do PowerShell; o pre-commit normaliza como rede de segurança.
2. `ai-usage-telemetry.instructions.md`: nota curta — `.1flow/metrics/*.json` não deve ser editado manualmente; se for, UTF-8 sem BOM e LF (sem expandir tokens desta instrução `applyTo: "**"`).
3. `usage-telemetry/README.md`, `app/docs/Install-doc.md`: bloco gerenciado, `git add --renormalize .` após a primeira instalação, bypass do normalizador.
4. `CHANGELOG.md`: entrada da feature.

**Arquivos a modificar**
- `.github/agents/fiserv-dod.agent.md`, `.github/instructions/ai-usage-telemetry.instructions.md`, `.github/hooks/usage-telemetry/README.md`, `app/docs/Install-doc.md`, `CHANGELOG.md`

**Verificação**
- `cd app && npm test -- frontmatter` → frontmatter dos agentes/instruções válido.
- Manual em Windows: `@fiserv-dod` gera `docs/reports/dod/<slug>.json` sem BOM (`Format-Hex` primeiros bytes ≠ `EF BB BF`).

---

### Fase Final — Validação DoD ⚠️ OBRIGATÓRIA

1. Concluídas todas as fases acima, invocar **obrigatoriamente**:
   ```
   @fiserv-dod Valide o DoD desta tarefa: Padronização UTF-8 sem BOM e LF
   ```
   Ou usar o botão **✅ Validate DoD** no agente `fiserv-plan`.
2. Aguardar decisão **APROVADO ✅** — sem aprovação, a tarefa não está concluída
3. Se **BLOQUEADO ❌**: corrigir os itens apontados e re-invocar `@fiserv-dod`

---

## Rastreabilidade e Estratégia de Testes

| Requisito / critério de aceite | Fase / arquivos | Nível e cenário de teste | Comando / evidência esperada |
|-------------------------------|----------------|-------------------------|-----------------------------|
| CA-01 métricas gravadas sem BOM/CRLF | F2 `lib/common.sh` | Shell — conteúdo com BOM/CR passado ao writer | `test-aggregate.sh` verde |
| CA-02 JSON do DoD/telemetria commitado sem BOM/CRLF | F3 `json-normalize/` | Shell — BOM, CRLF, misto, parcial, inválido, bypass | `test-normalize.sh` verde |
| CA-03 métricas legadas com BOM não perdem histórico | F2 `aggregate.sh` | Shell — regressão de `blocks[]` preservado | `test-aggregate.sh` verde |
| CA-04 bloco `.gitattributes` idempotente e não destrutivo | F4 `managedBlock.ts` | Unitário Vitest | `npm test` verde |
| CA-05 repo do framework em LF | F1 `.gitattributes` | Verificação Git | `git ls-files --eol` sem `i/crlf` |
| CA-06 `doctor` detecta/corrige | F4 `runDoctor.ts`, `scanEncoding.ts` | Unitário + integração CLI | `npm test` verde; `doctor --fix` corrige |
| CA-07 CI reprova BOM | F5 | Shell | `test-telemetry-evidence-check.sh` verde |
| CA-08 agente DoD grava UTF-8 sem BOM | F6 | Manual Windows | bytes iniciais ≠ `EF BB BF` |
| Regressão: comportamento existente preservado | todas | Suítes completas | `cd app && npm test`; todos os `test-*.sh` |

---

## Definition of Done (DoD)

| # | Critério | Aplicável? | Como verificar |
|---|----------|------------|----------------|
| 1 | Cobertura ≥ 90% | ✅ | `cd app && npx vitest run --coverage` — delta ≥ 90%; testes shell para hooks/CI |
| 2 | Segurança | ✅ sempre | `@fiserv-security` — GR-SEC-01..07 (sem conteúdo de arquivo em log; escrita restrita a paths do framework) |
| 3 | Resiliência | N/A | Sem integração externa — fail-open dos hooks validado em teste |
| 4 | OpenAPI | N/A | Sem endpoint |
| 5 | Code Review | ✅ sempre | `@fiserv-reviewer` — zero [BLOCKING] |
| 6 | TechDocs | ✅ sempre | `@fiserv-techdocs` — `docs/encoding-normalization/README.md` |

> ⚠️ **Gate obrigatório**: ao concluir todas as fases, execute a **Fase Final — Validação DoD** acima ou use o botão **✅ Validate DoD**.
> A tarefa **NÃO está concluída** sem aprovação **APROVADO ✅** do `fiserv-dod`.

---

## TechDocs

**Feature slug**: `encoding-normalization`
**O que documentar**:
- Problema (BOM/CRLF em Windows) e as 4 camadas de proteção
- Bloco gerenciado do `.gitattributes` (padrões, marcadores, como remover, `git add --renormalize .`)
- Normalizador de pre-commit (escopo, re-stage, bypass `SKIP_1FLOW_JSON_NORMALIZE`)
- Novos itens do `doctor` e do `update --check --json`
- ADR-0011

**Arquivo principal**: `docs/encoding-normalization/README.md`
**Atualizar também**: `docs/index.md` e `mkdocs.yml` nav (se existirem)

> Após a implementação: **📄 Generate TechDocs** (botão acima)

---

## Riscos e Guardrails

| Item | Detalhe |
|------|---------|
| Guardrails aplicáveis | GR-SEC-01, GR-SEC-03, GR-OPS-07 |
| ADR necessário | Sim — `docs/adr/0011-normalizacao-utf8-sem-bom-e-lf.md` |
| Escalação | nenhuma (code review reforçado) |
| SLO impact | Baixo — protege a ingestão da plataforma; sem impacto em runtime de serviços |
| Risco: `hooks-preflight` passa a alterar `.gitattributes` do usuário | Mitigado: só dentro dos marcadores, idempotente, documentado; aparece como mudança local revisável |
| Risco: renormalização gera diff grande no primeiro commit | Mitigado: escopo restrito a paths do framework; guia de `--renormalize` |
| Risco: re-stage incluir mudanças não intencionais | Mitigado: re-stage só quando não há alterações unstaged no arquivo |
| Risco: `text=auto` corromper binário | Mitigado: `text=auto` (detecção do Git) nos diretórios; `text` forçado só em `*.sh`/`*.json` |
| Risco: diferença BSD/GNU/MSYS | Mitigado: sem `sed -i`/`\x` em sed; testes em macOS/Linux + validação manual Git Bash |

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

- **Incluído**: writers/leitores da telemetria, normalizador de pre-commit (DoD + telemetria), bloco gerenciado no `.gitattributes` via `init`/`update`/`doctor`, scan/fix no `doctor`, gate de CI, regra nos agentes, `.gitattributes` do framework, ADR-0011.
- **Excluído deliberadamente**: distribuir `.vscode/settings.json`/`.editorconfig` aos consumidores (copy engine só escreve em `.github/`; normalizador cobre o efeito); normalizar arquivos de usuário fora dos paths do framework; alterar o backend da plataforma (já remove BOM).
- **Suposições**: hooks no Windows rodam via Git Bash (bash + coreutils); recibo de instalação identifica repo consumidor; JSON do framework nunca contém `\r` literal significativo.
