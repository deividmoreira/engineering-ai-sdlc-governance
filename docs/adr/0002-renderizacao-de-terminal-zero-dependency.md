# ADR-0002: Animações e painéis de terminal com renderização zero-dependency

**Data**: 2026-09-01
**Status**: Aceito
**Contexto**: CLI `onefiserv-ai-flow` (app/)
**Decisores**: Time de Engineering Enablement (via sessão de implementação assistida)
**Spike relacionado**: N/A

---

## Contexto e problema

A saída de `--help` já havia sido normalizada com painéis Unicode (bordas estilo Typer/Rich) e cores da marca Fiserv. O restante dos comandos (`init`, `doctor`, `check`, `update`) ainda usava texto plano e não dava nenhum feedback visual durante operações potencialmente demoradas (coleta/cópia de arquivos, consulta a registry, `npm install -g`). O pedido era estender o mesmo padrão visual a todos os comandos e adicionar animação (spinner/step tracker) nas etapas de I/O.

**Drivers de decisão**:
- Manter a experiência de terminal consistente com o `--help` já existente
- Não comprometer o contrato `--json`, que é a interface estável para automação/CI
- Preservar a característica do pacote de ter **zero dependências runtime** (só `devDependencies` hoje)
- Funcionar corretamente em TTY interativo, em pipes/CI e com `NO_COLOR`

---

## Opções consideradas

### Opção 1 — Bibliotecas de mercado (`ora` + `cli-table3` + `picocolors`)

**Prós**: menos código próprio para manter; `ora`/`cli-table3` são maduras e amplamente usadas.

**Contras**: adiciona 3 dependências (e suas transitivas) ao pacote publicado globalmente via `npm install -g`, aumentando a superfície de supply-chain (CVEs, auditoria de licença) exatamente no artefato que hoje é auditável com zero dependências — trade-off que o time optou por não pagar.

### Opção 2 — Zero-dependency, ANSI puro (escolhida)

**Prós**: mantém o pacote sem dependências runtime; reaproveita o padrão já usado em `banner.ts`/`helpPanels.ts` (códigos ANSI truecolor `\x1b[38;2;r;g;bm`); código 100% sob controle e testável sem mocks de biblioteca externa.

**Contras**: mais código próprio (spinner, step tracker, wrap de texto) para manter e testar.

### Opção 3 — Híbrido (zero-dep para spinner/painéis, uma lib mínima só para cores)

**Prós**: reduziria um pouco o código de cor.

**Contras**: ainda introduz uma dependência nova para resolver um problema já resolvido internamente (`ansiColors.ts` já existia desde a Fase 1 do `--help`); benefício marginal não justificou a dependência.

---

## Decisão

**Opção escolhida**: Opção 2 — renderização 100% zero-dependency, em ANSI puro, com detecção adaptativa de contexto (TTY interativo × `plain` não-TTY/CI/`NO_COLOR` × `silent` `--json`).

### Justificativa

O CLI é instalado globalmente (`npm install -g onefiserv-ai-flow`) em máquinas corporativas; cada dependência runtime nova é superfície de supply-chain adicional que precisa ser auditada. Como o padrão ANSI já estava validado e testado no `--help` (banner + `helpPanels.ts`), estendê-lo foi a opção de menor risco e maior consistência.

### Condições de revisão

Esta decisão deve ser revisada se:
- For necessário suporte a terminais que não interpretam ANSI truecolor (24-bit) de forma alguma — hoje o fallback é apenas "sem cor", não "cor de 16 cores"
- O escopo de UI de terminal crescer a ponto de justificar um framework completo (ex.: migração para Ink/React, como já existe no `ai-sdlc-cli`)

---

## Decisão de design: modos de saída (`rich` / `plain` / `silent`)

`ansiColors.ts` centraliza `resolveOutputMode(jsonMode)`:
- **`silent`** — modo `--json`: nenhuma animação é escrita, em nenhum stream. Protege o contrato de automação.
- **`plain`** — fora de TTY interativo, ou `CI`/`NO_COLOR` setados: cada transição de estado vira uma linha nova (append-only), sem sequências de cursor. Seguro para pipes e logs de CI.
- **`rich`** — TTY interativo sem `NO_COLOR`/`CI`: spinner animado (frames braille, 80ms) e step tracker com redesenho ao vivo (movendo o cursor para cima e reescrevendo o bloco).

Toda animação escreve exclusivamente em `stderr`; `stdout` fica reservado para o resultado humano ou o JSON, garantindo que scripts que capturam `stdout` nunca recebam ruído de animação.

---

## Consequências

### Positivas
- Nenhuma dependência runtime nova adicionada ao pacote publicado
- Comportamento consistente em TTY, pipe/CI e `--json`, testado explicitamente nos três modos
- `stdout`/`stderr` continuam separados como já era convenção no módulo (`update/notifier.ts` já escrevia em `stderr`)
- Código de cor centralizado (`ansiColors.ts`) elimina a duplicação identificada em code review anterior

### Negativas / Limitações
- Mais código próprio para manter (spinner.ts, stepTracker.ts, painéis extras) do que usar uma lib pronta
- Sem suporte a paleta de 16 cores como fallback — terminais sem truecolor apenas não verão cor (texto permanece legível)

### Riscos
- **ANSI injection via texto renderizado**: `renderStatusPanel`/`renderPanel`/`StepTracker`/`Spinner` exibem paths de arquivo arbitrários (ex.: `doctor --target <repo>`, `summary.ts`) — uma fonte real de texto não confiável, não apenas nomes de arquivo pré-validados. A revisão de segurança (`fiserv-security`) confirmou o risco e a mitigação implementada é a função `sanitizeForTerminal()` (`src/cli/ansiColors.ts`), que remove caracteres de controle/ESC do texto antes da renderização; aplicada em todos os renderizadores de `helpPanels.ts`, em `StepTracker.formatStep` (`stepTracker.ts`) e em `Spinner.render`/`start`/`update`/`finish` (`spinner.ts`). Coberto por testes em `tests/ansiColors.test.ts` (`describe("sanitizeForTerminal")`) e `tests/helpPanels.test.ts` (labels/paths maliciosos contendo `\x1b[2J`, OSC 8, etc.)
- **Cursor oculto após interrupção**: `Ctrl+C` durante o spinner poderia deixar o terminal com o cursor invisível — mitigado com handler de `SIGINT` que restaura o cursor antes de encerrar o processo
- **Vazamento de escape em CI**: mitigado pelo modo `plain` ser o padrão sempre que `CI` estiver definido, independentemente de TTY

---

## Implementação

**Passos de implementação**:
1. `src/cli/ansiColors.ts` — paleta Fiserv + `colorize`/`isColorEnabled`/`resolveOutputMode`, extraído de `banner.ts` (fonte única, elimina duplicação); `sanitizeForTerminal` remove caracteres de controle/ESC de texto originado de paths de arquivo (mitigação de ANSI injection, ver seção "Riscos")
2. `src/cli/helpPanels.ts` — `renderStatusPanel`, `renderKeyValuePanel`, `renderListPanel`, `renderTextPanel`, além do `renderPanel` já existente; `wordWrap` com corte duro para tokens sem espaço (paths longos)
3. `src/cli/spinner.ts` — spinner de linha única em `stderr`, frames braille, cursor oculto/restaurado, handler de `SIGINT`
4. `src/cli/stepTracker.ts` — árvore de etapas com estado ao vivo, adaptado do `StepTracker` do spec-kit (sem dependência do Rich)
5. Normalização de `doctor`, `check`, `init` (resumo) e `update`/notificação de update para os novos painéis, preservando integralmente o contrato `--json`
6. Integração de `StepTracker` em `init`/`doctor`/`check` e `Spinner` em `update` (hooks `onCheckingRegistry`/`onInstalling` em `runSelfUpdate`)

**Responsável**: fiserv-implementation (sessão assistida)

---

## Referências

- [app/docs/Install-doc.md](../../app/docs/Install-doc.md) — seção "Experiência de terminal"
- [app/src/cli/ansiColors.ts](../../app/src/cli/ansiColors.ts), [helpPanels.ts](../../app/src/cli/helpPanels.ts), [spinner.ts](../../app/src/cli/spinner.ts), [stepTracker.ts](../../app/src/cli/stepTracker.ts) — implementação
- `spec-kit/src/specify_cli/__init__.py` (`StepTracker`, `Live`, `Progress`) — referência de padrão de UX
- `ai-sdlc-cli/src/lib/progress.ts`, `src/lib/colors.ts` — referência de padrão zero-dependency em Node
