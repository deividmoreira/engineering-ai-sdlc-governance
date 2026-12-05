# ADR-0012: Suporte a Windows nos agent hooks (wrapper `run-hook.ps1`)

**Data**: 2026-11-12
**Status**: Aceito
**Contexto**: `onefiserv-flow-framework` (`.github/hooks/*.json`, `.github/hooks/*/hooks.json`, `.github/hooks/run-hook.ps1`, `.github/hooks/lib/platform.sh`)
**Decisores**: Time de plataforma AI SDLC (decisão do usuário responsável pela task LBCO-1432)
**Relacionado**: [ADR-0011 — Normalização UTF-8 sem BOM e LF](0011-normalizacao-utf8-sem-bom-e-lf.md), [ADR-0012 da telemetria — Suporte Windows e lib compartilhada](../../.github/hooks/usage-telemetry/adr/0012-suporte-windows-e-lib-compartilhada.md)

---

## Contexto e problema

Os agent hooks do framework (guards consultivos, DoD Gate, task-context) são scripts `.sh`, configurados via `.github/hooks/*.json`/`*/hooks.json` com `"type": "command"` apontando diretamente para o script. Em macOS/Linux, o harness (VS Code/Copilot) executa o `.sh` via `/bin/sh`/`bash` sem problema. No **Windows**, isso quebra:

1. **Sem interpretador nativo de `.sh`**: o SO resolve a extensão pela associação de arquivo, normalmente abrindo o script no terminal do Git Bash (mintty) em vez de executá-lo como processo filho do harness.
2. **Nova janela por chamada**: cada invocação do hook abre uma janela mintty própria, sem repassar o stdin JSON que o hook espera — o script fica esperando entrada indefinidamente, e as janelas se acumulam a cada novo hook disparado (sintoma relatado: "abre várias janelas").
3. **`jq` sem suporte Windows**: o Git for Windows não empacota `jq`; quando instalado separadamente, `jq.exe` sem a flag `-b`/`--binary` emite `\r\n`, contaminando comparações de string feitas via `$(jq ...)` nos guards.
4. **Diagnóstico corrigido em campo**: um fix paliativo (`run-hook.ps1`, documentado em `temp/hooks-fix-windows/` durante a investigação desta tarefa) comprovou que localizar e invocar o `bash.exe` do Git for Windows de forma oculta, repassando stdin/stdout/stderr em UTF-8 sem BOM, resolve o problema de raiz — mas tinha lacunas: timeout fixo (`MaxSeconds=55`) não alinhado aos timeouts reais dos hooks (5–30s), nenhuma resolução de `jq` sem CRLF, e nenhum diagnóstico centralizado de falha.

---

## Decisão

1. **Oficializar o wrapper `.github/hooks/run-hook.ps1`**, com as correções identificadas:
   - `-MaxSeconds` configurado por entrada (menor que o `timeout` do harness), para que a mensagem de timeout do próprio wrapper apareça antes do harness encerrar o processo à força.
   - Log de diagnóstico best-effort em `%USERPROFILE%\.1flow\hooks-windows.log` (apenas nome do script e motivo — nunca o payload do hook), complementar ao aviso em stderr.
   - `MSYSTEM=MINGW64`/`CHERE_INVOKING=1` para o bash herdar o diretório de trabalho corretamente.
   - Mantido **ASCII-only** e sem BOM (um `.ps1` com caractere não-ASCII e sem BOM é lido com a codepage ANSI do console pelo PowerShell 5.1, corrompendo a saída).
   - Continua localizando o `bash.exe` do Git for Windows por múltiplas estratégias (`HOOK_BASH`, caminho de `git.exe`, registro, `ProgramFiles`, `LOCALAPPDATA`) e **excluindo explicitamente o bash do WSL** (`\System32\`), que não enxerga o repositório da mesma forma.
2. **Configuração por harness em cada `*.json`/`*/hooks.json`**: toda entrada `"type": "command"` ganha as chaves `"powershell"` (harness Copilot) e `"windows"` (harness Local, deprecado em fev/2027 — ver nota de revisão abaixo), com o mesmo valor, apontando para `run-hook.ps1 <script> -MaxSeconds <N>`. A chave `"command"` nunca é removida — continua sendo o caminho usado em macOS/Linux.
3. **Timeouts revisados** para absorver o custo de inicialização do PowerShell 5.1 (~0,5–1s) somado ao do próprio Git Bash: eventos de ciclo de vida (`SessionStart`, `UserPromptSubmit`, `Stop`, `SubagentStart`, `SubagentStop`, `PostToolUse`, `PreToolUse` dos guards individuais) sobem de 5/10s para 15s; o dispatcher consolidado de `PreToolUse` (que roda até 7 guards em um único processo) sobe de 15s para 30s. `-MaxSeconds` é sempre o timeout menos uma margem de 2s.
4. **`hooks/lib/platform.sh` como biblioteca compartilhada** (ver ADR-0011): todo script de agent hook que invoca `jq` passa a carregar essa lib (fail-open, `source ... 2>/dev/null || true`), que define um wrapper de `jq` sem CRLF apenas quando `onef_is_windows` — sem alteração de comportamento em macOS/Linux. Scripts que usavam `stat -f` (exclusivo do BSD) ou apenas `python3` passam a usar, respectivamente, `onef_file_mtime_human` (baseado em `date -r`, portável) e `onef_python` (resolve `python3`/`python`/`py -3` com probe funcional).
5. **Fail-open em toda a cadeia**: se o Git Bash não for encontrado, ou o processo exceder `-MaxSeconds`, o wrapper termina com `exit 0` — os guards são consultivos e nunca devem travar o editor. Para o **DoD Gate** (`PreToolUse`/`Stop` bloqueantes por natureza), isso significa que uma falha do wrapper deixa o gate **aberto silenciosamente** em vez de bloqueado — risco aceito e documentado (ver "Consequências"), mitigado pelo diagnóstico do `doctor` (ver ADR-0011/telemetria) que verifica a presença do Git Bash e do `run-hook.ps1`.
6. **Risco de política corporativa (`ExecutionPolicy`)**: `-ExecutionPolicy Bypass` só se aplica ao processo do wrapper, nunca à máquina. Se uma GPO corporativa definir `ExecutionPolicy` em nível de `MachinePolicy`/`UserPolicy`, ela prevalece e o wrapper falha ao iniciar — o `doctor` detecta esse estado e reporta como aviso. Contingência, se necessário no futuro: um wrapper equivalente em Node.js (dependência já presente no ambiente do CLI), sem depender do PowerShell — não implementado nesta decisão por não haver evidência de bloqueio real, apenas o risco teórico.

---

## Alternativas consideradas

| Opção | Prós | Contras |
|-------|------|---------|
| Manter apenas `"command"` (status quo) | Zero mudança | É exatamente a causa raiz do problema relatado — guards não funcionam no Windows |
| Script `.cmd`/`.bat` em vez de `.ps1` | Não depende do PowerShell | Sintaxe de batch é mais frágil para o que é necessário (stdin binário, encoding, process start oculto); PowerShell já é pré-requisito de fato em qualquer Windows moderno |
| Wrapper em Node.js desde já | Sem dependência de `ExecutionPolicy`; Node já é pré-requisito do CLI | Exige reescrever e revalidar em campo uma solução já comprovada (`run-hook.ps1`); fica como contingência documentada, não como escolha imediata |
| Oficializar `run-hook.ps1` com os ajustes identificados (escolhida) | Já validado em campo; menor esforço de implementação; cobre o problema relatado por completo | Depende do PowerShell e, em cenário raro, de uma GPO corporativa que bloqueie `ExecutionPolicy` por processo |

---

## Consequências

**Positivas**:
- Agent hooks (guards, DoD Gate, task-context) passam a funcionar no Windows sem abrir janelas nem travar o editor.
- `jq`/`python3`/`stat` deixam de ser pontos únicos de falha específicos de SO, graças à lib compartilhada.
- Diagnóstico centralizado (`%USERPROFILE%\.1flow\hooks-windows.log` + `doctor`) reduz o tempo de triagem de um hook "silenciosamente não executado".

**Negativas / Riscos**:
- Duplicação de comando (`command`/`powershell`/`windows`) em cada entrada — aceito como o único jeito de cobrir os dois harnesses sem quebrar quem ainda usa o Local (deprecado em fev/2027; **revisar e remover a chave `windows` após essa data**, mantendo apenas `powershell`).
- Fail-open do wrapper significa que o DoD Gate pode ficar aberto silenciosamente se o Git Bash não for encontrado — mitigado por diagnóstico, não eliminado.
- Timeouts maiores (15–30s) aumentam a latência percebida em caso de hook realmente travado, em troca de reduzir falsos timeouts por causa do custo de inicialização do PowerShell.
- `ExecutionPolicy` por GPO corporativa é um risco não totalmente eliminado — contingência (wrapper Node) documentada, não implementada.

---

## Conformidade

- GR-SEC-01 / GR-SEC-03: o wrapper nunca loga o payload stdin do hook (apenas nome do script e motivo da falha); `-ExecutionPolicy Bypass` é escopado ao processo, nunca altera política de máquina.
- Mantém o contrato fail-open dos hooks consultivos (ADR-0002/ADR-0009): nenhuma mudança nesta decisão transforma um guard consultivo em bloqueante, nem vice-versa.

---

## Referências

- [ADR-0011 — Normalização UTF-8 sem BOM e LF para JSON do DoD e da telemetria](0011-normalizacao-utf8-sem-bom-e-lf.md)
- [ADR-0012 da telemetria — Suporte Windows e lib compartilhada](../../.github/hooks/usage-telemetry/adr/0012-suporte-windows-e-lib-compartilhada.md)
- [Plano de implementação (v2)](../plans/feature__LBCO-1432_padronizacao-utf8-sem-bom-e-lf-plan_v2.md)
