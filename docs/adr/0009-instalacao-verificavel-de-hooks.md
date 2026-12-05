# ADR-0009: Instalação verificável dos Git hooks de telemetria (fail-closed no setup, fail-open na coleta)

**Data**: 2026-10-14
**Status**: Aceito
**Contexto**: `onefiserv-flow-framework` (`app/src/cli/`, `app/src/doctor/`, `.github/hooks/usage-telemetry/`), adoção piloto em `onefiserv-flow-ui` e `onefiserv-flow-core`
**Decisores**: Time de plataforma AI SDLC (decisão do usuário responsável pela task, com parecer de `fiserv-architect`)
**Relacionado**: [ADR-0005](0005-dependencias-transitivas-presets.md) (fechamento de dependências do manifesto), [ADR-0011 da telemetria](../../.github/hooks/usage-telemetry/adr/0011-consolidacao-schema-1-0.md) (schema 1.0, remoção do post-commit)

---

## Contexto e problema

Uma inspeção direta (CLI 2.0.2, manifesto 1.0.0) confirmou que o fluxo de onboarding atual pode declarar sucesso sem que a telemetria de uso de IA jamais seja coletada:

1. `runInitOrHelp` (`app/src/cli/index.ts`) copia os assets selecionados e grava o recibo de instalação, mas nunca invoca `.github/hooks/usage-telemetry/install.sh` — o link `.git/hooks/pre-commit` nunca é criado por este caminho.
2. `runDoctor` (`app/src/doctor/runDoctor.ts`) apenas conta arquivos dentro de `.github/hooks` (`scanGithubAssets`); não inspeciona `.git/hooks/pre-commit`, `core.hooksPath` nem a cadeia de execução. Reprodução registrada nesta análise: `doctor --target <repo-sem-hook> --json` retornou `ok: true` e `hooks.total: 78` para um repositório comprovadamente sem `pre-commit` ativo.
3. `runSelfUpdate` (`app/src/update/runUpdate.ts`) atualiza apenas o pacote `onefiserv-ai-flow` via npm global — não atualiza os assets nem os hooks de um repositório já clonado.
4. O manifesto de presets seletivos (`cucumber`, `backend-java`) selecionava partes incompletas da cadeia de telemetria (pasta `hooks/usage-telemetry` sem o dispatcher/shim que vivem fora dela, ou apenas documentação da pasta); `frontend-react` não selecionava a cadeia de telemetria.

O resultado observável nos três repositórios do workspace, antes desta decisão: `onefiserv-flow-ui` e `onefiserv-flow-framework` sem `pre-commit` efetivo; `onefiserv-flow-core` com apenas o hook legado do DoD Gate (sem a etapa de telemetria).

**Drivers de decisão**:
- Garantir, sempre que uma entrada gerenciada (CLI local ou bootstrap de produto) declarar sucesso, que o Git realmente executa a cadeia completa — sem criar uma falsa sensação de cobertura.
- Nunca transformar ausência de coleta em bloqueio de commit: instalação (setup) e coleta (runtime) são estados distintos, com políticas de falha diferentes.
- Preservar hooks de terceiros, `core.hooksPath` compartilhado e o opt-out existente (`SKIP_USAGE_TELEMETRY`, `~/.1flow/telemetry/disabled`) — não tomar posse de configuração que não foi criada por este instalador.
- Reconhecer o limite real da garantia: nenhum mecanismo client-side impede `--no-verify`, remoção do hook após o onboarding, ou a ausência de transcript local. CI nunca prova completude ou autenticidade da coleta — apenas observa evidência já versionada.

---

## Decisão

1. **Fail-closed no setup local, fail-open na coleta em runtime.** `init`/`update --target <repo>` passam a garantir e validar os hooks de telemetria sempre que o preset selecionado incluir a cadeia (`hooks/usage-telemetry`); se a instalação/validação não puder ser concluída (Git ausente, permissão negada, dependência faltante, conflito com hook de terceiro não reconhecido), o comando termina com erro explícito e código de saída diferente de zero — nunca declara sucesso parcial como sucesso total. A coleta em si (`pre-commit-step.sh`/`aggregate.sh`) continua fail-open: falha de coleta nunca bloqueia um commit.
2. **Fechamento de dependências do manifesto** (mecanismo da ADR-0005) ganha a entrada `"hooks/usage-telemetry": ["hooks/pre-commit-dispatcher.sh", "hooks/pre-commit.d/10-usage-telemetry.sh"]`, e os presets `backend-java`/`frontend-react` passam a selecionar a pasta completa do coletor (antes, parcial ou ausente) — qualquer preset que prometa telemetria arrasta automaticamente o dispatcher e o shim que vivem fora da pasta `usage-telemetry`.
3. **Instalador único e idempotente como fonte da verdade**, reaproveitando `.github/hooks/usage-telemetry/install.sh` (já idempotente e preserva hook de terceiro/symlink desconhecido recusando sobrescrita) por um adaptador fino no CLI (via `execFile`, sem interpolação de shell). O `doctor` passa a inspecionar o destino real que o Git resolve (`core.hooksPath` efetivo, symlink/alvo do `pre-commit`) em vez de apenas contar arquivos, e oferece reparo explícito (`doctor --fix`) que nunca altera configuração global nem hook de terceiro.
4. **`update` sem alvo continua sendo apenas a atualização global do pacote npm** (ADR-0001, inalterada). Reconciliação local de um repositório já clonado é um modo explícito e separado (`update --target <repo>`), que não é acionado implicitamente pela atualização global.
5. **`core.hooksPath` global e integrações de terceiros nunca são alteradas automaticamente** — o instalador recusa conflito e orienta integração manual; isso limita a garantia a repositórios com configuração padrão de hooks, documentado como limite conhecido, não como lacuna de implementação.
6. **GitLab apenas sinaliza, nesta fase.** Um job informativo (`allow_failure: true`) observa evidência de telemetria já versionada no diff/MR (schema 1.0 vigente, sem exigir `post-commit`/SHA) e relata estado honesto (presente/válido, ausente/não verificável, inválido) — nunca bloqueia merge, nunca lê transcript, nunca infere “sem uso de IA” apenas pela ausência de arquivo.
7. **Escopo desta decisão**: framework (CLI, manifesto, instalador, doctor) e adoção piloto seletiva em `onefiserv-flow-ui`/`onefiserv-flow-core` (Makefile/bootstrap, sem overwrite de `.github` alterada). Homologação Windows nativo/Git Bash fica fora desta decisão.

---

## Alternativas consideradas

| Opção | Prós | Contras |
|-------|------|---------|
| Manter o estado atual (instalação manual via `install.sh`, `doctor` só conta arquivos) | Zero mudança de contrato | É exatamente a causa raiz do falso positivo reproduzido nesta ADR — onboarding pode "parecer pronto" sem nunca coletar nada |
| Tornar `core.hooksPath` global a estratégia de distribuição (um hook compartilhado para todos os repositórios da máquina) | Instala uma vez, cobre todos os repositórios | Toma posse de uma configuração que pode já existir por outro motivo corporativo; mistura hooks de repositórios não relacionados; difícil de isolar/revogar por repositório |
| Bloquear commits/push em CI quando a evidência de telemetria estiver ausente | Pressão máxima por adoção | Confunde ausência de evidência (pode ser opt-out legítimo, bot, ou commit sem uso de IA) com violação; contraria a decisão explícita do usuário de não bloquear nesta fase; arrisca bloquear merges legítimos por uma garantia que o client-side não pode cumprir de forma absoluta |
| Instalador único e idempotente reaproveitado pelo CLI, com `init`/`update --target` fail-closed e CI apenas informativo (escolhida) | Resolve a causa raiz sem introduzir um novo ponto de bloqueio não combinado com o usuário; preserva hooks de terceiros e opt-out | Não elimina `--no-verify` nem a remoção do hook após o onboarding; exige testes de matriz Git (worktree, `core.hooksPath`, conflito) para não regressar silenciosamente |

---

## Consequências

**Positivas**:
- Elimina o falso positivo reproduzido (`doctor` declarando `ok: true` sem hook efetivo).
- Fecha a cadeia de telemetria nos presets que a prometem (`cucumber`, `backend-java`, `frontend-react`) por construção, testável via `manifestIntegrity.test.ts`.
- Separa claramente dois estados (instalação vs. coleta) com políticas de falha distintas e documentadas, evitando que a ausência de métricas vire bloqueio de commit.
- Preserva hooks de terceiros, `core.hooksPath` compartilhado e o opt-out existente sem exceção.

**Negativas / Riscos**:
- Não é uma garantia absoluta: `--no-verify`, remoção do hook após o onboarding, ausência de transcript local e políticas de editor continuam fora do alcance de qualquer controle client-side.
- CI só observa evidência já versionada no diff/MR — nunca prova causalidade, completude ou autenticidade da coleta local; um relatório "ausente/não verificável" pode ser tanto uma falha real quanto um commit legítimo sem uso de IA ou opt-out.
- `init`/`update --target` fail-closed no setup aumenta a chance de falha visível durante onboarding em ambientes com `core.hooksPath` customizado ou hook de terceiro não reconhecido — tratado como erro explícito e acionável, não como regressão silenciosa, mas exige comunicação clara ao usuário afetado.
- Homologação Windows nativo/Git Bash não faz parte desta decisão; declarar suporte nesses ambientes sem testes dedicados seria uma afirmação não verificada.

---

## Conformidade

- GR-SEC-01 / GR-SEC-03: nenhum secret, PII/PCI ou conteúdo de transcript é lido, logado ou versionado por este instalador, pelo `doctor` ou pelo job informativo de CI.
- GR-OPS-07: eventos novos emitidos pelo instalador/doctor seguem `event.category`/`event.action` estruturados, sem caminho pessoal desnecessário.
- Mantém o contrato vigente da telemetria (schema 1.0, [ADR-0011](../../.github/hooks/usage-telemetry/adr/0011-consolidacao-schema-1-0.md)) — não reintroduz `post-commit` nem vínculo de SHA auto-referente no coletor.

---

## Referências

- [ADR-0001 — Auto-update do CLI e notificação passiva de nova versão](0001-auto-update-cli-e-notificacao-de-versao.md)
- [ADR-0005 — Dependências transitivas entre assets do manifesto de instalação](0005-dependencias-transitivas-presets.md)
- [ADR-0011 da telemetria — Consolidação do contrato em schema 1.0](../../.github/hooks/usage-telemetry/adr/0011-consolidacao-schema-1-0.md)
- `.github/hooks/usage-telemetry/install.sh`
- `app/src/doctor/runDoctor.ts`, `app/src/cli/index.ts`, `app/manifest/assets-manifest.json`
- `app/tests/manifestIntegrity.test.ts`
