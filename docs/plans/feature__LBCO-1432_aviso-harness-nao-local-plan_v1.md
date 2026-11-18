# Plano: Aviso de harness não-Local nos agentes fiserv-*

> Adicionar, no início de todo agente `fiserv-*` invocado diretamente pelo usuário, uma verificação heurística de harness: se as ferramentas `vscode/*` não estiverem disponíveis na execução (indício de Copilot CLI, Cloud ou ferramentas desabilitadas), o agente emite um aviso padronizado e encerra o turno pedindo confirmação em texto antes de prosseguir. O protocolo fica centralizado em uma nova seção E da skill `environment-preflight`; nenhum campo novo no marcador `[1flow-usage]`.

**Branch**: `feature/LBCO-1432` | **Data**: 2026-11-16 | **Requisito/Spec**: solicitação do usuário nesta conversa (complemento ao escopo de ambiente do ADR-0013)
**Classificação de Risco**: 🟢 Baixo
**ADR necessário**: Não — extensão do protocolo de capacidade de ambiente já decidido no ADR-0013; não introduz biblioteca, padrão arquitetural nem alternativa com trade-off relevante
**Task Context**: Jira `LBCO-1432` consultado ao vivo ("Analise e ajuste de BOM no framework", status Development) — sem descrição; esta mudança é escopo complementar solicitado na conversa, não derivado da issue
**Arquivo do plano**: `docs/plans/feature__LBCO-1432_aviso-harness-nao-local-plan_v1.md` (repo onefiserv-flow-framework)

---

## Contexto Técnico

| Aspecto | Situação / decisão | Evidência ou pendência |
|---------|-------------------|-----------------------|
| Linguagem e versão | Markdown (agentes `.agent.md`, skills `SKILL.md`, instructions) | `.github/agents/`, `.github/skills/` |
| Dependências principais | Nenhuma nova | — |
| Persistência | N/A | — |
| Testes e ferramentas | `scripts/validate-skills.sh`; testes Vitest do CLI (`app/tests/frontmatter*.test.ts`) | `scripts/validate-skills.sh`, `app/vitest.config.ts` |
| Plataforma e tipo de projeto | Framework de governança para GitHub Copilot (VS Code Local, Copilot CLI, Cloud) | `AGENTS.md` |
| Metas de performance | N/A — checagem é inspeção da lista de ferramentas, sem chamada externa | — |
| Restrições | Sem alteração no `[1flow-usage]` (decisão do usuário); sem API oficial que exponha o harness ao agente — detecção é heurística | doc VS Code "Build with AI" (fetch 2026-11-16) não documenta identificação de harness |
| Escala e escopo | 15 agentes `fiserv-*` + 1 skill + 1 instruction + CHANGELOG + README de agentes | `.github/agents/*.agent.md` |

## Verificação de Governança

| Gate / padrão aplicável | Evidência antes do design | Resultado após o design | Ação necessária |
|------------------------|---------------------------|-------------------------|-----------------|
| Hooks de telemetria (Fase 0.0) | `1flow-sdlc update --check` → `ok=true` | Conforme | — |
| GR-SEC-01 / GR-SEC-03 | Sem secrets/PII no conteúdo | Conforme | — |
| GR-OPS-07 / GR-OPS-01 / GR-OPS-03 | Sem logging, endpoint ou integração | N/A justificado | — |
| `agent-tools-policy` | `tools:` não muda | Conforme | Nenhum `tools:` é alterado |
| `agent-model-policy` | `model:` não muda | Conforme | — |
| `ai-usage-telemetry` | Marcador obrigatório em todo turno, inclusive bloqueado | Conforme | Turno do aviso emite marcador com `outcome=blocked`, sem campo novo |
| Distribuição (manifest) | `skills/environment-preflight` já distribuído nos presets `cucumber`, `qa`, `backend-java`, `frontend-react`, `bankworks`; preset `zephyr-qtest-migration` só contém agente excluído | Conforme | Sem alteração em `app/manifest/assets-manifest.json` |

## Arquitetura da Solução

**Mudança arquitetural**: Não — apenas adiciona um passo de verificação comportamental aos agentes, reutilizando a skill `environment-preflight` existente; nenhuma fronteira, componente, persistência ou integração é criada/alterada.
**Arquitetura atual**: `environment-preflight` (`.github/skills/environment-preflight/SKILL.md`) centraliza resolução de branch (A), contrato de delegação (B), regras de subagente (C) e aviso de capacidade reduzida (D). Agentes referenciam a skill por seção.
**Arquitetura proposta**: nova **seção E — Verificação de harness** na mesma skill; cada agente elegível ganha um "Passo 0" de uma linha que referencia a seção E.

| Componente / módulo | Responsabilidade | Alteração planejada | Interfaces / dependências |
|---------------------|------------------|---------------------|---------------------------|
| `.github/skills/environment-preflight/SKILL.md` | Protocolo único de ambiente | alterado — seção E + `description` | Referenciado pelos agentes |
| 15 `.github/agents/fiserv-*.agent.md` | Agentes SDLC | alterado — Passo 0 | Seção E |
| `.github/instructions/agent-tools-policy.instructions.md` | Política para agentes | alterado — 1 regra | Novos agentes adotam a seção E |
| `fiserv-logger`, `fiserv-qtest`, `fiserv-zephyr-qtest-migration` | Agentes sem `vscode/*` em `tools:` | preservado — excluídos (decisão do usuário) | Ausência de `vscode/*` geraria falso positivo permanente |

**Regra da seção E (conteúdo a escrever)**:
1. **Escopo**: apenas agente top-level, na primeira resposta da conversa, antes de qualquer outra fase. Subagente (prompt contém `Branch:` ou foi invocado por outro `fiserv-*`) pula.
2. **Detecção**: Local ⇔ ao menos uma ferramenta `vscode/*` (`vscode/askQuestions`, `vscode/memory`) está presente na lista de ferramentas disponíveis desta execução — inspeção da lista, sem chamar a ferramenta. Ausente → tratar como não-Local.
3. **Ação se não-Local**: emitir o bloco padrão abaixo e **encerrar o turno** sem executar nenhuma outra fase (sem edição, terminal ou delegação); emitir `[1flow-usage]` com `outcome=blocked`.
4. **Resposta do usuário**: `continuar` (ou equivalente afirmativo inequívoco) → prosseguir com o fluxo normal e não repetir a verificação nesta conversa. Qualquer outra → orientar a reabrir no Chat do VS Code (tipo Local) e encerrar.
5. **Limitações documentadas**: heurística; falso positivo se o usuário desmarcou ferramentas `vscode/*` no seletor do Local (resolve com `continuar` ou reabilitando); em Cloud sem humano a execução para no aviso (comportamento aceito).

Bloco padrão (texto a incluir na skill):

```text
⚠️ Sessão fora do VS Code Local

Este agente fiserv-* foi projetado para o harness Local do VS Code (Chat view).
Nesta sessão as ferramentas vscode/* não estão disponíveis — indício de Copilot CLI, Cloud
ou ferramentas desabilitadas no seletor.

Impacto: sem perguntas interativas estruturadas, sem memória de sessão (/memories/session)
e, possivelmente, sem agent hooks e telemetria.

Responda "continuar" para prosseguir neste ambiente, ou reabra a tarefa no Chat do VS Code (tipo Local).
```

**Fluxos e contratos**: início do agente → Passo 0 (seção E) → [Local] fluxo atual inalterado / [não-Local] aviso + fim de turno → `continuar` → fluxo atual.
**Aspectos transversais**: sem dados sensíveis; telemetria inalterada (só `outcome=blocked` no turno do aviso).
**Compatibilidade e transição**: em Local, comportamento idêntico ao atual. Rollback: reverter o commit (somente Markdown).
**Decisões e alternativas**: escolhido sinal `vscode/*` (único observável sem API oficial); rejeitados: env vars/TTY (não documentados), novo campo `harness=` no marcador (fora do escopo por decisão do usuário), aviso não bloqueante (usuário optou por confirmação).

### Diagrama de Arquitetura

N/A — sem mudança arquitetural (apenas um passo de verificação em documentos de agente existentes).

## Estrutura do Projeto

```text
onefiserv-flow-framework/
├── .github/
│   ├── skills/environment-preflight/SKILL.md          # alterado — seção E + description
│   ├── instructions/agent-tools-policy.instructions.md # alterado — regra de adoção da seção E
│   └── agents/
│       ├── fiserv-architect.agent.md                  # alterado — Passo 0
│       ├── fiserv-ask.agent.md                        # alterado — Passo 0
│       ├── fiserv-cucumber-automate.agent.md          # alterado — Passo 0
│       ├── fiserv-cucumber-automator.agent.md         # alterado — Passo 0
│       ├── fiserv-cucumber-bdd.agent.md               # alterado — Passo 0
│       ├── fiserv-dba.agent.md                        # alterado — Passo 0
│       ├── fiserv-dod.agent.md                        # alterado — Passo 0
│       ├── fiserv-implementation.agent.md             # alterado — Passo 0
│       ├── fiserv-plan.agent.md                       # alterado — Passo 0 (antes da Fase 0.0)
│       ├── fiserv-qa-specification.agent.md           # alterado — Passo 0
│       ├── fiserv-release.agent.md                    # alterado — Passo 0
│       ├── fiserv-reviewer.agent.md                   # alterado — Passo 0
│       ├── fiserv-security.agent.md                   # alterado — Passo 0
│       ├── fiserv-techdocs.agent.md                   # alterado — Passo 0
│       ├── fiserv-tester.agent.md                     # alterado — Passo 0
│       ├── fiserv-logger.agent.md                     # existente — preservado (excluído)
│       ├── fiserv-qtest.agent.md                      # existente — preservado (excluído)
│       └── fiserv-zephyr-qtest-migration.agent.md     # existente — preservado (excluído)
├── docs/agents/README.md                              # alterado — troubleshooting "aviso de sessão fora do Local"
└── CHANGELOG.md                                       # alterado — Unreleased
```

**Decisão de estrutura**: regra única na skill já usada por todos os agentes (mesmo padrão das seções A–D); agentes só referenciam, evitando duplicação em 15 arquivos.
**Artefatos do plano**: `/memories/session/plan.md` e `docs/plans/feature__LBCO-1432_aviso-harness-nao-local-plan_v1.md`.

## Controle de Complexidade

N/A — sem complexidade adicional ou desvio.

## Fases de Implementação

### Fase 1 — Protocolo na skill

**Objetivo e critérios de aceite atendidos**: R1 (detecção), R2 (aviso + confirmação), R3 (subagente pula), R4 (sem campo novo no marcador)
**Pré-requisitos**: nenhum

1. Em `.github/skills/environment-preflight/SKILL.md`, inserir a seção **"E. Verificação de harness (Local vs. não-Local)"** entre a seção D e "Referências", com as regras 1–5 e o bloco padrão definidos acima.
2. Atualizar `description` do frontmatter acrescentando "e verificação de harness não-Local no início do agente" (mantendo uma linha, YAML válido).
3. Atualizar o item 3 de "Objetivo" da skill para citar o harness.

**Arquivos a modificar**
- `.github/skills/environment-preflight/SKILL.md` — seção E, `description`, Objetivo

**Verificação**
- `bash scripts/validate-skills.sh` → "Skills validadas com sucesso."
- Leitura: seção E contém escopo, detecção, ação, resposta e limitações; nenhuma menção a novo rótulo no `[1flow-usage]`

---

### Fase 2 — Passo 0 nos 15 agentes

**Objetivo e critérios de aceite atendidos**: R5 (aplicado a todos os `fiserv-*` elegíveis), R6 (excluídos os 3 sem `vscode/*`)
**Pré-requisitos**: Fase 1

1. Em cada um dos 15 agentes listados na árvore, inserir logo após o parágrafo de abertura (antes da primeira seção de fluxo) o bloco curto:
   "**Passo 0 — Verificação de harness**: se invocado diretamente pelo usuário (não como subagente), execute antes de qualquer outra etapa a seção E de `.github/skills/environment-preflight/SKILL.md`; se não for VS Code Local, emita o aviso e encerre o turno aguardando `continuar`."
2. Em `fiserv-plan.agent.md`, posicionar o Passo 0 antes de "Fase 0.0 — Hooks de telemetria".
3. Não alterar frontmatter (`tools:`, `model:`, `handoffs`).

**Arquivos a modificar**
- 15 `.github/agents/fiserv-*.agent.md` — Passo 0

**Verificação**
- `grep -l "seção E de \`.github/skills/environment-preflight" .github/agents/*.agent.md | wc -l` → 15
- O mesmo grep não retorna `fiserv-logger`, `fiserv-qtest`, `fiserv-zephyr-qtest-migration`
- `git diff --stat .github/agents` sem alterações em linhas de frontmatter
- `cd app && npm test` → suíte verde (inclui validação de frontmatter)

---

### Fase 3 — Política, CHANGELOG e troubleshooting

**Objetivo e critérios de aceite atendidos**: R7 (novos agentes adotam), documentação
**Pré-requisitos**: Fase 1 (paralelo com Fase 2)

1. `.github/instructions/agent-tools-policy.instructions.md` — nova regra em "Regras": agente com `vscode/*` em `tools:` inicia pelo Passo 0 (seção E de `environment-preflight`); agente sem `vscode/*` fica fora da verificação.
2. `CHANGELOG.md` — em `Unreleased`: "Adicionado" (seção E) e "Alterado" (15 agentes, política).
3. `docs/agents/README.md` — entrada curta de troubleshooting: "Agente pede `continuar` com aviso de sessão fora do VS Code Local" (causa, falso positivo por ferramentas desmarcadas, como resolver).

**Arquivos a modificar**
- `.github/instructions/agent-tools-policy.instructions.md`, `CHANGELOG.md`, `docs/agents/README.md`

**Verificação**
- Leitura dos três arquivos; links relativos válidos

---

### Fase 4 — Validação manual de comportamento

**Objetivo e critérios de aceite atendidos**: R1–R3
**Pré-requisitos**: Fases 1–3

1. VS Code Chat (Local) → `@fiserv-plan teste` → nenhum aviso; fluxo normal.
2. Sessão Copilot CLI (ou Local com `vscode/askQuestions` e `vscode/memory` desmarcados no seletor) → aviso exibido, turno encerrado, marcador com `outcome=blocked`; responder `continuar` → fluxo segue sem novo aviso.
3. `@fiserv-dod` em Local delegando a `fiserv-tester` → subagente não emite aviso.

**Verificação**
- Registrar resultado de cada cenário (sem declarar como executado antes de rodar)

---

### Fase Final — Validação DoD ⚠️ OBRIGATÓRIA

1. Concluídas todas as fases acima, invocar **obrigatoriamente**:
   ```
   @fiserv-dod Valide o DoD desta tarefa: Aviso de harness não-Local nos agentes fiserv-*
   ```
   Ou usar o botão **✅ Validate DoD** no agente `fiserv-plan`.
2. Aguardar decisão **APROVADO ✅** — sem aprovação, a tarefa não está concluída
3. Se **BLOQUEADO ❌**: corrigir os itens apontados e re-invocar `@fiserv-dod`

---

## Rastreabilidade e Estratégia de Testes

| Requisito / critério de aceite | Fase / arquivos | Nível e cenário de teste | Comando / evidência esperada |
|-------------------------------|----------------|-------------------------|-----------------------------|
| R1 — detectar não-Local pela ausência de `vscode/*` | F1 / skill | Manual — CLI ou ferramentas desmarcadas | Aviso exibido |
| R2 — aviso + parar até `continuar` | F1, F2 | Manual | Turno encerra; `continuar` retoma sem novo aviso |
| R3 — subagente não avisa | F1, F2 | Manual — DoD delegando | Sem aviso no retorno do subagente |
| R4 — sem campo novo no `[1flow-usage]` | F1 | Inspeção | Marcador só com rótulos da allowlist atual |
| R5 — 15 agentes referenciam a seção E | F2 | Estático | grep → 15 |
| R6 — 3 agentes excluídos inalterados | F2 | Estático | `git diff` vazio para os 3 |
| R7 — novos agentes adotam | F3 / policy | Inspeção | Regra presente na instruction |
| Regressão — Local sem mudança | F2 | Manual + `npm test` | Sem aviso; suíte verde |

---

## Definition of Done (DoD)

| # | Critério | Aplicável? | Como verificar |
|---|----------|------------|----------------|
| 1 | Cobertura ≥ 90% | N/A — sem código executável alterado | `cd app && npm test` apenas como regressão |
| 2 | Segurança | ✅ sempre | `@fiserv-security` — GR-SEC-01..07 |
| 3 | Resiliência | N/A — sem integração | — |
| 4 | OpenAPI | N/A — sem endpoint | — |
| 5 | Code Review | ✅ sempre | `@fiserv-reviewer` — zero [BLOCKING] |
| 6 | TechDocs | ✅ sempre | `docs/agents/README.md` (troubleshooting) + CHANGELOG |

> ⚠️ **Gate obrigatório**: ao concluir todas as fases, execute a **Fase Final — Validação DoD** acima ou use o botão **✅ Validate DoD**.
> A tarefa **NÃO está concluída** sem aprovação **APROVADO ✅** do `fiserv-dod`.

---

## TechDocs

**Feature slug**: `aviso-harness-nao-local`
**O que documentar**:
- Propósito do aviso e como a detecção funciona (heurística `vscode/*`)
- Como responder (`continuar`) e como evitar (abrir no Chat do VS Code Local)
- Agentes excluídos e por quê

**Arquivo principal**: `docs/agents/README.md` (seção de troubleshooting existente)
**Atualizar também**: `CHANGELOG.md`

---

## Riscos e Guardrails

| Item | Detalhe |
|------|---------|
| Guardrails aplicáveis | GR-SEC-01, GR-SEC-03 (conteúdo sem secrets/PII) |
| ADR necessário | Não |
| Escalação | nenhuma |
| SLO impact | Baixo — sessões Cloud sem humano param no aviso (aceito pelo usuário); falso positivo em Local com `vscode/*` desmarcado resolve com `continuar` |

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

- **Incluído**: seção E na skill, Passo 0 em 15 agentes, regra na política de agentes, CHANGELOG, troubleshooting
- **Excluído deliberadamente**: campo `harness=` no `[1flow-usage]` (decisão do usuário); `fiserv-logger`, `fiserv-qtest`, `fiserv-zephyr-qtest-migration` (sem `vscode/*`, decisão do usuário); distinção CLI vs. Cloud (sem sinal confiável); alteração do `hostType` da telemetria
- **Suposições**: ferramentas `vscode/*` não são expostas fora do harness Local do VS Code — não documentado oficialmente; validado apenas pelos testes manuais da Fase 4
