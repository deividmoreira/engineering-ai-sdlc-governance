# Plano: Compatibilidade Windows — encoding, hooks e telemetria

> O framework precisa funcionar igual em macOS, Linux e Windows. Hoje, no Windows, ele gera JSON com BOM/CRLF, os agent hooks abrem janelas e travam, e a telemetria não coleta. O plano tem 3 partes: (A) fundação de encoding/EOL e uma biblioteca de portabilidade compartilhada; (B) oficialização do fix paliativo `run-hook.ps1` nos agent hooks; (C) instalação, validação e coleta da telemetria no Windows. O comportamento atual em macOS/Linux é preservado.

**Branch**: `feature/LBCO-1432` | **Data**: 2026-11-12 | **Requisito/Spec**: Jira LBCO-1432 + relato do usuário + fix paliativo `temp/hooks-fix-windows/`
**Classificação de Risco**: 🟡 Médio (altera todos os hooks, inclusive o DoD Gate que bloqueia commit, sem endpoint ou integração externa). Exige code review reforçado e validação manual obrigatória em Windows.
**ADR necessário**: Sim — `docs/adr/0011-normalizacao-utf8-sem-bom-e-lf.md`, `docs/adr/0012-suporte-windows-hooks.md`, `.github/hooks/usage-telemetry/adr/0012-suporte-windows-e-lib-compartilhada.md` (amenda o ADR-0004)
**Task Context**: Jira ao vivo `LBCO-1432` (sem arquivo local)
**Arquivo do plano**: `docs/plans/feature__LBCO-1432_padronizacao-utf8-sem-bom-e-lf-plan_v2.md` (repo onefiserv-flow-framework) — substitui a v1

---

## Análise do fix paliativo (`temp/hooks-fix-windows/`)

Comparação com `.github/hooks/` (`diff -rq --strip-trailing-cr`):

| Item | Constatação |
|---|---|
| Mudança real 1 | `run-hook.ps1` (novo): executa o `.sh` pelo bash do Git for Windows |
| Mudança real 2 | Todos os `*.json` de agent hooks (raiz e `*/hooks.json`) ganharam as chaves `"powershell"` (harness Copilot) e `"windows"` (harness Local, deprecado em fev/2027) apontando para `run-hook.ps1 <script>`; `command` permanece para macOS/Linux |
| Mudança real 3 | `pre-tool-use-guard-dispatcher.json`: `timeout` 15 → 30 (custo de startup do PowerShell) |
| Diferença acidental 1 | **143 arquivos com CRLF** (efeito do zip/cópia no Windows) e perda do bit `+x` |
| Diferença acidental 2 | `usage-telemetry` do pacote é **v7**; o repo está na **v8** (sem o marcador AIP em `lib/common.sh`/`aggregate.sh`) |
| Conclusão | ⚠️ **Não aplicar** a instrução do README do fix ("colar em cima de `.github/hooks`"): isso regride a telemetria para v7 e introduz CRLF em todos os scripts. Portar apenas as mudanças reais 1-3 |

**O que o `run-hook.ps1` resolve** (e explica parte do problema):
- No Windows, invocar o `.sh` direto usa a associação de arquivo (mintty), que abre uma janela por chamada e não repassa o stdin JSON. O hook fica esperando entrada e as janelas se acumulam.
- Localiza o `bash.exe` do Git for Windows (via `HOOK_BASH`, caminho do `git.exe`, registro, `ProgramFiles`, `LOCALAPPDATA`) e **exclui o bash do WSL** (`System32`), que enxerga outro filesystem.
- Executa oculto, com stdin/stdout/stderr em **UTF-8 sem BOM** (`UTF8Encoding($false)`). Sem isso, o PowerShell 5.1 usaria a codepage do console e poderia corromper o JSON de saída. É a mesma raiz do problema de BOM.
- Repassa o exit code, encerra o processo após `MaxSeconds` e é fail-open.

**Lacunas do fix que este plano trata**:
1. `MaxSeconds=55` é fixo, mas os hooks têm timeout de 5 a 30 s. O harness mata o processo antes, sem a mensagem do wrapper.
2. Os `.sh` continuam dependendo de `jq`. No Windows, o `jq.exe` emite CRLF, então `tool=$(jq -r .toolName)` vira `"edit\r"` e as comparações nos guards **falham em silêncio** (o guard nunca dispara).
3. Fail-open no DoD Gate (`check-gate.sh`): se o bash não for encontrado, o gate fica aberto em silêncio. Isso precisa ser documentado e diagnosticado pelo `doctor`.
4. `.ps1` sem BOM com caractere não-ASCII é lido como ANSI pelo PowerShell 5.1. O arquivo precisa continuar **ASCII-only**.
5. `ExecutionPolicy` definida via GPO prevalece sobre `-ExecutionPolicy Bypass`. É um risco corporativo e precisa de diagnóstico.

## Diagnóstico da telemetria no Windows (por que não coleta)

| # | Severidade | Causa | Evidência |
|---|---|---|---|
| T1 | 🔴 | `install.sh` usa `ln -sf`. No Git Bash (MSYS), sem modo desenvolvedor, o `ln -s` **cria cópia**. Depois, o `--check` vê "arquivo customizado" e falha, e a reinstalação recusa. O resultado é `update --check` com `ok=false` em loop | `usage-telemetry/install.sh` L184, L201, bloco `--check`; `dod-gate/install.sh` L39 |
| T2 | 🔴 | O CLI executa `execFile("bash", ...)`. No Windows, o `bash` do PATH costuma ser o do WSL (`System32`) ou nem existir (o Git adiciona só `cmd\` ao PATH) | `app/src/hooks/gitHooks.ts` `runInstallScript` |
| T3 | 🔴 | Só `python3` é procurado. No Windows o comum é `python`/`py`, e `python3` costuma ser o stub da Microsoft Store (`command -v` passa, a execução falha). Sem Python, o workspaceStorage não é resolvido e nenhum transcript é encontrado | `lib/common.sh` `tel_json_escape` (~L461), `tel_workspace_storage_dirs` |
| T4 | 🔴 | URI `file:///c%3A/Users/...` vira `/c:/Users/...` e é comparada com o `realpath` de `C:/Users/...`, sem normalizar drive nem maiúsculas/minúsculas. O repo nunca casa com o workspace | `lib/common.sh` `uri_to_path` e comparações (~L584-616) |
| T5 | 🔴 | `jq` não vem com o Git for Windows. Sem ele, o `aggregate.sh` sai em modo degradado e nenhum JSON é gerado | `aggregate.sh` (checagem de `jq`), README L160 |
| T6 | 🟠 | O `jq.exe` emite CRLF, e `$(...)` preserva o `\r`. Isso contamina o estado, as comparações e o arquivo final | `extract-usage.sh`, `aggregate.sh` |
| T7 | 🟠 | `APPDATA` chega com `\` e não há override de raiz de storage, o que impede testar o cenário Windows em macOS/Linux | `lib/common.sh` `tel_ide_storage_root` |
| T8 | 🟡 | `stat -f` é exclusivo do BSD em `dod-gate/prompt-status.sh` | L24 |
| T9 | 🟡 | O dispatcher depende de `[[ -x ]]`/`chmod +x`, que no NTFS não têm efeito | `pre-commit-dispatcher.sh` |

---

## Contexto Técnico

| Aspecto | Situação / decisão | Evidência ou pendência |
|---|---|---|
| Linguagem e versão | Bash 3.2+ (macOS) / Git Bash (MSYS2); jq; Python 3; TypeScript/Node ≥ 18; PowerShell 5.1 (Windows) | `.github/hooks/**`, `app/package.json` |
| Dependências principais | Nenhuma nova. No Windows, `jq` e Python 3 são pré-requisitos documentados (instalação via `winget`) | decisão do usuário |
| Persistência | `.1flow/metrics/<slug>.json`, `docs/reports/dod/<slug>.json`, `~/.1flow/` (estado local) | `lib/common.sh`, `fiserv-dod.agent.md` |
| Testes e ferramentas | Vitest (`cd app && npm test`); testes shell standalone (`test-aggregate.sh`, `test-install.sh`, `task-context/test-session-start.sh`, `ci-hooks/tests/*`) | — |
| Plataforma | VS Code com harness Copilot (chaves `command`/`bash`/`powershell`) e Local deprecado (`command`/`windows`); git hooks executados pelo `sh` do Git | docs VS Code hooks (fetch 2026-11-12) |
| Metas de performance | Agent hook no Windows: overhead do wrapper < 1,5 s; pre-commit sem regressão perceptível em macOS/Linux | A medir na validação manual |
| Restrições | Bash 3.2 (sem arrays associativos); sem `sed -i`, `readlink -f`, `stat -f/-c` diretos; `.ps1` ASCII-only; fail-open em todos os hooks consultivos | ADRs da telemetria |
| Escala e escopo | 11 grupos de hooks, cadeia de pre-commit, telemetria e CLI (`init`/`update`/`doctor`) | `app/manifest/assets-manifest.json` |

## Verificação de Governança

| Gate / padrão | Antes | Após o design | Ação |
|---|---|---|---|
| GR-SEC-01 | Sem secrets | Conforme | — |
| GR-SEC-03 | Logs citam só caminhos | Conforme | Wrapper e libs nunca logam stdin/payload |
| GR-OPS-07 | `tel_log_degraded` | Conforme | Reusar |
| GR-OPS-01 / GR-OPS-03 | — | N/A (sem API ou integração) | — |
| Fail-open (ADR-0002/0009) | Hooks consultivos não bloqueiam | Conforme. O DoD Gate continua bloqueante quando executa; falha do wrapper é fail-open, alinhada ao harness (timeout = segue) | Documentar no ADR-0012 e diagnosticar no `doctor` |
| Execução de script (segurança) | `ExecutionPolicy Bypass` só no processo do hook | Conforme. Sem alteração de política de máquina; bash resolvido por caminhos confiáveis, WSL excluído | Revisão `@fiserv-security` |
| ADR-0004 telemetria (self-contained) | Telemetria não depende de nada fora do diretório | Desvio aprovado: depende de `.github/hooks/lib/platform.sh` | Amenda via ADR-0012 da telemetria + dependência no manifesto |

## Arquitetura da Solução

**Mudança arquitetural**: Sim. Entram uma lib de portabilidade compartilhada, um wrapper de execução Windows para agent hooks, um shim gerenciado no lugar do symlink do pre-commit, resolução do bash no CLI, um passo de normalização no pre-commit e o bloco `.gitattributes` gerenciado.

**Arquitetura atual**:
- Agent hooks: `*.json` com `command: .github/hooks/<grupo>/<script>.sh`, executado direto (quebra no Windows).
- Git hook: symlink `.git/hooks/pre-commit` → `pre-commit-dispatcher.sh` → `pre-commit.d/10-usage-telemetry.sh`, `20-dod-gate.sh`.
- Telemetria: `lib/common.sh` autocontida, com `python3`/`jq` fixos.
- CLI: `gitHooks.ts` invoca `bash install.sh`.

**Arquitetura proposta**:

| Componente | Responsabilidade | Alteração | Interfaces |
|---|---|---|---|
| `.github/hooks/lib/platform.sh` | Detecção de SO; `jq` sem CRLF; resolver de Python; normalização de caminho (`cygpath`); mtime portável; sanitização BOM/CR; instalação do shim de pre-commit | **novo** | Usado por guards, dod-gate, telemetria e normalizador |
| `.github/hooks/run-hook.ps1` | Executar `.sh` no Windows via Git Bash (oculto, stdin, UTF-8 sem BOM, timeout, fail-open) | **novo** (portado do fix e ajustado) | Chaves `powershell`/`windows` dos `*.json` |
| `.github/hooks/*.json` e `*/hooks.json` | Configuração dos agent hooks | alterado: `powershell` + `windows` + timeouts revisados | Harness Copilot/Local |
| Guards, `dod-gate/*.sh`, `task-context/*.sh` | Lógica consultiva/gate | alterado: carregam `lib/platform.sh` (fail-open se ausente) | stdin JSON |
| `usage-telemetry/install.sh` e `dod-gate/install.sh` | Instalar/verificar o hook de pre-commit | alterado: shim gerenciado com marcador, migração de symlink/cópia MSYS, `--check` estendido | `.git/hooks/pre-commit` |
| `usage-telemetry/lib/common.sh` + scripts | Coleta | alterado: resolver de Python, `jq` portável, URI Windows, override de storage, escrita sem BOM/CR | `platform.sh` |
| `pre-commit-dispatcher.sh` | Orquestrar `pre-commit.d` | alterado: invoca `bash "$hook"` (sem depender de `+x`) | — |
| `json-normalize/normalize.sh` + `pre-commit.d/15-*` | Normalizar JSON staged do DoD/telemetria | **novo** | — |
| `app/src/hooks/resolveBash.ts` | Resolver bash do Git for Windows (porta do `Find-GitBash`) | **novo** | `gitHooks.ts` |
| `app/src/gitattributes/managedBlock.ts`, `app/src/encoding/scanEncoding.ts` | Bloco `.gitattributes` e scan/fix de encoding | **novos** | `init`/`update`/`doctor` |
| `app/src/doctor/runDoctor.ts` | Diagnóstico | alterado: pré-requisitos Windows (Git Bash, jq, Python funcional, PowerShell/ExecutionPolicy), encoding, bloco | `--fix`/`--json` |

**Fluxos e contratos**:
- **Agent hook**: no macOS/Linux, `command` executa o `.sh` como hoje. No Windows, `powershell`/`windows` → `run-hook.ps1` → `bash.exe` do Git → `.sh`, que carrega `platform.sh`. O stdin e o stdout (JSON) chegam sem BOM e sem CR.
- **Commit**: `git` → shim `.git/hooks/pre-commit` → `bash pre-commit-dispatcher.sh` → `10` (telemetria) → `15` (normalização) → `20` (DoD Gate).
- **CLI**: `init`/`update`/`doctor` → `resolveBash()` → `install.sh [--check]`; bloco `.gitattributes`; scan de encoding.

**Aspectos transversais**: sem payload em log; UTF-8 sem BOM em toda E/S; ASCII-only em `.ps1`; fail-open nos hooks consultivos.

**Compatibilidade e transição**:
- Instalações existentes em macOS/Linux com symlink continuam válidas (`--check` aceita) e migram para o shim no próximo `update`.
- No Windows, a cópia feita pelo MSYS (conteúdo idêntico ao dispatcher) é reconhecida como legado gerenciado e substituída pelo shim.
- Rollback: remover as chaves `powershell`/`windows`, o `run-hook.ps1`, o bloco `.gitattributes` e o `15-*`. O shim é intercambiável com o symlink.

**Decisões e alternativas**:
- Wrapper PowerShell oficializado (já validado em campo). Rejeitado: wrapper Node (exige revalidação). Contingência para GPO: documentar no ADR-0012.
- `jq`/Python continuam pré-requisitos, com detecção robusta e orientação. Rejeitado: download automático (supply chain).
- Lib compartilhada única. Rejeitado: cópia sincronizada.
- Shim em vez de symlink: portátil, sem privilégio no Windows e verificável por marcador.

### Diagrama de Arquitetura

```mermaid
flowchart TB
    subgraph harness["VS Code / Copilot harness"]
      hj["*.json agent hooks<br/>command | powershell | windows"]
    end
    hj -->|"macOS/Linux: command"| sh["guard/dod-gate/task-context .sh"]
    hj -->|"Windows: powershell/windows"| ps["run-hook.ps1 (NOVO)"]
    ps -->|"Git Bash oculto, stdin UTF-8 sem BOM"| sh
    sh -->|"source"| lib["hooks/lib/platform.sh (NOVO)<br/>jq sem CRLF, python, paths, BOM/CR"]

    git["git commit"] --> shim[".git/hooks/pre-commit<br/>shim gerenciado (NOVO, substitui symlink)"]
    shim -->|"bash"| disp["pre-commit-dispatcher.sh"]
    disp --> t10["10-usage-telemetry"] --> n15["15-normalize-1flow-json (NOVO)"] --> d20["20-dod-gate"]
    t10 --> agg["aggregate.sh / lib/common.sh"]
    agg -->|"source"| lib
    agg -->|"lê"| ws[("workspaceStorage<br/>APPDATA / Library / .config")]
    agg -->|"grava sem BOM/CR"| met[("·1flow/metrics/*.json")]
    n15 --> met
    n15 --> dod[("docs/reports/dod/*.json")]

    cli["1flow-sdlc init/update/doctor"] -->|"resolveBash (NOVO)"| inst["install.sh [--check]"]
    inst --> shim
    cli -->|"bloco gerenciado (NOVO)"| ga[(".gitattributes")]
    cli -->|"scan/fix encoding (NOVO)"| met
    cli --> dod
```

**Delta arquitetural**:
- Adicionados: `platform.sh`, `run-hook.ps1`, shim, `resolveBash.ts`, normalizador, bloco `.gitattributes` e scanner de encoding.
- Alterados: `*.json` dos hooks, todos os `.sh` consumidores de `jq`, instaladores, dispatcher, `common.sh`, CLI e `doctor`.
- Preservados: ordem 10/20, schemas JSON, contrato stdin/stdout dos hooks e comportamento em macOS/Linux.
- Removido: dependência de symlink.

## Estrutura do Projeto

```text
onefiserv-flow-framework/
├── .gitattributes                                         # novo (A1)
├── .github/
│   ├── agents/fiserv-dod.agent.md                         # alterado (A6)
│   ├── instructions/ai-usage-telemetry.instructions.md    # alterado (A6)
│   └── hooks/
│       ├── lib/platform.sh                                # novo (A2)
│       ├── lib/test-platform.sh                           # novo (A2)
│       ├── run-hook.ps1                                   # novo (B1)
│       ├── *.json (11) e */hooks.json (11)                # alterados (B2)
│       ├── pre-tool-use-guard-dispatcher.sh               # alterado (B3)
│       ├── {api-docs,code-review,coverage,governance,lint,logging,resilience}-guard/*.sh  # alterados (B3)
│       ├── instructions-guard/protect-instructions.sh     # alterado (B3)
│       ├── task-context/session-start.sh                  # alterado (B3)
│       ├── dod-gate/{check-gate,track-edit,session-*,subagent-*,prompt-status,install}.sh  # alterados (B3/C1)
│       ├── pre-commit-dispatcher.sh                       # alterado (A4/C1)
│       ├── pre-commit.d/15-normalize-1flow-json.sh        # novo (A4)
│       ├── json-normalize/{normalize.sh,test-normalize.sh,README.md}  # novos (A4)
│       └── usage-telemetry/
│           ├── install.sh, test-install.sh                # alterados (C1)
│           ├── lib/common.sh, aggregate.sh, extract-usage.sh, repair-claims.sh, pre-commit-step.sh  # alterados (A3/C2/C3)
│           ├── test-aggregate.sh                          # alterado (A3/C4)
│           ├── adr/0012-suporte-windows-e-lib-compartilhada.md  # novo (C5)
│           └── README.md                                  # alterado (C5)
├── app/
│   ├── manifest/assets-manifest.json                      # alterado (A4/B1/A2)
│   ├── src/hooks/resolveBash.ts                           # novo (C1)
│   ├── src/hooks/gitHooks.ts                              # alterado (C1)
│   ├── src/gitattributes/managedBlock.ts                  # novo (A5)
│   ├── src/encoding/scanEncoding.ts                       # novo (A5)
│   ├── src/{cli/index.ts,update/runLocalUpdate.ts,doctor/runDoctor.ts}  # alterados (A5/C3)
│   ├── tests/{resolveBash,hooksConfig,gitattributesManagedBlock,scanEncoding}.test.ts  # novos
│   ├── tests/{gitHooks,runDoctor,runLocalUpdate,manifestIntegrity}.test.ts  # alterados
│   └── docs/Install-doc.md                                # alterado (seção Windows)
├── ci-hooks/telemetry-evidence-check.sh (+ tests)         # alterado (A5)
├── docs/adr/0011-normalizacao-utf8-sem-bom-e-lf.md        # novo (A1)
├── docs/adr/0012-suporte-windows-hooks.md                 # novo (B4)
└── CHANGELOG.md                                           # alterado
```

**Decisão de estrutura**:
- `lib/platform.sh` fica fora de qualquer grupo e entra como dependência de todos os grupos de hooks no manifesto.
- O `run-hook.ps1` fica na raiz de `hooks/`, já que é referenciado pelos `*.json` da raiz.
- Testes nunca ficam em `pre-commit.d/`, porque o dispatcher executa todo `*.sh` dali.
- `temp/` é ignorado pelo git (`.gitignore` L28). Após o porte, o pacote paliativo pode ser descartado localmente pelo usuário.

**Artefatos do plano**: `/memories/session/plan.md`; `docs/plans/feature__LBCO-1432_padronizacao-utf8-sem-bom-e-lf-plan_v2.md`.

## Controle de Complexidade

| Complexidade / desvio | Por que é necessário | Alternativa rejeitada | ADR |
|---|---|---|---|
| Telemetria passa a depender de `hooks/lib/platform.sh` | Uma única implementação de portabilidade para todos os hooks | Cópia + teste de sincronia: duplicação | Telemetria ADR-0012 (amenda ADR-0004) |
| Chaves duplicadas `powershell` + `windows` em cada entrada | Cobrir os harnesses Copilot e Local (deprecado em fev/2027) | Só `powershell`: quebra quem ainda usa o Local | ADR-0012 (revisar após fev/2027) |
| CLI escreve fora de `.github/` (`.gitattributes`) | Política de EOL para `.1flow/` e `docs/reports/dod/` | `.gitattributes` aninhados | ADR-0011 |
| Shim no lugar do symlink | Symlink indisponível no Windows sem privilégio | Manter symlink e aceitar cópia | ADR-0012 telemetria |

## Fases de Implementação

> As partes podem ir em MRs separados, nesta ordem: **A → (B ∥ C)**. B e C dependem de A2 (`platform.sh`).

## PARTE A — Fundação: encoding/EOL e lib de portabilidade

### Fase A1 — `.gitattributes` do framework + ADR-0011
1. Criar `.gitattributes` na raiz:
   - `* text=auto eol=lf`
   - `text eol=lf` para `*.sh`, `*.json`, `*.jq`, `*.md`, `*.yml`, `*.ts`, `*.ps1`
   - binários (`*.png`, `*.jpg`, `*.pdf`, `*.docx`, `*.xlsx`, `*.zip`) como `binary`
2. Rodar `git add --renormalize .` e commitar num commit isolado.
3. Escrever o `docs/adr/0011-normalizacao-utf8-sem-bom-e-lf.md`. Deixar registrado que o `.gitattributes` não trata BOM.

**Verificação**: `git ls-files --eol | grep 'i/crlf'` vazio.

### Fase A2 — `hooks/lib/platform.sh` (base para B e C)
1. Funções, compatíveis com bash 3.2 e sem dependências novas:
   - `onef_is_windows`: `uname -s` em `MINGW*|MSYS*|CYGWIN*`.
   - **Wrapper de `jq`**: no Windows, define uma função `jq` que chama `command jq -b` quando o probe de `-b` passa, ou faz pipe por `tr -d '\r'` (exit code preservado via `pipefail`). Em macOS/Linux, nada muda.
   - `onef_python`: resolve, com probe funcional, `python3` → `python` → `py -3`, rejeitando o stub da Store. Cache em variável e saída vazia se nada servir.
   - `onef_path_posix` / `onef_path_mixed`: via `cygpath` quando disponível; identidade fora do Windows.
   - `onef_file_mtime`: `stat -f` / `stat -c` / `date -r` com fallback.
   - `onef_strip_bom_cr <arquivo>`: tmp + `mv`, sem `sed -i`.
   - `onef_install_precommit_shim` / `onef_precommit_status`: usadas na Parte C.
2. Ao ser carregada, a lib não emite nada em stdout (não pode contaminar o JSON de saída dos hooks).
3. `test-platform.sh` com stubs no `PATH`: `jq` falso que emite CRLF, `python3` falso com exit 9009, `uname` falso retornando `MINGW64_NT`.
4. Manifesto: adicionar `hooks/lib` às dependências de **todos** os grupos `hooks/*`.

**Verificação**: `bash .github/hooks/lib/test-platform.sh` passa em macOS e Linux.

### Fase A3 — Telemetria: escrita sem BOM/CR e leitura tolerante
1. `tel_atomic_write` remove BOM e `\r`. Novo `tel_read_json_file` (via `onef_strip_bom_cr` em memória).
2. `aggregate.sh` L303-310 e `pre-commit-step.sh`: ler as métricas anteriores via `tel_read_json_file`. Isso acaba com a **recriação que hoje apaga o histórico** quando há BOM.
3. Python embutido passa a usar `encoding='utf-8-sig'` em todos os `open`.
4. Novos cenários em `test-aggregate.sh`: métrica anterior com BOM preservada; CRLF convertido; `.code-workspace` com BOM.

### Fase A4 — Normalizador de pre-commit
1. `json-normalize/normalize.sh`:
   - Varre os staged de `.1flow/metrics/*.json` e `docs/reports/dod/*.json` e remove BOM/CR.
   - Valida com `jq` (se disponível); se o resultado ficar inválido, restaura o original.
   - Faz re-stage **só** se o arquivo não tiver mudanças unstaged.
   - Sempre `exit 0`. Bypass com `SKIP_1FLOW_JSON_NORMALIZE=true`.
2. Delegador `pre-commit.d/15-normalize-1flow-json.sh`.
3. Dispatcher passa a executar `bash "$hook"` (resolve T9). Atualizar o comentário de ordem 10/15/20.
4. Manifesto: dependências em `hooks/usage-telemetry` e `hooks/dod-gate`.
5. `test-normalize.sh`: BOM, CRLF, os dois juntos, arquivo limpo, parcialmente staged, JSON inválido, arquivo fora do glob e bypass.

### Fase A5 — CLI: bloco `.gitattributes`, scan de encoding e CI
1. `managedBlock.ts` (`ensureGitattributesBlock`):
   - Bloco ao final do arquivo, entre marcadores, idempotente; preserva o conteúdo do usuário; grava UTF-8 sem BOM.
   - Padrões: `.github/{agents,instructions,skills,prompts,templates,hooks}/** text=auto eol=lf`, `.github/hooks/**/*.sh text eol=lf`, `.1flow/** text=auto eol=lf`, `docs/reports/dod/*.json text eol=lf`.
2. `scanEncoding.ts`: detecta BOM/CRLF nos JSON do framework e CRLF nos `.sh`/`.ps1` de hooks; corrige com `fix`.
3. Integração nos comandos:
   - `init`: aplica o bloco (falha só gera aviso).
   - `update --target`: verifica e repara, entrando no `ok`.
   - `doctor`: itens novos, corrigidos com `--fix`.
4. `ci-hooks/telemetry-evidence-check.sh`: nos JSON de métricas/DoD alterados, **BOM reprova** e **CRLF só gera aviso**. Adicionar os testes.
5. Testes Vitest: `gitattributesManagedBlock.test.ts`, `scanEncoding.test.ts`, ajustes em `runDoctor`/`runLocalUpdate`.

### Fase A6 — Contrato dos agentes
1. `fiserv-dod.agent.md`: gravar o JSON pela ferramenta de arquivo do editor, em **UTF-8 sem BOM e LF**. Proibido usar `Out-File`, `Set-Content` ou `>` no PowerShell.
2. `ai-usage-telemetry.instructions.md`: nota curta (a instrução tem `applyTo: "**"`).

**Verificação da Parte A**: `cd app && npm test`, `test-platform.sh`, `test-aggregate.sh`, `test-normalize.sh` e `ci-hooks/tests/test-telemetry-evidence-check.sh` passam.

---

## PARTE B — Agent hooks no Windows (oficializar `run-hook.ps1`)

**Pré-requisito**: A2.

### Fase B1 — `run-hook.ps1` definitivo
1. Portar `temp/hooks-fix-windows/run-hook.ps1` para `.github/hooks/run-hook.ps1`, mantendo:
   - a busca do Git Bash (inclusive `HOOK_BASH`) e a exclusão do WSL;
   - execução oculta, stdin/stdout/stderr UTF-8 **sem BOM**;
   - repasse do exit code e fail-open.
2. Ajustes:
   - `-MaxSeconds` explícito por entrada, igual ao timeout do JSON menos 2 s de margem. Assim a mensagem do wrapper aparece antes do kill do harness.
   - Gravar aviso de "bash não encontrado" e de timeout também em `~/.1flow/hooks-windows.log`, só com nome de script e motivo (sem payload).
   - Definir `MSYSTEM`/`CHERE_INVOKING` para o bash herdar o cwd, e documentar a dependência de `jq`/Python no PATH do Windows.
   - Manter o arquivo **ASCII-only**.
3. Manifesto: `hooks/run-hook.ps1` como dependência de todos os grupos de agent hooks (`*-guard`, `dod-gate`, `task-context`, `instructions-guard`).

### Fase B2 — Configuração dos hooks (`*.json`)
1. Em cada entrada `type: command` dos 11 arquivos da raiz e dos 11 `*/hooks.json`, adicionar `"powershell"` e `"windows"`. O valor de ambas é `powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File .github/hooks/run-hook.ps1 <script> -MaxSeconds <timeout-2>`. Preservar `command`.
2. Revisar os timeouts considerando o startup do PowerShell:
   - `SessionStart`/`UserPromptSubmit`/`SessionEnd`: 5 → 15
   - `PreToolUse`/`PostToolUse`: ≥ 15; o dispatcher de pre-tool-use fica em 30, como no fix
   - O valor em macOS/Linux não muda o comportamento normal
3. Novo `app/tests/hooksConfig.test.ts`:
   - toda entrada com `command` tem `powershell` e `windows` apontando para o mesmo script;
   - `MaxSeconds` < `timeout`;
   - o par raiz `<grupo>.json` e `<grupo>/hooks.json` é equivalente;
   - todo script referenciado existe;
   - `run-hook.ps1` é ASCII-only e não tem BOM.

### Fase B3 — Scripts dos agent hooks portáveis
1. Todos os `.sh` que usam `jq` (14 arquivos levantados: guards, `dod-gate/*`, `pre-tool-use-guard-dispatcher.sh`, `instructions-guard`) passam a carregar `hooks/lib/platform.sh` com guarda fail-open. Isso garante `jq` sem CRLF, então `toolName`/`filePath` comparam corretamente no Windows.
2. `dod-gate/prompt-status.sh` L24: trocar `stat -f` por `onef_file_mtime`. `subagent-reviewer-start.sh`: `python3` → `onef_python`.
3. Normalizar `filePath` recebido no stdin (`C:\...` ou `c:/...`) para comparar com os paths do repo nos guards que filtram por caminho.
4. Testes: fixtures de stdin com caminhos Windows e `jq` stub com CRLF, executados contra cada `check-file-edit.sh` (estender `task-context/test-session-start.sh` ou criar um `hooks/test-guards.sh`).

### Fase B4 — ADR-0012 e documentação
1. `docs/adr/0012-suporte-windows-hooks.md` cobrindo:
   - problema (mintty, stdin, WSL), wrapper e chaves por harness;
   - fail-open do DoD Gate quando o wrapper falha;
   - risco de `ExecutionPolicy` por GPO e contingência (wrapper Node) caso a GPO bloqueie;
   - revisão das chaves `windows` após fev/2027.
2. `app/docs/Install-doc.md`, seção Windows: Git for Windows, `winget install jqlang.jq`, `winget install Python.Python.3.12`, verificação com `1flow-sdlc doctor`.

**Verificação da Parte B**: `npm test -- hooksConfig` e testes shell dos guards passam. Matriz manual no Windows (seção Rastreabilidade): nenhuma janela mintty aberta; guard dispara ao editar um arquivo-alvo; DoD Gate bloqueia `git commit` com pendência.

---

## PARTE C — Telemetria no Windows: instalar, validar e coletar

**Pré-requisito**: A2 (A3 recomendado).

### Fase C1 — Instalação portátil (shim) e CLI com Git Bash
1. `platform.sh` `onef_install_precommit_shim`: grava `.git/hooks/pre-commit` (via `git rev-parse --git-path`, que funciona em worktrees) como um script `sh` com o marcador `# 1flow-sdlc managed pre-commit shim v1`. O shim faz `exec bash "<toplevel>/.github/hooks/pre-commit-dispatcher.sh"` e é gravado em LF, sem BOM.
2. `usage-telemetry/install.sh` e `dod-gate/install.sh` convergem para essa função:

   | Estado encontrado | Ação |
   |---|---|
   | Shim atual | OK |
   | Symlink para o dispatcher (macOS/Linux) | OK no `--check`; migra para o shim na instalação |
   | Symlink legado do DoD | Migra |
   | Cópia MSYS (conteúdo idêntico ao dispatcher) | Legado gerenciado: migra |
   | Hook de terceiro ou `core.hooksPath` customizado | Recusa, como hoje |

3. Estender o `--check`:
   - arquivos da cadeia presentes e sem CRLF (orienta `git add --renormalize`);
   - `bash -n` sem erro, no lugar de `[[ -x ]]`;
   - `jq` funcional;
   - `onef_python` resolvido;
   - raiz de storage do IDE existente.
   
   Ausência de `jq`/Python vira **❌ "coleta inoperante"** com o comando `winget` correspondente. O commit continua fail-open.
4. `app/src/hooks/resolveBash.ts`: porta do `Find-GitBash`.
   - Busca, em ordem: `HOOK_BASH`, depois `git.exe` no PATH → `..\bin\bash.exe` (até 3 níveis), `%ProgramFiles%\Git\bin\bash.exe` e `%LOCALAPPDATA%\Programs\Git\bin\bash.exe`.
   - Exclui `\System32\`. Em outros SOs, retorna `bash`.
   - `gitHooks.ts` usa o resultado. Se nada for encontrado, retorna `ok=false` com orientação, em vez de chamar o bash do WSL.
5. Testes:
   - `test-install.sh`: shim novo, migração de symlink, cópia MSYS simulada, terceiro preservado, idempotência, `--check` com CRLF injetado.
   - `resolveBash.test.ts`: plataforma e fs mockados.
   - Ajuste em `gitHooks.test.ts`.

### Fase C2 — Coleta: Python, jq, storage e URIs
1. Substituir todos os usos diretos de `python3` em `lib/common.sh`, `aggregate.sh`, `extract-usage.sh` e `repair-claims.sh` por `onef_python`, mantendo a mensagem de degradação.
2. Carregar `platform.sh` em `lib/common.sh`, o que traz o wrapper de `jq` sem CRLF para toda a cadeia (resolve T6).
3. `tel_ide_storage_root`:
   - override `ONEFLOW_IDE_STORAGE_ROOT` (testes e casos especiais);
   - Windows via `onef_path_posix "$APPDATA"`;
   - manter Darwin/Linux como hoje.
4. Python `uri_to_path`/comparação:
   - decodificar `file:///c%3A/...`;
   - remover a `/` antes da letra de drive;
   - comparar com `os.path.normcase(os.path.normpath(...))` dos dois lados;
   - receber o `repo_root` já em forma mista (`C:/...`) via `onef_path_mixed`.
   
   Em macOS/Linux, `normcase` é identidade, então o comportamento não muda.
5. Garantir que o arquivo de métricas e os estados em `~/.1flow` sejam gravados via `tel_atomic_write` (sem BOM/CR).

### Fase C3 — Validação ponta a ponta pelo CLI
1. `doctor`, item "Telemetria (coleta)":
   - instalação do shim;
   - `jq` e Python funcionais;
   - storage do IDE localizado;
   - pelo menos 1 workspaceStorage casado com o repo (aviso, não falha, se ainda não houver sessão de chat);
   - opt-out ativo informado.
   
   `--json` expõe os sub-itens.
2. `doctor` no Windows, item "Agent hooks (Windows)":
   - `run-hook.ps1` presente;
   - Git Bash resolvido;
   - `Get-ExecutionPolicy -List` sem `MachinePolicy`/`UserPolicy` restritivos (aviso).
3. `update --target --check --json` inclui esses status, o que permite ao `hooks-preflight` dos agentes reparar o que for reparável.

### Fase C4 — Testes de simulação Windows (rodam em macOS/Linux)
1. `test-aggregate.sh`, novo cenário "windows-sim":
   - `ONEFLOW_IDE_STORAGE_ROOT` aponta para uma fixture com `workspace.json` contendo `file:///c%3A/...` (com o repo fake mapeado via um helper de teste que injeta o `repo_root` em forma `C:/...`);
   - `jq` stub que emite CRLF;
   - `python3` stub com exit 9009 e `python` real.
   
   Esperado: JSON de métricas gerado, sem BOM e sem CR, com os turnos atribuídos.
2. Garantir que todos os cenários atuais continuam passando (macOS/Linux sem regressão).

### Fase C5 — ADR e documentação da telemetria
1. `usage-telemetry/adr/0012-suporte-windows-e-lib-compartilhada.md`: shim, resolvers, amenda do ADR-0004 e override de storage.
2. `usage-telemetry/README.md`: pré-requisitos Windows, diagnóstico (`doctor`, `install.sh --check`, `~/.1flow/telemetry/collector.log`).
3. Atualizar `usage-telemetry/VERSION` (v8 → v9) e o `CHANGELOG.md`.

**Verificação da Parte C**: `test-install.sh`, `test-aggregate.sh` e `npm test` passam. Validação manual no Windows: `1flow-sdlc init` → `doctor` sem ❌ → sessão de chat com marcador `[1flow-usage]` → `git commit` → `.1flow/metrics/<slug>.json` gerado, válido, sem BOM/CR e com turnos.

---

### Fase Final — Validação DoD ⚠️ OBRIGATÓRIA

1. Concluídas as partes A, B e C (ou ao fim de cada MR), invocar **obrigatoriamente**:
   ```
   @fiserv-dod Valide o DoD desta tarefa: Compatibilidade Windows — encoding, hooks e telemetria
   ```
   Ou usar o botão **✅ Validate DoD** no agente `fiserv-plan`.
2. Aguardar decisão **APROVADO ✅**. Sem aprovação, a tarefa não está concluída.
3. Se **BLOQUEADO ❌**: corrigir os itens apontados e invocar `@fiserv-dod` novamente.

---

## Rastreabilidade e Estratégia de Testes

| Requisito / CA | Fase | Teste | Evidência esperada |
|---|---|---|---|
| CA-01 JSON de telemetria sem BOM/CRLF | A3, C2 | Shell | `test-aggregate.sh` passa; bytes iniciais ≠ `ef bb bf`; 0 `\r` |
| CA-02 JSON DoD/telemetria commitado limpo | A4 | Shell | `test-normalize.sh` passa |
| CA-03 Métrica legada com BOM não perde histórico | A3 | Shell | `blocks[]` preservado |
| CA-04 Bloco `.gitattributes` idempotente | A5 | Vitest | `gitattributesManagedBlock.test.ts` |
| CA-05 Framework em LF | A1 | Git | `git ls-files --eol` sem `i/crlf` |
| CA-06 `doctor` detecta e corrige encoding | A5 | Vitest | `scanEncoding`/`runDoctor` |
| CA-07 CI reprova BOM | A5 | Shell | `test-telemetry-evidence-check.sh` |
| CA-08 Agente DoD grava sem BOM | A6 | Manual Windows | `Format-Hex` sem `EF BB BF` |
| CA-09 Agent hooks executam no Windows sem janela/travamento | B1, B2 | Manual Windows + `hooksConfig.test.ts` | Nenhuma janela mintty; resposta dentro do timeout |
| CA-10 Guards disparam no Windows (sem CR nas comparações) | A2, B3 | Shell com stub `jq` CRLF + manual | Guard dispara no arquivo-alvo |
| CA-11 DoD Gate bloqueia commit no Windows | B3, C1 | Manual Windows | `git commit` bloqueado com pendência |
| CA-12 Instalação de hook funciona sem symlink/privilégio | C1 | `test-install.sh` + manual | `install.sh --check` ✅ no Windows |
| CA-13 CLI usa o Git Bash, nunca o WSL | C1 | `resolveBash.test.ts` | Caminho `System32` rejeitado |
| CA-14 Telemetria coleta no Windows e gera o JSON | C2, C3, C4 | Shell windows-sim + manual E2E | Métricas com turnos atribuídos |
| CA-15 Sem regressão em macOS/Linux | todas | Suítes completas | Todos os testes atuais passam |

**Matriz manual Windows** (obrigatória antes do DoD):
- Windows 10/11, Git for Windows, PowerShell 5.1
- com e sem `jq`/Python no PATH
- `core.autocrlf=true`
- caminho de usuário com espaço
- harness Copilot e harness Local

> **A esclarecer**: existe runner Windows no GitLab CI? Se existir, adicionar um job com `test-platform.sh`/`test-install.sh`/`test-aggregate.sh` em Git Bash. Se não existir, a matriz manual é a evidência.

---

## Definition of Done (DoD)

| # | Critério | Aplicável? | Como verificar |
|---|---|---|---|
| 1 | Cobertura ≥ 90% | ✅ | `cd app && npx vitest run --coverage` (delta ≥ 90%) + suítes shell |
| 2 | Segurança | ✅ sempre | `@fiserv-security`: wrapper PS (ExecutionPolicy só no processo, exclusão do WSL), shim, sem payload em logs |
| 3 | Resiliência | N/A | Sem integração externa; fail-open/timeout dos hooks cobertos por teste |
| 4 | OpenAPI | N/A | Sem endpoint |
| 5 | Code Review | ✅ sempre | `@fiserv-reviewer`: zero [BLOCKING]; revisão reforçada nos hooks bloqueantes |
| 6 | TechDocs | ✅ sempre | `@fiserv-techdocs`: `docs/windows-compatibility/README.md` |

> ⚠️ **Gate obrigatório**: ao concluir, execute a **Fase Final — Validação DoD** ou use o botão **✅ Validate DoD**.
> A tarefa **não está concluída** sem **APROVADO ✅** do `fiserv-dod`.

---

## TechDocs

**Feature slug**: `windows-compatibility`
**O que documentar**:
- Pré-requisitos por SO e como validar (`doctor`)
- Encoding/EOL: bloco `.gitattributes`, normalizador e `git add --renormalize .`
- Agent hooks no Windows: `run-hook.ps1`, chaves por harness, timeouts, troubleshooting (GPO, Git Bash não encontrado, `HOOK_BASH`)
- Telemetria no Windows: shim, resolvers, `ONEFLOW_IDE_STORAGE_ROOT`, logs
- ADR-0011, ADR-0012 e ADR-0012 da telemetria

**Arquivo principal**: `docs/windows-compatibility/README.md`
**Atualizar também**: `docs/index.md` e `mkdocs.yml` nav (se existirem)

---

## Riscos e Guardrails

| Item | Detalhe |
|---|---|
| Guardrails aplicáveis | GR-SEC-01, GR-SEC-03, GR-OPS-07 |
| ADR necessário | Sim: 0011, 0012 e telemetria 0012 |
| Escalação | `fiserv-security` no DoD (execução de script) |
| SLO impact | Baixo: ferramental de desenvolvimento |
| GPO bloqueia o PowerShell (`ExecutionPolicy`) | O `doctor` avisa; o ADR-0012 registra a contingência (wrapper Node) |
| Startup do PowerShell estoura timeout curto | Timeouts revisados (B2) e `MaxSeconds` < timeout |
| DoD Gate fica aberto em silêncio se o wrapper falhar | Aviso no stderr e em log; o `doctor` aponta Git Bash ausente |
| Aplicar o zip paliativo por cima | Documentado: **não aplicar**; portar só as mudanças reais |
| Wrapper de `jq` muda a semântica em macOS/Linux | Ativo só quando `onef_is_windows`; suíte atual como regressão |
| Migração symlink → shim em clones existentes | `--check` aceita os dois; migração idempotente; terceiros preservados |
| Renormalização gera diff grande | Escopo restrito e guia de `--renormalize` |
| Chaves `windows` (harness Local) ficam obsoletas | Revisar após fev/2027 (ADR-0012) |

---

## Fluxo SDLC desta Tarefa

```
fiserv-plan (este plano)
  ↓ ▶ Start Implementation  (Parte A → Partes B ∥ C)
fiserv-implementation
  ↓ 🔒 Security Pre-flight  (recomendado: wrapper PowerShell e shim)
fiserv-security
  ↓ ✅ Validate DoD
fiserv-dod  →  fiserv-tester → fiserv-security → fiserv-architect → fiserv-reviewer → fiserv-techdocs
  ↓ 🚀 Release Check
fiserv-release
```

---

## Decisões e Escopo

- **Incluído**: tudo da v1 (BOM/CRLF), oficialização do fix `run-hook.ps1` (com ajustes), portabilidade de todos os agent hooks, telemetria funcional no Windows (instalação, validação, coleta e JSON), resolução do Git Bash no CLI, diagnósticos no `doctor`.
- **Excluído deliberadamente**:
  - Download automático de `jq`/Python (supply chain).
  - Wrapper Node (fica como contingência).
  - Suporte a WSL/remote (`vscode-remote://`) e VS Code Insiders/VSCodium além do override por env.
  - Distribuir `.vscode/settings.json`/`.editorconfig` aos consumidores.
  - Alterar o backend da plataforma.
- **Suposições**:
  - Usuários Windows usam Git for Windows (Git Bash) e PowerShell 5.1+.
  - Os hooks de pre-commit são executados pelo `sh` do Git.
  - A estrutura de `workspaceStorage`/`chatSessions` do VS Code no Windows é igual à do macOS/Linux.
  - Sem runner Windows no CI até confirmação.
