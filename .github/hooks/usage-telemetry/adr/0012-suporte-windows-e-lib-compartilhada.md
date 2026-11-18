# ADR-0012: Suporte a Windows e dependência de lib compartilhada (amenda ADR-0004)

## Status
Aceita

## Contexto

A telemetria de uso de IA não funcionava de forma confiável no Windows (Git Bash/MSYS). Uma investigação (ver [docs/plans/feature__LBCO-1432_padronizacao-utf8-sem-bom-e-lf-plan_v2.md](../../../../docs/plans/feature__LBCO-1432_padronizacao-utf8-sem-bom-e-lf-plan_v2.md)) identificou as causas:

1. **Instalação (`install.sh`)**: usava `ln -sf` para instalar `.git/hooks/pre-commit`. No Git Bash/MSYS, sem modo desenvolvedor habilitado, `ln -s` é silenciosamente convertido numa **cópia** do arquivo-alvo. O `--check` reconhecia apenas symlinks, então classificava a cópia como "arquivo customizado" (hook de terceiro) — a instalação nunca se completava, e a reinstalação se recusava a sobrescrever.
2. **CLI (`app/src/hooks/gitHooks.ts`)**: invocava `execFile("bash", ...)` — no Windows, o `bash` resolvido implicitamente pelo PATH costuma ser o do WSL (em `System32`), que não enxerga o repositório da mesma forma que o Git Bash.
3. **Python**: `tel_json_escape`, `tel_workspace_storage_dirs` e a extração de marcadores só procuravam `python3`. No Windows, o comum é `python`/o launcher `py -3`, e `python3` frequentemente é o stub quebrado da Microsoft Store (presente no PATH, mas falha ao executar).
4. **`jq`**: o Git for Windows não o empacota. Quando instalado separadamente sem a flag `-b`/`--binary`, `jq.exe` emite `\r\n`, contaminando comparações de string feitas via `$(jq ...)`.
5. **Resolução de URI/caminho**: `file:///c%3A/Users/...` (URI de workspace do VS Code no Windows) decodificava para `/c:/Users/...` — nunca comparável com o `repo_root` resolvido via `git rev-parse --show-toplevel`.

## Decisão

1. **Shim gerenciado em vez de symlink** (`onef_install_precommit_shim`/`onef_precommit_status` em `.github/hooks/lib/platform.sh`): grava `.git/hooks/pre-commit` como um script `sh` simples (`exec bash <dispatcher>`), identificado por um marcador de comentário (`# 1flow-sdlc managed pre-commit shim v1`), portátil em qualquer SO e sem exigir privilégio no Windows. `install.sh` passa a reconhecer e migrar automaticamente: shim atual (OK), symlink para o dispatcher (migra), symlink legado do DoD Gate (migra), **cópia legada feita pelo MSYS** (detectada por comparação de conteúdo via `cmp`, com fallback textual para delegadores escritos à mão — migra). Hook de terceiro / `core.hooksPath` customizado continuam recusados, como antes.
2. **`resolveBash()` no CLI** (`app/src/hooks/resolveBash.ts`): em macOS/Linux, identidade (`"bash"`). No Windows, localiza o `bash.exe` do Git for Windows (via `HOOK_BASH`, `where git.exe` subindo até 3 níveis, registro do `GitForWindows`, `%ProgramFiles%`, `%LOCALAPPDATA%`) e **exclui explicitamente candidatos em `System32`** (bash do WSL).
3. **`onef_python()` em `platform.sh`**: resolve `python3` → `python` → `py -3` com **probe funcional** (`-c 'import sys'`), não apenas `command -v` — rejeita o stub quebrado da Microsoft Store. Usado em `tel_json_escape`, `tel_workspace_storage_dirs`, `tel_extract_markers_all` (`lib/common.sh`) e na ordenação de transcripts por mtime (`aggregate.sh`).
4. **Wrapper de `jq` em `platform.sh`**: no Windows (`onef_is_windows`), sombra o binário `jq` com uma função que usa `jq -b` quando suportado (jq ≥ 1.6), ou filtra `\r` explicitamente como fallback — preservando o exit code real via `PIPESTATUS`. Em macOS/Linux, a função nem é definida; comportamento idêntico ao anterior.
5. **Resolução de URI/caminho** (`lib/common.sh`): `uri_to_path` agora remove a barra inicial antes de uma letra de drive do Windows (`/c:/...` → `c:/...`); a comparação usa `os.path.normcase(os.path.realpath(...))` em vez de `os.path.realpath(...) ==`, tolerando diferença de caixa/separador; o `repo_root` é convertido para a forma mista do Windows (`onef_path_mixed`, via `cygpath -m`) antes da comparação. Em macOS/Linux, `normcase`/`cygpath` ausente são identidade — comportamento inalterado.
6. **Override `ONEFLOW_IDE_STORAGE_ROOT`** em `tel_ide_storage_root()`: permite testes (e operação manual) simularem/sobrescreverem a raiz de `workspaceStorage`, sem depender de `uname`/`APPDATA` reais — usado pelos cenários de teste que simulam o Windows em macOS/Linux.
7. **Amenda ao ADR-0004** (layout portável self-contained): a telemetria passa a depender de `.github/hooks/lib/platform.sh`, que vive **fora** de `.github/hooks/usage-telemetry/`. Desvio deliberado e aprovado: a lib de portabilidade é compartilhada por **todos** os grupos de hooks do framework (guards, DoD Gate, task-context), não apenas pela telemetria — duplicá-la dentro de `usage-telemetry/` para preservar o "self-contained" original criaria divergência entre cópias. A dependência é declarada explicitamente no manifesto do CLI (`app/manifest/assets-manifest.json`, `hooks/usage-telemetry` → `hooks/lib`) para que nenhum preset a omita. Todo carregamento de `platform.sh` é fail-open (`[[ -f ]] && source ... || true` — nunca `source ... || true` sozinho, que não protege sob `set -e` quando o arquivo está ausente).

## Alternativas consideradas

| Opção | Prós | Contras |
|-------|------|---------|
| Manter `ln -s` e apenas documentar a limitação do Windows | Zero mudança | Não resolve o problema relatado; instalação no Windows continua inoperante |
| Duplicar as funções de portabilidade dentro de `usage-telemetry/lib/common.sh`, sem depender de `hooks/lib/platform.sh` | Preserva o "self-contained" literal do ADR-0004 | Duplicação com os 14+ agent hooks que precisam da mesma lógica (wrapper de jq, resolver de Python) — drift garantido entre cópias |
| Lib compartilhada em `hooks/lib/` (escolhida) | Única fonte da lógica de portabilidade para toda a cadeia de hooks | Amenda o ADR-0004 (a telemetria deixa de ser 100% self-contained) — aceito e documentado aqui |
| Baixar `jq`/Python automaticamente no Windows | Elimina o pré-requisito manual | Risco de supply chain; fora do escopo desta decisão |

## Consequências

- (+) Instalação da telemetria funciona no Windows sem exigir modo desenvolvedor/privilégio administrativo.
- (+) `jq`/Python deixam de ser pontos únicos de falha específicos de SO — a mesma lib beneficia todos os agent hooks, não só a telemetria.
- (+) Testável em macOS/Linux via stubs de PATH (`uname`, `jq`, `python3`) e override `ONEFLOW_IDE_STORAGE_ROOT`, sem exigir uma máquina Windows real para a maior parte dos cenários.
- (-) O ADR-0004 (self-contained) deixa de ser estritamente verdadeiro — a telemetria agora depende de `hooks/lib/platform.sh`. Mitigado pela declaração explícita no manifesto e por este ADR documentar o desvio.
- (-) A comparação de caminho Windows via `os.path.realpath`/`normcase` só se comporta como semântica Windows de fato quando o Python que a executa roda nativamente no Windows (`ntpath`) — não é 100% verificável em CI macOS/Linux; a transformação da URI (`uri_to_path`) é testada isoladamente, e o pipeline completo depende de validação manual em Windows real (ver plano de implementação, matriz manual).

## Referências

- [ADR-0004 — Layout Portável Self-Contained](0004-layout-portavel-self-contained.md) (amendado por este ADR)
- [docs/adr/0012-suporte-windows-hooks.md](../../../../docs/adr/0012-suporte-windows-hooks.md) — suporte a Windows nos agent hooks (`run-hook.ps1`)
- [docs/adr/0011-normalizacao-utf8-sem-bom-e-lf.md](../../../../docs/adr/0011-normalizacao-utf8-sem-bom-e-lf.md) — normalização de encoding

## Adendo (2026-11, LBCO-1432)

Um diagnóstico ao vivo em máquina Windows (Git Bash/MSYS2) identificou que, mesmo com as correções acima, a coleta ainda podia falhar de forma **completamente silenciosa**: `~/.1flow/telemetry/claims.json` permanecia `{"turns": {}}` para sempre e nenhum arquivo de métricas era gerado, sem nenhuma linha em `collector.log`.

**Causa raiz**: o `python.exe` nativo do Windows, ao escrever no stdout redirecionado — mesmo dentro do Git Bash —, traduz `\n` em `\r\n` (CRLF), um comportamento do modo texto do runtime em C, não um defeito do script Python em si. Isso corrompia toda linha da lista de transcripts ordenados por data de modificação (`aggregate.sh`, Passo 1b) com um `\r` residual no final do caminho; a checagem `[[ -f "$transcript_path" ]]` do Passo 2 falhava para **todas** as sessões, sem gerar nenhum erro (o `stderr` do Python já ia para `/dev/null`, e não havia nenhum log de degradação para esse caso).

Um segundo defeito, independente e anterior a este diagnóstico, agravava o cenário: em `tel_workspace_storage_dirs()`, apenas o `repo_root` era convertido para a forma mista do Windows antes de ir para o Python — o `storage_root` (raiz de `workspaceStorage`) era repassado cru, uma assimetria que podia impedir a resolução do hash do workspace em certos layouts de caminho.

**Regra adotada para toda fronteira bash ↔ Python nativo nesta pasta** (`lib/common.sh`, `aggregate.sh`) e em consumidores que seguem o mesmo padrão (`dod-gate/subagent-reviewer-start.sh`):

1. **Entrada**: todo caminho repassado ao Python nativo vai na forma mista (`C:/...`), seja por argumento de linha de comando, seja — especialmente — dentro de um **arquivo** (a conversão automática de argv do MSYS não se aplica a conteúdo de arquivo). Quando a entrada é uma **lista** de caminhos (ex.: transcripts candidatos), a conversão é feita **em lote** — uma única chamada de `cygpath -m -f` (`onef_path_mixed_list`, `hooks/lib/platform.sh`) — para não abrir um processo por item no pre-commit.
2. **Saída**: todo heredoc ou `-c` cujo stdout é consumido pelo bash chama `sys.stdout.reconfigure(newline='\n', encoding='utf-8')` logo após os imports (ignorado com segurança em Python < 3.7, via `try/except`).
3. **Leitura no bash**: como rede de segurança — mesmo com a Regra 2 aplicada —, todo consumidor remove um `\r` residual da saída do Python antes de usá-la (comparação, `[[ -f ]]`, etc.), e uma falha de ordenação ou de execução do Python passa a ser **registrada** (`tel_log_degraded`, contagem apenas — nunca o caminho em si) e a usar um plano B, em vez de produzir um resultado vazio em silêncio.

Esta regra é aditiva às decisões originais deste ADR (não as substitui) e deve ser seguida por qualquer novo ponto de integração bash ↔ Python introduzido nesta pasta.

