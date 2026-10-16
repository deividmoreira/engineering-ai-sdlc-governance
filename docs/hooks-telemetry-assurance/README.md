# Instalação Verificável dos Hooks de Telemetria

> Feature: `hooks-telemetry-assurance` · ADR: [docs/adr/0009-instalacao-verificavel-de-hooks.md](../adr/0009-instalacao-verificavel-de-hooks.md) · Relacionado: [.github/hooks/usage-telemetry/README.md](../../.github/hooks/usage-telemetry/README.md) (coletor) e [ADR-0011 da telemetria](../../.github/hooks/usage-telemetry/adr/0011-consolidacao-schema-1-0.md) (contrato de dados vigente)

## Problema que esta feature resolve

Antes desta mudança, era possível completar `1flow-sdlc init`/`doctor` com sucesso aparente sem que a telemetria de uso de IA jamais rodasse: o CLI copiava os arquivos, mas nunca ativava o Git hook; `doctor` contava arquivos em `.github/hooks` sem verificar o destino real que o Git executa. Reproduzido nesta análise: `doctor --target <repo-sem-hook> --json` retornava `ok: true` com `hooks.total: 78`, mesmo sem `pre-commit` ativo.

## O que esta feature garante — e o que não garante

**Garante**:
- Toda entrada gerenciada (`init`, `update --target`, `doctor --fix`) que aplicar a cadeia de telemetria deixa o repositório com o hook `pre-commit` corretamente resolvido pelo Git (symlink para `pre-commit-dispatcher.sh`), ou falha de forma explícita e acionável.
- `doctor` distingue instalação ausente, quebrada, em conflito com hook de terceiro, ou `core.hooksPath` customizado — nunca declara sucesso genérico quando há um problema real.
- Hooks de terceiros, symlinks desconhecidos e `core.hooksPath` compartilhado nunca são alterados automaticamente — a instalação recusa e orienta integração manual.
- Worktrees são suportados corretamente: o caminho do hook é resolvido via `git rev-parse --git-path hooks/pre-commit` (compartilhado com o repositório principal), não um caminho fixo `.git/hooks`.

**Não garante (limites deliberados, ver ADR-0009)**:
- `git commit --no-verify` continua contornando qualquer hook — não há defesa client-side contra isso.
- Remover o hook manualmente depois do onboarding não é detectado até a próxima execução de `doctor`/`make dev` (`hooks-check`).
- CI (`ci-hooks/telemetry-evidence-check.sh`) observa apenas evidência já versionada no diff do MR — nunca prova que a coleta rodou, nem sua completude ou autenticidade. Ausência de evidência pode ser opt-out legítimo, bot, commit sem uso de IA, ou shallow clone, não necessariamente "hook não instalado".
- A instalação/coleta local continua respeitando o opt-out existente (`SKIP_USAGE_TELEMETRY`, `~/.1flow/telemetry/disabled`) sem fricção — esta feature nunca torna esses mecanismos menos acessíveis.

## Como usar

### CLI (`1flow-sdlc`)

```bash
# init falha explicitamente se o preset selecionado incluir telemetria e o hook não puder ser instalado
# (ex.: destino não é um repositório Git). Assets já copiados são preservados; o recibo de
# instalação não é gravado em caso de falha.
1flow-sdlc init --preset cucumber --target <repo> --yes

# doctor agora reporta o status real do hook de Git, não apenas a contagem de arquivos
1flow-sdlc doctor --target <repo>

# doctor --fix instala/repara os hooks (idempotente; nunca altera hook de terceiro/core.hooksPath)
1flow-sdlc doctor --target <repo> --fix

# update --target reconcilia hooks localmente — separado da atualização global do CLI via npm
1flow-sdlc update --target <repo> --check   # somente verifica
1flow-sdlc update --target <repo>           # instala/repara
```

### Scripts (sem depender do CLI global)

Como o diretório `.github/hooks/usage-telemetry/` é autocontido (ver README do coletor), qualquer repositório que já tenha recebido esse diretório pode instalar/verificar diretamente:

```bash
bash .github/hooks/usage-telemetry/install.sh --check   # somente verifica, nunca escreve
bash .github/hooks/usage-telemetry/install.sh           # instala/repara (idempotente)
```

### Makefiles dos repositórios piloto

`onefiserv-flow-ui` e `onefiserv-flow-core` ganharam os alvos `hooks-install` (fail-closed, executado por `make setup`) e `hooks-check` (reparo best-effort, executado por `make dev` — nunca bloqueia o início do servidor local):

```bash
make setup   # garante os hooks antes de instalar dependências; falha com mensagem acionável se não conseguir
make dev     # revalida/repara os hooks silenciosamente antes de subir o servidor; nunca bloqueia
```

Aplicado nesta implementação: `onefiserv-flow-ui` não tinha `pre-commit` ativo e passou a ter; `onefiserv-flow-core` tinha apenas o hook legado do DoD Gate (sem telemetria) e foi migrado automaticamente para o dispatcher completo, preservando o bloqueio do DoD Gate.

## Distribuição completa nos presets do manifesto

Presets que prometem telemetria (`cucumber`, `backend-java`, `frontend-react`) agora selecionam a cadeia completa (coletor + dispatcher + shim), fechada automaticamente pelo mecanismo de dependências transitivas do manifesto ([ADR-0005](../adr/0005-dependencias-transitivas-presets.md)). Antes, `cucumber` selecionava o coletor sem o dispatcher/shim (arquivos que vivem fora da pasta `usage-telemetry`), `backend-java` selecionava apenas documentação da telemetria (sem o coletor), e `frontend-react` não selecionava a cadeia. Coberto por `app/tests/manifestIntegrity.test.ts`.

## Sinalização no GitLab CI (informativa, nunca bloqueante)

`ci-hooks/telemetry-evidence-check.sh` (seguindo o mesmo padrão de distribuição dos demais `ci-hooks/*.sh` — copiar para o repositório de produto e registrar o job no `.gitlab-ci.yml` local, ver `ci-hooks/readme.md`) inspeciona o diff do MR por arquivos `.1flow/metrics/*.json` versionados e reporta presente/válido, ausente/não verificável ou inválido — **sempre com exit 0** e pensado para rodar com `allow_failure: true`. Nunca lê transcript de chat, nunca acessa `HOME` do desenvolvedor, nunca bloqueia merge.

**Pendência conhecida**: o job não foi registrado nos `.gitlab-ci.yml` dos três repositórios nesta entrega — isso exigiria validar o YAML expandido (com os includes corporativos) no GitLab CI Lint real, acesso que esta sessão de implementação não tinha. O script e os testes estão prontos; falta o time responsável pelo pipeline confirmar os nomes de stage corretos e registrar o job seguindo o exemplo em `ci-hooks/readme.md`.

## Limites de plataforma

Verificação feita apenas em macOS/Linux (bash, `git`, `jq`). Windows nativo/Git Bash não foi homologado nesta entrega — não declarar suporte sem testes dedicados.

## Testes

| Arquivo | Cobertura |
|---|---|
| `app/tests/manifestIntegrity.test.ts` | Fechamento de dependências do manifesto para presets que prometem telemetria |
| `.github/hooks/usage-telemetry/test-install.sh` | Instalação limpa, idempotência, conflitos (arquivo/symlink de terceiro), migração do hook legado, `core.hooksPath`, dispatcher ausente, worktree |
| `.github/hooks/usage-telemetry/test-aggregate.sh` | Suíte pré-existente do coletor (54 cenários) — sem regressão |
| `app/tests/gitHooks.test.ts` | Adaptador TS (`checkGitHooks`/`ensureGitHooks`/`usageTelemetryInstallerExists`) |
| `app/tests/runDoctor.test.ts` | Integração `doctor`/`doctor --fix` com a cadeia real de hooks |
| `app/tests/runLocalUpdate.test.ts` | `update --target` (reconciliação local) |
| `app/tests/cliCommandsIntegration.test.ts` | Ponta a ponta via binário real: `init` falha sem Git, `doctor --fix`, `update --target` |
| `ci-hooks/tests/test-telemetry-evidence-check.sh` | Checker de evidência do GitLab CI (indeterminado/ausente/válido/inválido, sempre exit 0) |
