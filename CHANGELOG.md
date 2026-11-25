# Changelog

Formato baseado em [Keep a Changelog](https://keepachangelog.com/pt-BR/1.1.0/).

## Unreleased

### Adicionado
- `.github/hooks/usage-telemetry/lib/common.sh` (`usage-telemetry@v11`) — `tel_log_timing` registra o tempo de cada etapa do pre-commit (`resolve_storage`, `sort`, `extract`, `claims`, `aggregate`, `total`) em `collector.log` via `event.action=collector.timing` (apenas `stage=`/`seconds=`/contadores numéricos, nunca caminho ou `sessionId`); novo cache de varredura por sessão em `~/.1flow/telemetry/scan-cache/<sessionId>.{sig,markers.ndjson}` (`tel_scan_signature`, `tel_storage_dir_of_transcript`) e `onef_file_mtime_epoch` (`hooks/lib/platform.sh`, cascata `date -r`/`stat -c`/`stat -f`) — ver [plano LBCO-1452](docs/plans/feature__LBCO-1452_otimizacao-coleta-telemetria-pre-commit-plan_v1.md) e nova seção "Desempenho do pre-commit" do README do coletor (+ `docs/adr/0014-preflight-de-atualizacao-e-invocacao-npm-cross-platform.md`) — todo agente `fiserv-*` top-level (12 agentes com terminal + `vscode/askQuestions`) verifica, uma vez por conversa, se há versão mais nova do CLI global `onefiserv-ai-flow` (reaproveitando o cache de 24h de `update --check`) e pergunta ao usuário antes de atualizar (`update --yes`); nunca atualiza sem aprovação explícita, nunca sugere `sudo`
- `app/src/update/npmCommand.ts` — invocação do `npm` cross-platform (`resolveNpmInvocation`): no Windows, roda o `node` atual diretamente contra o `npm-cli.js` do pacote (sem shell), com fallback validado por allowlist para `npm.cmd` + shell quando o `npm-cli.js` não é localizado — corrige uma falha real de `update --yes` no Windows (`npm.cmd` não executável com `shell:false`)
- `app/src/update/runUpdate.ts` — `update --check`/`--yes` ganham saída JSON estruturada (`currentVersion`, `latestVersion`, `source: cache|registry|unavailable|disabled`, `checkedAt`, `installed`, `errorCode: EACCES|NPM_NOT_FOUND|UNSAFE_ARGS|NPM_FAILED`); nova flag `--max-age <segundos>` em `update --check` reaproveita o cache de 24h do notifier (`~/.onefiserv-ai-flow/version-check.json`); kill-switch `ONEFISERV_AI_FLOW_NO_UPDATE_CHECK=1` passa a suprimir também o `--check` explícito (nunca o `--yes`)
- `app/docs/Install-doc.md` — seção "Atualizar o CLI" ganha o contrato JSON de `update --check`/`--yes`, `--max-age` e a estratégia de invocação do `npm` no Windows

### Alterado
- `app/src/cli/args.ts` — `--max-age` passa a ser aceito também em `update --check` (campo próprio `updateMaxAgeSeconds`, mantendo `jiraMaxAgeSeconds` inalterado para `jira issue`); rejeita combinação com `--yes`/`--target`
- `app/src/update/npmViewClient.ts` — fallback `npm view` passa a usar `npmCommand.ts`
- `app/manifest/assets-manifest.json` — presets `cucumber`, `qa`, `backend-java`, `frontend-react` e `bankworks` passam a distribuir `skills/framework-update-preflight`
- 12 `.github/agents/fiserv-*.agent.md` (`fiserv-plan`, `fiserv-implementation`, `fiserv-dod`, `fiserv-security`, `fiserv-reviewer`, `fiserv-tester`, `fiserv-techdocs`, `fiserv-release`, `fiserv-qa-specification`, `fiserv-cucumber-automate`, `fiserv-cucumber-bdd`, `fiserv-dba`) — novo passo "Atualização do framework (top-level)" referenciando `framework-update-preflight`
- `docs/agents/README.md` — dois novos tópicos de troubleshooting: "Agente pergunta se deve atualizar o CLI do 1Flow a cada conversa"
- `.github/skills/environment-preflight/SKILL.md` — tabela de comandos por SO ganha a linha "Verificar atualização do CLI global"

- `.github/skills/environment-preflight/SKILL.md` — nova seção E, "Verificação de harness (Local vs. não-Local)": heurística baseada na disponibilidade de ferramentas `vscode/*` para detectar sessão fora do VS Code Local (Copilot CLI, Cloud ou ferramentas desmarcadas), aviso padronizado e confirmação em texto (`continuar`) antes de prosseguir. Sem campo novo no marcador `[1flow-usage]`
- `.github/skills/environment-preflight/SKILL.md` (+ `docs/adr/0013-resolucao-branch-e-capacidades-de-ambiente.md`) — protocolo único de resolução da branch Git atual via leitura de `.git/HEAD` (sem depender de terminal, cobrindo worktree/HEAD destacado/CRLF), contrato de delegação `Branch: <branch>` entre agente pai e subagente, e protocolo de aviso de capacidade reduzida (terminal/hooks/telemetria indisponíveis) com comando equivalente para Windows, macOS e Linux
- `.github/instructions/agent-tools-policy.instructions.md` — política de nomes portáveis de ferramenta (`execute`, `read`, `edit`, `search`, `agent`, `web`, `todo`) para o campo `tools:` dos agentes, substituindo nomes legados do harness Local (`runInTerminal`, `editFiles`, `runTests`, `execute/getTerminalOutput`, `execute/testFailure`) que passam a ser ignorados silenciosamente pelo harness atual
- `docs/agents/README.md` — seção de troubleshooting "Agente não identifica a branch / terminal indisponível (Windows, macOS, Linux)" e "Agente pede `continuar` com aviso de sessão fora do VS Code Local"

### Alterado
- 15 `.github/agents/fiserv-*.agent.md` (`fiserv-architect`, `fiserv-ask`, `fiserv-cucumber-automate`, `fiserv-cucumber-automator`, `fiserv-cucumber-bdd`, `fiserv-dba`, `fiserv-dod`, `fiserv-implementation`, `fiserv-plan`, `fiserv-qa-specification`, `fiserv-release`, `fiserv-reviewer`, `fiserv-security`, `fiserv-techdocs`, `fiserv-tester`) — novo "Passo 0 — Verificação de harness" referenciando a seção E de `environment-preflight`; `fiserv-logger`, `fiserv-qtest` e `fiserv-zephyr-qtest-migration` ficam de fora por não declararem nenhuma ferramenta `vscode/*` em `tools:`
- `.github/instructions/agent-tools-policy.instructions.md` — nova regra: agente com `vscode/*` em `tools:` adota o Passo 0 de verificação de harness
- Todos os `.github/agents/*.agent.md` — `tools:` normalizado para os aliases portáveis; agentes que não declaravam `tools:` (`fiserv-dod`, `fiserv-tester`, `fiserv-security`, `fiserv-reviewer`, `fiserv-architect`, `fiserv-release`) passam a declará-lo explicitamente
- `fiserv-plan.agent.md`, `fiserv-dod.agent.md` — resolução de branch (`branchSlug`/`branch_slug`) passa a seguir `environment-preflight` em vez de depender exclusivamente de terminal; `fiserv-dod` repassa `Branch: <branch>` em toda delegação às Etapas 1-7
- `fiserv-implementation.agent.md`, `fiserv-dod.agent.md`, `fiserv-techdocs.agent.md`, `fiserv-dba.agent.md` — ações dependentes de terminal sem alternativa (`.git/.dod-pending`, `.git/.dod-approved`, `git add` do relatório de DoD, `mkdir -p`) ganham fallback de aviso com comando equivalente por sistema operacional
- `.github/skills/task-context-discovery/SKILL.md`, `.github/skills/hooks-preflight/SKILL.md` — Passo 0 (branch atual), revalidação de cache e fail-open passam a referenciar `environment-preflight`
- `.github/instructions/ai-usage-telemetry.instructions.md` — nota do campo `branch` do marcador `[1flow-usage]` explicita a resolução via `environment-preflight` (top-level) e a herança do agente pai (subagente)
- `app/manifest/assets-manifest.json` — presets `cucumber`, `qa`, `backend-java`, `frontend-react` e `bankworks` passam a distribuir `skills/environment-preflight`, `skills/hooks-preflight` e `instructions/agent-tools-policy.instructions.md`

- `.gitattributes` (raiz), `docs/adr/0011-normalizacao-utf8-sem-bom-e-lf.md` — política de encoding/EOL do próprio repositório do framework (LF, UTF-8) e registro da decisão de normalização contra BOM/CRLF observados em JSON gerados no Windows (`.1flow/metrics/*.json`, `docs/reports/dod/*.json`)
- `.github/hooks/run-hook.ps1` (+ `docs/adr/0012-suporte-windows-hooks.md`) — wrapper PowerShell oficial que executa os agent hooks `.sh` no Windows via Git Bash (oculto, UTF-8 sem BOM, timeout configurável por hook, fail-open com log em `~/.1flow/hooks-windows.log`). Todas as entradas `"type": "command"` dos `*.json`/`*/hooks.json` de agent hooks ganham as chaves `"powershell"`/`"windows"` apontando para o wrapper; timeouts revisados (5/10s → 15s; dispatcher consolidado de PreToolUse 15s → 30s) para absorver o custo de inicialização do PowerShell
- `.github/hooks/lib/platform.sh` (+ `test-platform.sh`) — biblioteca de portabilidade compartilhada por todos os hooks do framework: detecção de SO (`onef_is_windows`), wrapper de `jq` sem CRLF no Windows, resolução robusta de Python (`python3`/`python`/`py -3`, rejeitando o stub da Microsoft Store), conversão de caminhos (`cygpath`), `mtime` portável, sanitização de BOM/CR e o shim gerenciado de `.git/hooks/pre-commit`
- `.github/hooks/json-normalize/` (+ `pre-commit.d/15-normalize-1flow-json.sh`) — novo passo de pre-commit (fail-open) que remove BOM/CRLF dos JSON staged do DoD e da telemetria antes do DoD Gate, com re-stage automático quando seguro (sem alterações não staged) e reversão se a normalização produzir JSON inválido. Bypass: `SKIP_1FLOW_JSON_NORMALIZE=true`
- `app/src/gitattributes/managedBlock.ts` — bloco gerenciado e idempotente no `.gitattributes` da raiz dos repositórios consumidores (criado/reparado por `init`/`update --target`/`doctor --fix`), forçando `eol=lf` para os artefatos do framework sem tocar em conteúdo do usuário fora dos marcadores
- `app/src/encoding/scanEncoding.ts` — varredura e correção (`doctor --fix`) de BOM/CRLF em `.1flow/metrics/*.json`, `docs/reports/dod/*.json` e scripts de hook (`.sh`/`.ps1`)
- `app/src/doctor/runDoctor.ts` — novos itens de diagnóstico "Bloco .gitattributes (encoding/EOL)" (preventivo/opcional, não reprova o relatório) e "Encoding de artefatos 1Flow (BOM/CRLF)" (reprova quando há BOM em artefato já existente)
- `.github/hooks/usage-telemetry/lib/common.sh` — `tel_atomic_write` sanitiza BOM/CR antes de gravar; nova `tel_read_json_file` (leitura tolerante a BOM/CRLF), eliminando a recriação indevida do arquivo de métricas (e perda do histórico de `blocks[]`) quando o arquivo existente já tinha BOM
- `ci-hooks/telemetry-evidence-check.sh` — passa a também inspecionar `docs/reports/dod/*.json` e a classificar BOM como `REPROVADO` (sinal mais forte, visível no log) e CRLF como `AVISO`; continua informativo (exit 0 sempre, ver ADR-0009)
- `app/src/hooks/resolveBash.ts` (+ `docs/adr/0012-suporte-windows-hooks.md`) — resolve o `bash.exe` do Git for Windows a partir do CLI (`HOOK_BASH`, `where git.exe`, registro do GitForWindows, `%ProgramFiles%`, `%LOCALAPPDATA%`), excluindo explicitamente o bash do WSL (`System32`). Usado por `app/src/hooks/gitHooks.ts` ao instalar/verificar a cadeia de hooks de telemetria em repos alvo no Windows
- `.github/hooks/lib/platform.sh` — `onef_precommit_status`/`onef_install_precommit_shim`: shim gerenciado de `.git/hooks/pre-commit` (script `sh` simples com marcador) no lugar do symlink, que no Git Bash/MSYS sem modo desenvolvedor é silenciosamente convertido numa cópia do arquivo-alvo. `usage-telemetry/install.sh` reconhece e migra automaticamente: shim atual, symlink para o dispatcher, symlink legado do DoD Gate e cópia legada do MSYS (detectada por `cmp` de conteúdo); hook de terceiro/`core.hooksPath` customizado continuam recusados
- `.github/hooks/usage-telemetry/lib/common.sh`, `aggregate.sh` — `onef_python` substitui todo uso direto de `python3` (resolução de `workspaceStorage`, extração de marcadores, ordenação de transcripts por mtime); `uri_to_path` decodifica `file:///c%3A/...` para `c:/...` (remove a barra inicial antes da letra de drive do Windows) e a comparação de caminho usa `normcase(realpath(...))` em vez de igualdade direta; `tel_ide_storage_root` aceita override `ONEFLOW_IDE_STORAGE_ROOT` (testes e simulação do Windows em macOS/Linux) e converte `%APPDATA%` via `onef_path_posix`
- `.github/hooks/usage-telemetry/adr/0012-suporte-windows-e-lib-compartilhada.md` — amenda o ADR-0004 (self-contained): a telemetria passa a depender de `hooks/lib/platform.sh`, compartilhada por todos os hooks do framework
- `app/src/doctor/runDoctor.ts` — novo item "Agent hooks (Windows)" (N/A fora do Windows): verifica `run-hook.ps1` presente e o Git Bash resolvido pelo CLI
- `.github/hooks/usage-telemetry/install.sh` — `--check` passa a validar também ausência de CRLF nos arquivos da cadeia (`bash -n` + `onef_has_crlf` no lugar de `[[ -x ]]`), `jq`/Python funcionais e a raiz de `workspaceStorage` do IDE, orientando `winget install` quando ausentes no Windows

### Corrigido
- Telemetria de uso de IA (`usage-telemetry@v11`, LBCO-1452) — o `git commit` deixava de ficar mais lento à medida que o uso do Copilot crescia na máquina. Duas causas eliminadas: (1) `extract-usage.sh`/`resolve-model-limits.sh` localizavam o transcript estrutural de subagentes e os limites de modelo varrendo (`find`) **todo** o `workspaceStorage` do VS Code a cada sessão candidata — passam a aceitar `--storage-dir` (diretório já resolvido pelo Passo 1 de `aggregate.sh`), localizando em O(1); invocação manual sem `--storage-dir` continua funcionando via o `find` legado (compatibilidade preservada); (2) sessões de chat sem linha nova desde o último commit ainda eram revarridas por inteiro em busca de marcadores `[1flow-usage]` — o novo cache de varredura por sessão (`tel_scan_signature`, assinatura `bytes|mtime|collectorVersion`) pula por inteiro `extract-usage.sh` e o scan de marcadores quando a assinatura não mudou (fail-open: qualquer dúvida no cache força reprocessamento, nunca perde turno/marcador). `extract-usage.sh` também passa a extrair o transcript estrutural de subagentes **depois** do early-exit do cursor incremental (antes, rodava mesmo sem linha nova), e `aggregate.sh` aquece `onef_python` uma única vez no processo pai, eliminando uma nova sondagem de interpretador por sessão. Mesmos dados coletados, mesma atribuição por branch, idêntico em macOS/Linux/Windows (validado via simulação de Windows automatizada)

### Corrigido
- `.github/hooks/lib/platform.sh` (+ `test-platform.sh`) — nova `onef_path_mixed_list`: converte em LOTE (uma única chamada `cygpath -m -f`) uma lista de caminhos para a forma mista do Windows, com fallback por item quando o lote não é confiável; usada por `aggregate.sh` para evitar N processos `cygpath` por rodada no pre-commit
- `.github/hooks/usage-telemetry/lib/common.sh`, `aggregate.sh`, `dod-gate/subagent-reviewer-start.sh` (usage-telemetry@v10) — corrigido o bug real (LBCO-1432, diagnosticado em máquina Windows) de `~/.1flow/telemetry/claims.json` ficar `{"turns": {}}` para sempre e nenhuma métrica ser gerada, **sem nenhum erro em `collector.log`**: o `python.exe` nativo do Windows traduz `\n` para CRLF no stdout redirecionado mesmo dentro do Git Bash, corrompendo a lista de transcripts ordenados por mtime com um `\r` residual — a checagem `[[ -f ]]` falhava silenciosamente para todas as sessões. Todo heredoc/`-c` cujo stdout é consumido pelo bash agora desativa a tradução (`sys.stdout.reconfigure(newline='\n', encoding='utf-8')`), o bash remove `\r` residual como rede de segurança, e `tel_workspace_storage_dirs` converte `storage_root` para a forma mista do Windows de forma simétrica ao `repo_root` (antes, assimétrica). Falhas na ordenação por mtime deixam de ser silenciosas (`tel_log_degraded`, sem o caminho) e caem no fallback `sort -u | head`; o Passo 2 de `aggregate.sh` também registra a contagem de transcripts candidatos que deixaram de existir. Ver adendo em `adr/0012-suporte-windows-e-lib-compartilhada.md`
- `.github/hooks/usage-telemetry/test-aggregate.sh` — substituídas todas as chamadas diretas a `python3` por `onef_python` (variável `TEST_PY`), permitindo a suíte rodar no Git Bash, onde `python3` costuma ser o alias quebrado da Microsoft Store; 5 cenários novos (50-54) cobrindo CRLF do Python nativo, caminho com espaço (padrão OneDrive), fallback de ordenação por mtime, `tel_json_escape` com acentuação/CRLF e aviso de transcript inexistente sem vazar o caminho
- `.github/hooks/pre-commit-dispatcher.sh`, `.github/hooks/pre-commit.d/20-dod-gate.sh` — passam a invocar os scripts via `bash "$hook"` em vez de depender de `[[ -x ]]`/`chmod +x`, que são um no-op no Windows (NTFS/`core.fileMode=false`)
- `.github/hooks/usage-telemetry/lib/common.sh` — Python embutido (`load_json_tolerant`, leitor de transcript) passa a abrir arquivos com `encoding='utf-8-sig'`, tolerando BOM em `.code-workspace`/`workspace.json` salvos no Windows
- `.github/hooks/{api-docs,code-review,coverage,governance,lint,logging,resilience}-guard/check-file-edit.sh`, `instructions-guard/protect-instructions.sh`, `pre-tool-use-guard-dispatcher.sh`, `dod-gate/{check-gate,session-end,subagent-reviewer-start,subagent-reviewer-stop,track-edit}.sh` — carregam `hooks/lib/platform.sh` (fail-open), eliminando o CRLF que o `jq.exe` do Windows injeta em comparações de `TOOL_NAME`/`filePath`
- `.github/hooks/dod-gate/prompt-status.sh` — troca `stat -f` (exclusivo do BSD) por `date -r` via `onef_file_mtime_human`; `dod-gate/subagent-reviewer-start.sh` — troca `python3` fixo por `onef_python` (resolve `python3`/`python`/`py -3`, rejeitando o stub quebrado da Microsoft Store)
- `.github/hooks/usage-telemetry/lib/common.sh`, `aggregate.sh`, `install.sh` e os 14 agent hooks com `set -euo pipefail` que carregam `hooks/lib/platform.sh` — corrigido um bug onde `source "$ARQUIVO" 2>/dev/null || true` não protege contra `set -e` quando `$ARQUIVO` não existe (o erro de `source` é fatal antes do `|| true` ser avaliado); agora `[[ -f "$ARQUIVO" ]] && source "$ARQUIVO" 2>/dev/null || true`

### Alterado
- `.github/agents/fiserv-dod.agent.md` — regra explícita de gravar o JSON do DoD em UTF-8 sem BOM e LF, proibindo `Out-File`/`Set-Content -Encoding UTF8`/`>` do PowerShell
- `.github/instructions/ai-usage-telemetry.instructions.md` — nota sobre o encoding esperado de `.1flow/metrics/*.json`
- `app/manifest/assets-manifest.json` — `hooks/lib` e `hooks/json-normalize` adicionados como dependências de todos os grupos `hooks/*`

### Adicionado
- `.github/hooks/pre-tool-use-guard-dispatcher.sh` + `.github/hooks/pre-tool-use-guard-dispatcher.json` — dispatcher único de `PreToolUse` que consolida os 7 guards consultivos de edição de arquivo (api-docs, code-review, coverage, governance, lint, logging, resilience). Corrige achado reportado por múltiplos usuários: cada guard registrava seu próprio `PreToolUse` de forma independente, e uma única edição de arquivo disparava até 7 processos `check-file-edit.sh` simultâneos no host do editor (percebido como "loop abrindo várias janelas"). O dispatcher roda as checagens no mesmo processo, descobrindo dinamicamente `.github/hooks/*/check-file-edit.sh` presentes no repositório alvo; cada guard mantém seu próprio `SKIP_<NOME>_GUARD` e comportamento inalterado. `instructions-guard` fica fora da consolidação (emite decisão de bloqueio via JSON, não um banner consultivo)
- `app/src/jira/config.ts` — `ONEFISERV_AI_FLOW_JIRA_BASE_URL` passa a ser **opcional**: se não definida, usa `JIRA_DEFAULT_BASE_URL` (ambiente CAT `appdeveng-cat-app.apps.hbosxpftsm0001.fiserv.one`), válido para qualquer ambiente de uso do CLI. A variável de ambiente, quando definida, sempre sobrescreve o padrão. Toda execução que usar o padrão emite aviso explícito em `warnings` (texto e JSON), nunca de forma silenciosa. Ver [ADR-0008](docs/adr/0008-url-padrao-fiserv-core-jira.md)
- `app/src/jira/htmlToText.ts` — conversor HTML→texto zero-dependency aplicado a `summary`/`description` de `jira issue`; corrige achado real (ambiente de produção do `fiserv-core-jira` retorna `description` renderizado em HTML, ex. `<p dir="auto">...</p>`) onde o texto cru vazava para stdout/JSON/cache. Heurística conservadora evita falso positivo em texto simples com `<`/`>` soltos
- `app/src/jira/` — flags `--refresh` (força consulta de rede ignorando cache fresco) e `--max-age <segundos>` (sobrescreve o TTL padrão) em `jira issue`; cache local passa a **suprimir a chamada de rede** quando fresco (TTL padrão 15 min), com teto de 24h para o fallback de contingência e limpeza automática de entradas expiradas/excedentes (máx. 200). Envelope de resposta ganha `ageSeconds` e `revalidated`. Ver [ADR-0007](docs/adr/0007-frescor-cache-jira-sob-demanda.md)
- `app/src/jira/` — comando `1flow-sdlc jira issue <jira-id>` no CLI: consulta somente a issue informada (task ou feature) no `fiserv-core-jira` via `POST /api/jira/issues/search`, sem hierarquia/pais/filhos. Alimenta o fluxo `fiserv-plan -> fiserv-implementation -> fiserv-dod` sem exigir o arquivo de contexto de task versionado em `docs/contexts/task/`. Inclui timeout/retry limitado (transporte/429/502/503/504), circuit breaker persistente por serviço e cache local não versionado (`~/.onefiserv-ai-flow/jira-cache/`). Ver [ADR-0006](docs/adr/0006-contexto-jira-sob-demanda-no-cli.md)
- `app/manifest/assets-manifest.json` — campo opcional `dependencies` (`Record<string, string[]>`) para fechamento transitivo de assets na resolução de presets/includes; ciclo de dependências e exclusão conflitante agora são erro explícito em vez de instalação incompleta silenciosa. Ver [ADR-0005](docs/adr/0005-dependencias-transitivas-presets.md)
- `.github/templates/checkpoint/task-checkpoint.template.md` — template de checkpoint durável por task (`docs/contexts/task/<FEATURE-KEY>/<TASK-KEY>-checkpoint.md`), consumido por `fiserv-plan`/`fiserv-implementation`/`fiserv-dod`. Ver [ADR-0004](docs/adr/0004-checkpoint-durvel-e-cache-multiroot.md)

### Corrigido
- `app/manifest/assets-manifest.json`, `app/package.json` — `1flow-sdlc init` não instalava `.github/templates/dod` nem `.github/templates/checkpoint` em nenhum preset (incluindo `all`): o manifesto não declarava o grupo `templates`, e o array `files` do pacote npm também não incluía `.github/templates`, de forma que mesmo corrigir só o manifesto não seria suficiente. Agora `assetGroups.templates` existe, está no preset `all` e é amarrado via `dependencies` a `agents/fiserv-dod.agent.md`, `agents/fiserv-plan.agent.md`, `agents/fiserv-implementation.agent.md` e `skills/task-context-discovery`; `.github/templates` passa a ser empacotado. Repositórios que já rodaram `init` devem reexecutá-lo para receber os templates — `update` continua reparando apenas hooks de Git. Ver seção "Grupo `templates`" em `app/docs/Install-doc.md`
- `.github/agents/fiserv-dod.agent.md`, `fiserv-plan.agent.md`, `fiserv-implementation.agent.md`, `.github/skills/task-context-discovery/SKILL.md` — referência ao template `.github/templates/dod/fiserv-dod-report.template.json`/`task-checkpoint.template.md` não era localizada por agentes rodando em Windows (caminho relativo sem regra de resolução). Adicionada instrução explícita: resolver para caminho absoluto com o separador nativo do SO antes de ler, ler via ferramenta de leitura de arquivo (nunca via `cat`/`type`/`Get-Content` com o caminho relativo cru) e, se não localizado, buscar por nome antes de concluir ausência
- `app/src/jira/client.ts` — resposta `HTTP 400` do `fiserv-core-jira` para uma issue inexistente agora é classificada como `[not_found]` (era `[unavailable]`, sugerindo indisponibilidade transiente). Achado confirmado contra ambiente real: o Jira upstream rejeita a JQL com 400 em vez de devolver array vazio quando a chave não existe

### Alterado
- `.github/skills/task-context-discovery/SKILL.md` — nova seção "Política de frescor por etapa" e bloco de metadados de sessão (`/memories/session/jira-context.md`, apenas chave/hash/origem, nunca conteúdo da issue)
- `.github/agents/fiserv-plan.agent.md`, `fiserv-implementation.agent.md`, `fiserv-dod.agent.md` — passam a consultar `1flow-sdlc jira issue <chave> --refresh --json` no início de cada etapa, aceitando cache fresco (sem `--refresh`) em chamadas subsequentes dentro da mesma etapa
- `.github/skills/task-context-discovery/SKILL.md` — nova seção "Precedência com contexto Jira sob demanda" descrevendo a ordem entre chave Jira explícita, contexto de arquivo versionado e fallback legado
- `app/` — CLI: comando `check` fundido ao `doctor`. `doctor` agora valida pre-requisitos de ambiente (Node.js >= 18, pasta alvo gravavel, manifesto legivel), integridade dos assets `.github` e compara a versao instalada com a mais recente publicada no registry (`installedVersion`/`latestVersion`/`updateAvailable` no relatorio, fail-open e respeitando `ONEFISERV_AI_FLOW_NO_UPDATE_CHECK=1`)
- `app/` — CLI: painel "Assets" do `doctor` agora tambem conta (recursivamente, sem validar frontmatter) `hooks` (`.github/hooks`), `instructions` (`.github/instructions`) e `templates` (`templates/` na raiz do repo alvo, fora de `.github`). Os 3 campos sao sempre "ok" e nao influenciam o status geral do comando
- `app/docs/Install-doc.md` — nova seção "Dependencias entre assets" documentando o campo `dependencies` e o comportamento de fechamento transitivo
- `.github/skills/task-context-discovery/SKILL.md` — cache de sessão (`/memories/session/task-context.md`) passa a incluir `repo`/`worktree`/`head_sha`/`checkpoint` na chave de revalidação; campo renomeado `status` → `discovery_status`; nova seção "Checkpoint Durável por Task"
- `.github/agents/fiserv-plan.agent.md`, `fiserv-implementation.agent.md`, `fiserv-dod.agent.md` — criam/atualizam o checkpoint durável nas fases de aprovação de plano, implementação e decisão de DoD

### Removido
- `app/` — comando `check` do CLI (funcionalidade incorporada ao `doctor`, ver acima)

### Corrigido
- `app/` — dependência transitiva de testes atualizada para remover a vulnerabilidade do tinypool e alinhar o pacote com a linha segura do vitest
- `app/` — CLI instalador (`engineering-ai-sdlc-governance-installer`) agora funciona corretamente quando instalado via npm/Nexus. Problema: `__dirname` não estava disponível em CommonJS. Solução: adicionar `"type": "commonjs"` ao package.json e declarar `__dirname`/`__filename` no TypeScript. Lógica de busca de `.github` melhorada para procurar em múltiplos locais.
- `app/` — pacote npm do instalador agora inclui os assets de `.github` no tarball publicado. Problema: a publicação ocorria a partir de `app/`, mas os assets ficavam fora dessa pasta e não eram empacotados. Solução: scripts `prepack`/`postpack` para preparar e limpar `app/.github` durante `npm pack`/`npm publish`.

## 0.6.0

### Adicionado
- `.github/instructions/observability.md` — 3 novas seções: **Splunk — Formato e boas práticas** (source type, campos CIM, JSON single-line, taxonomia de eventos, anti-patterns), **Dynatrace — Integração e context propagation** (OneAgent auto-instrumentation, campos dt.trace_id/dt.span_id, context por stack, métricas, anti-patterns), **Correlação Splunk ↔ Dynatrace** (mapeamento cross-platform, exemplos SPL e DQL)
- `.github/instructions/guardrails.md` — novo guardrail **GR-OPS-07: Logging padronizado Splunk/Dynatrace** — JSON single-line com campos Splunk CIM + Dynatrace context propagation obrigatório
- `.github/instructions/quality-gates.md` — nova seção **Logging e Observabilidade** com 9 quality gates (JSON estruturado, campos Splunk CIM, Dynatrace context, zero console.log/System.out/print, Dynatrace RUM frontend)
- `.github/skills/structured-logging-.github/instructions/` — skill completo de validação de logging por stack (Java, Node.js, Python, Angular, React, Flutter) com checklists backend/frontend, exemplos bom/ruim e referências cruzadas
- `.github/hooks/logging-guard.json` — workspace hook com 2 PreToolUse (config de logging + código com console.log/print) e SessionStart que injeta política Splunk/Dynatrace
- `ci-hooks/logging-standards-check.sh` — CI hook que detecta System.out.println (Java), console.log (TS/JS), print() (Python), print/debugPrint (Dart) e verifica configuração de logger JSON

### Alterado
- `ci-hooks/pre-pr-check.sh` — fluxo expandido de 8 para 9 etapas com execução bloqueante de `logging-standards-check.sh` antes da validação OpenAPI
- `ci-hooks/readme.md` — inventário, fluxo e exemplo GitLab CI atualizados para incluir o gate de logging Splunk/Dynatrace
- `.github/instructions/java.instructions.md` — seção Logging expandida: MDC obrigatório (traceId, dt.trace_id, service, environment), JSON single-line Splunk, sanitização anti-Log Forging, taxonomia de eventos
- `.github/instructions/springboot.instructions.md` — nova subseção **Logging — Splunk/Dynatrace**: logback-spring.xml com Splunk CIM, Micrometer Dynatrace registry, W3C propagation, MDC filter dt.trace_id
- `.github/instructions/quarkus.instructions.md` — nova subseção **Logging — Splunk/Dynatrace**: quarkus-logging-json, additional-field Splunk CIM, OpenTelemetry Dynatrace exporter
- `.github/instructions/nodejs.instructions.md` — seção Logging expandida + nova subseção **Splunk/Dynatrace**: Pino com campos Splunk CIM, AsyncLocalStorage, middleware trace context, @dynatrace/oneagent-sdk
- `.github/instructions/python.instructions.md` — seção Logging expandida + nova subseção **Splunk/Dynatrace**: structlog com processors Splunk CIM, contextvars, FastAPI middleware, OpenTelemetry Dynatrace exporter
- `.github/instructions/angular.instructions.md` — nova seção **Logging e Monitoramento**: LoggingService centralizado, HttpInterceptor com tracing, ErrorHandler global, Dynatrace RUM (@dynatrace/dtrum-api-types)
- `.github/instructions/react.instructions.md` — nova seção **Logging e Monitoramento**: logger utility, Error Boundary com logging, hooks useLogger/useErrorTracking/usePerformanceMark, Dynatrace RUM, web-vitals
- `.github/instructions/flutter.instructions.md` — nova seção **Logging e Monitoramento**: AppLogger centralizado, error handling global (FlutterError.onError, PlatformDispatcher, runZonedGuarded), Dynatrace Mobile Agent (dynatrace_flutter_plugin)
- `.github/skills/logging-sensitive-data-check/SKILL.md` — adicionadas referências cruzadas para GR-OPS-07, observability.md seções Splunk/Dynatrace e skill structured-logging-standards

## 0.5.3

### Adicionado
- `.github/hooks/coverage-guard.json` — workspace hook que alerta ao editar código-fonte sem considerar cobertura ≥ 90% (GR-QUA-01); injeta política de coverage na sessão
- `.github/hooks/lint-guard.json` — workspace hook que alerta ao editar código para garantir 0 violações de lint; injeta padrões de lint por stack na sessão
- `.github/hooks/api-docs-guard.json` — workspace hook que alerta ao editar controllers/routes/specs para manter OpenAPI 3.0+ atualizada; injeta política contract-first na sessão
- `.github/hooks/resilience-guard.json` — workspace hook que alerta ao editar código de integração (clients, gateways, adapters) para garantir timeout, retry, circuit breaker, fallback e bulkhead
- `.github/hooks/code-review-guard.json` — workspace hook que injeta as 6 dimensões de code review (design, segurança, testes, performance, legibilidade, operabilidade) e critérios de blocking

### Alterado
- `.github/hooks/governance-guard.json` — expandido filePathPattern para proteger também arquivos `.json` em `.github/hooks/` (além de `.md`)
- `CATALOG.md` — adicionados 5 novos workspace hooks na seção Workspace Hooks

## 0.5.2

### Alterado
- Conteúdo canônico movido de `.github/repository/` para a raiz do repositório: `governance/`, `.github/instructions/`, `scripts/`, `templates/`, `CATALOG.md`, `CHANGELOG.md`, `OWNERS.md`, `README.md` e `VERSION`
- Diretório de hooks de automação renomeado de `hooks/` para `ci-hooks/` para separar claramente scripts de CI/CD dos hooks nativos do workspace em `.github/hooks/`
- Referências internas atualizadas para o novo padrão: raiz para conteúdo canônico, `.github/` para assets ativos de runtime e `ci-hooks/` para validações automatizadas

## 0.5.1

### Adicionado
- `.github/agents/task-reviewer.agent.md` — agent orquestrador de Definition of Done: sequência tester→security→architect(condicional)→reviewer, emite Relatório DoD com decisão APROVADO/BLOQUEADO
- `.github/instructions/task-definition-of-done.instructions.md` — instrução passiva com `applyTo: **/*.java, **/*.ts, **/*.py, **/*.dart`; 5 critérios DoD com checklist para PR

### Alterado
- `ci-hooks/pre-pr-check.sh` — expandido de 5 para 8 steps: adicionados [6/8] coverage-gate.sh, [7/8] openapi-validate.sh (condicional), [8/8] ai-tool-check.sh
- `.github/instructions/springboot.instructions.md` — adicionado `applyTo: **/*.java, **/pom.xml, **/application.yml, **/application*.properties`
- `.github/instructions/java.instructions.md` — adicionado `applyTo: **/*.java`
- `.github/instructions/testing.instructions.md` — adicionado `applyTo` para arquivos de teste por stack (Java/TS/Python/Dart)
- `.github/instructions/code-review.instructions.md` — adicionado `applyTo: "**"` para auto-injeção universal

## 0.5.0

### Adicionado
- `governance/ai-governance.md` — política mestre de IA: princípios, catálogo de ferramentas aprovadas, níveis de criticidade (L1/L2/L3), data residency, anti-complacência
- `governance/metrics-framework.md` — catálogo completo de métricas: DORA 5, qualidade, uso de IA, processo, frontend, governança, segurança
- `governance/dora-baselines.md` — definições DORA adaptadas ao contexto Fiserv com coleta via GitLab API
- `.github/instructions/ai-usage-policy.md` — regras técnicas por stack (Java/TS/Python/Flutter), checklist L2, template de PR, config VS Code
- `.github/skills/ai-assisted-development/SKILL.md` — skill de desenvolvimento assistido por IA com anti-padrões por stack
- `ci-hooks/ai-tool-check.sh` — hook de verificação de ferramentas de IA aprovadas (extensões, npm deps, config dirs)
- `ci-hooks/collect-metrics.sh` — hook de coleta de métricas DORA via GitLab API (Deployment Frequency, Lead Time, CFR)

### Alterado
- `.github/instructions/guardrails.md` — adicionado domínio IA (GR-AI-01 a GR-AI-04) e linhas no resumo de enforcement
- `governance/adoption-metrics.md` — adicionadas seções de métricas DORA, uso de IA e frontend/DS; ferramentas de coleta atualizadas
- `governance/agent-lifecycle.md` — adicionado design-system agent à tabela de owners
- `CATALOG.md` — registro de 10 novos assets (fase 1)
- `.github/instructions/slo-governance.md` — política de SLO: SLIs obrigatórios, error budget, alertas de burn rate, process
- `.github/instructions/supply-chain-security.md` — SBOM obrigatório, CVE policy, licenças, registros privados, integridade
- `.github/skills/slo-design/SKILL.md` — skill de design de SLOs (derivar SLIs, metas, error budget, alertas)
- `.github/skills/sbom-generator/SKILL.md` — skill de geração de SBOM por stack (Maven/npm/pip/Flutter)
- `ci-hooks/slo-definition-check.sh` — hook verificação de docs/slo.md antes de release
- `ci-hooks/sbom-check.sh` — hook verificação de SBOM e CVEs críticos/altos
- `ci-hooks/dependency-license-check.sh` — hook verificação de licenças de dependências
- `scripts/collect-dora-metrics.sh` — script de coleta DORA consolidada de múltiplos projetos GitLab
- `.github/skills/runbook-generator/SKILL.md` — skill geração de runbooks operacionais estruturados
- `.github/skills/hotfix-process/SKILL.md` — skill de processo de hotfix com checklist e merge-back
- `.github/skills/change-risk-assessment/SKILL.md` — skill de avaliação de risco de mudança (Risk Score 0-100)
- `.github/skills/technical-debt-mapper/SKILL.md` — skill mapeamento e priorização de dívida técnica
- `.github/skills/spike-documentation/SKILL.md` — skill documentação de spikes técnicos
- `templates/adr/README.md` — template de Architecture Decision Record com ciclo de vida

### Alterado (fase 3)
- `governance/operating-model.md` — adicionadas stacks React 18+, Angular 19+, Flutter 3.x à tabela
- `README.md` — versão atualizada para 0.5.0, stacks atualizadas, counts de assets corrigidos, design-system agent adicionado
- `CATALOG.md` — registro de todos os novos assets v0.5.0 (25 novos no total)

### Alterado
- `.github/instructions/guardrails.md` — adicionados GR-OPS-06 (SLO), GR-SEC-06 (SBOM), GR-SEC-07 (licenças) + enforcement table
- `governance/adoption-metrics.md` — adicionadas seções de métricas DORA, uso de IA e frontend/DS; ferramentas de coleta atualizadas
- `governance/agent-lifecycle.md` — adicionado design-system agent à tabela de owners
- `CATALOG.md` — registro de 10 novos assets

### Adicionado
- `.github/instructions/design-system-standards.md` — padrão de design system (tokens, cores, tipografia, espaçamento, componentes, Storybook)
- `.github/instructions/frontend-standards.md` — padrão de frontend (atomic design, estado, performance, CSS, i18n)
- `.github/instructions/accessibility-standards.md` — padrão de acessibilidade WCAG 2.1 AA
- `.github/instructions/react.instructions.md` — instruções React 18+ / TypeScript / Vite / Zustand / Storybook
- `.github/instructions/angular.instructions.md` — instruções Angular 19+ / PrimeNG / Tailwind / Signals
- `.github/instructions/flutter.instructions.md` — instruções Flutter 3.x / Riverpod / Material 3
- `.github/instructions/design-tokens.instructions.md` — instruções de consumo de design tokens cross-framework
- `.github/instructions/storybook.instructions.md` — instruções Storybook CSF 3.0 / Chromatic
- `.github/instructions/accessibility.instructions.md` — instruções práticas de acessibilidade por framework
- `.github/agents/design-system.agent.md` — agent guardião de design system (tokens, a11y, Storybook, paridade, release)
- `.github/skills/design-token-review/` — skill validação de design tokens
- `.github/skills/component-api-review/` — skill revisão de API de componentes
- `.github/skills/responsive-layout-review/` — skill revisão de layouts responsivos
- `.github/skills/react-component-.github/instructions/` — skill padrões de componentes React
- `.github/skills/angular-component-.github/instructions/` — skill padrões de componentes Angular
- `.github/skills/flutter-widget-.github/instructions/` — skill padrões de widgets Flutter
- `.github/skills/storybook-documentation/` — skill documentação Storybook
- `.github/skills/frontend-test-generator/` — skill geração de testes frontend
- `.github/skills/visual-regression-testing/` — skill testes de regressão visual (Chromatic/golden)
- `.github/skills/accessibility-testing/` — skill testes de acessibilidade
- `.github/skills/frontend-security-review/` — skill revisão de segurança frontend
- `.github/skills/design-system-release/` — skill release de design system
- `ci-hooks/design-token-check.sh` — hook detecção de tokens hardcoded
- `ci-hooks/accessibility-check.sh` — hook validação de acessibilidade (axe-core)
- `ci-hooks/storybook-check.sh` — hook validação de cobertura Storybook
- `ci-hooks/frontend-performance-check.sh` — hook validação de performance frontend
- `templates/frontend-react-app/` — template de aplicação React
- `templates/frontend-angular-app/` — template de aplicação Angular
- `templates/flutter-app/` — template de aplicação Flutter

### Alterado
- `.github/instructions/guardrails.md` — adicionado domínio Frontend/Design System (GR-FDS-01 a GR-FDS-05)
- `.github/instructions/quality-gates.md` — adicionadas quality gates de frontend
- `.github/instructions/AGENTS.md` — adicionadas referências a frontend e design system
- `ci-hooks/readme.md` — adicionados 4 novos hooks ao inventário
- `CATALOG.md` — registro de 29 novos assets

## 0.3.0

### Adicionado
- `.github/instructions/quality-gates.md` — quality gates numéricos obrigatórios
- `.github/instructions/guardrails.md` — 15 guardrails invioláveis (GR-SEC, GR-QUA, GR-OPS)
- `.github/instructions/code-review-standards.md` — padrão de code review com 6 dimensões
- `.github/instructions/documentation-standards.md` — padrões de documentação (README, ADR, runbook, changelog)
- `.github/instructions/nodejs.instructions.md` — instruções Node.js/TypeScript
- `.github/instructions/python.instructions.md` — instruções Python/FastAPI
- `.github/instructions/openapi.instructions.md` — instruções OpenAPI/Swagger
- `.github/instructions/docker.instructions.md` — instruções Docker/container
- `.github/instructions/code-review.instructions.md` — instruções de code review
- `.github/instructions/fortify.instructions.md` — instruções Fortify SAST/SCA
- `.github/skills/nodejs-service-.github/instructions/` — skill Node.js service standards
- `.github/skills/python-service-.github/instructions/` — skill Python service standards
- `.github/skills/docker-best-practices/` — skill Docker best practices
- `.github/skills/openapi-design/` — skill OpenAPI design
- `.github/skills/fortify-remediation/` — skill Fortify remediation
- `.github/skills/coverage-enforcement/` — skill coverage enforcement
- `ci-hooks/coverage-gate.sh` — gate de cobertura multi-stack
- `ci-hooks/fortify-gate.sh` — gate Fortify (0 C/H/M)
- `ci-hooks/openapi-validate.sh` — validação OpenAPI
- `ci-hooks/lint-check.sh` — lint multi-stack
- `ci-hooks/pr-description-check.sh` — validação de descrição de PR
- `governance/exception-process.md` — processo de exceção/waiver de guardrails

### Alterado
- Enriquecidos todos os 5 agents com skills invocados, decision trees, escalação e referências
- Enriquecidos 30 skills existentes com instruções detalhadas, checklists, exemplos e referências
- Enriquecidas 8 instructions existentes com regras específicas por stack
- Enriquecidos `pre-pr-check.sh` e `release-readiness-check.sh` com validações multi-stack
- Enriquecidos 6 arquivos de governance com métricas numéricas, SLAs, processos e templates
- `.github/instructions/testing-strategy.md` — meta 90%, pirâmide rígida, regras por stack
- `.github/instructions/secure-coding.md` — OWASP Top 10, SLAs, criptografia, Fortify
- `.github/instructions/api-standards.md` — OpenAPI 3.0+, idempotência, paginação, rate limiting
- `.github/instructions/branching-pr-policy.md` — naming, PR template, review matrix
- `.github/instructions/observability.md` — SLO/SLI, logs JSON, métricas RED, alertas
- `operating-model.md` — tabela de assets, stacks, quality gates, cadência
- `CATALOG.md` — inventário completo com tabelas, estado e stack
- `README.md` — quick start, quality gates, fluxo operacional, agents
- Conteúdo migrado para Português

## 0.2.0
- Renamed repository positioning to `engineering-sdlc-governance`
- Reframed the repository as Engineering-owned SDLC governance source of truth
- Added hooks directory and baseline hook scripts
- Added templates directory for service archetypes
- Added operating model and agent lifecycle governance documents
- Added testing strategy standard

## 0.1.0
- Initial baseline with governance, standards, instructions, agents, skills, examples, and scripts
