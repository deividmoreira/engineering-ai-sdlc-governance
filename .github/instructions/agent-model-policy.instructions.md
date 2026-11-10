---
applyTo: ".github/agents/**/*.agent.md"
description: "Política de seleção de modelo (LLM) dos agentes Fiserv SDLC. Consulte ao criar ou alterar arquivos .agent.md, ao ajustar o campo model, quando um modelo for renomeado/removido do seletor do Copilot, ou ao diagnosticar por que um agente está rodando no modelo errado ou em modo Auto."
---

# Política de Modelos dos Agentes SDLC

Define qual modelo cada agente `.github/agents/*.agent.md` deve usar, eliminando a variabilidade do modo **Auto** — que pode selecionar modelos inadequados para tarefas de raciocínio profundo ou para gates que bloqueiam entrega.

## Como o VS Code resolve o campo `model`

| Cenário | Comportamento |
|---|---|
| `model` é uma **lista** | O VS Code tenta cada nome **em ordem** e usa o primeiro disponível |
| `model` **omitido**, agente invocado pelo usuário | Usa o modelo selecionado no seletor (modo Auto) |
| `model` **omitido**, agente rodando como subagente | Herda o modelo do chat pai |
| Nenhum modelo da lista existe | Cai no comportamento default (seletor) |

Prioridade oficial em subagentes: (1) parâmetro explícito do `runSubagent` → (2) `model` do `.agent.md` → (3) modelo do chat pai.

> **Não use `model: inherit`.** Esse valor não existe na documentação do VS Code. Para obter herança/Auto, **omita o campo** — é o comportamento oficial equivalente.

## Tiers

Sempre usar o **nome qualificado** `Nome do Modelo (vendor)`, ex.: `Claude Opus 5 (copilot)`.

| Tier | Quando usar | Lista `model` |
|---|---|---|
| **A — Raciocínio profundo / gate crítico** | Planejamento e gates que bloqueiam a entrega | `['Claude Opus 5 (copilot)', 'GPT-5.6 Sol (copilot)', 'Claude Opus 4.8 (copilot)']` |
| **B — Análise / gate padrão** | Verificações estruturadas e checklists técnicos | `['GPT-5.6 Sol (copilot)', 'Claude Sonnet 5 (copilot)', 'GPT-5.6 Terra (copilot)']` |
| **C — Código** | Agentes que escrevem ou alteram código | `['Claude Sonnet 5 (copilot)', 'GPT-5.3-Codex (copilot)', 'GPT-5.6 Terra (copilot)']` |
| **Auto** | Consulta read-only e geração de texto | campo `model` **omitido** |

Cada lista é ordenada por profundidade de raciocínio, com um fallback de outro fornecedor — se um modelo for renomeado ou removido, o agente continua funcionando.

## Atribuição atual

| Agente | Tier | Motivo |
|---|---|---|
| `fiserv-plan` | A | Raciocínio longo multi-arquivo; a qualidade do plano condiciona todo o fluxo |
| `fiserv-security` | C | Gate: finding Crítico/Alto bloqueia o DoD; alinhado ao padrão Sonnet-first para não exceder o cost tier do orquestrador `fiserv-dod` |
| `fiserv-reviewer` | C | Emite `[BLOCKING]`; alinhado ao padrão Sonnet-first para não exceder o cost tier do orquestrador `fiserv-dod` |
| `fiserv-dod` | A | Orquestra `security` e `reviewer` — não pode ficar abaixo deles no cost tier |
| `fiserv-architect` | C | Gate acumulado de resiliência/estrutural; alinhado ao padrão Sonnet-first para não exceder o cost tier do orquestrador `fiserv-dod` |
| `fiserv-tester` | C | Gate de cobertura (Etapa 1 do DoD); alinhado ao padrão Sonnet-first dos demais agentes não-A |
| `fiserv-implementation` | C | Codificação multi-stack |
| `fiserv-logger` | C | Edita código de logging |
| `fiserv-techdocs` | C | Escreve arquivos (`docs/`, `catalog-info.yml`, `mkdocs.yml`); alinhado ao padrão Sonnet-first dos demais agentes não-A |
| `fiserv-release` | C | Checklist declarativo, mas cruza evidências de múltiplas fontes (testes, segurança, docs) |
| `fiserv-ask` | C | Read-only, mas fixado no mesmo tier dos demais para respostas consistentes nos handoffs bidirecionais |
| `fiserv-context-discovery` | A (lista real: igual ao `fiserv-plan`) | Levantamento multi-fonte com julgamento de confiança/hierarquia de verdade — mesma natureza de raciocínio longo do `fiserv-plan` |
| `fiserv-context-auditor` | C | Gate independente (V1-V9/PR) sobre o contexto levantado; usa a mesma lista Sonnet-first dos demais gates para garantir um modelo **diferente** do `fiserv-context-discovery` sem depender de reordenar a mesma lista |

## Regra estrutural: cost tier do orquestrador ≥ cost tier do worker

Um subagente **não roda** se o modelo pedido for de cost tier superior ao do chat pai — o VS Code aborta e lista os modelos disponíveis.

Ao adicionar um agente ao campo `agents:` de outro, verifique:

- O tier do orquestrador é **igual ou superior** ao de todos os workers listados?
- Se não for, ou promova o orquestrador, ou converta a delegação em **handoff** (botão), que abre nova conversa e não sofre a restrição.

Exemplo: `fiserv-logger` (Tier C) usa `agents: []` justamente porque a escalação para `fiserv-security` e `fiserv-reviewer` (Tier A) acontece por handoff.

## Manutenção

**Modelo renomeado ou removido do seletor**
1. Confira os nomes exatos no seletor de modelos do Copilot.
2. Atualize a lista do tier afetado neste arquivo.
3. Propague para todos os `.agent.md` que usam aquele tier.
4. Recarregue a janela e valide com **Diagnostics** (botão direito na Chat view).

**Novo agente**
1. Classifique em A, B, C ou Auto antes do merge.
2. Copie a lista do tier **exatamente** como está aqui — não invente variações.
3. Valide a regra de cost tier se o agente tiver `agents:` no frontmatter.

**Cuidados de arquivo**
- Não coloque documentação em `.github/agents/` — o VS Code trata **qualquer** `.md` dessa pasta como custom agent.
- YAML de frontmatter falha em silêncio: indentação inconsistente dentro de `handoffs` invalida o bloco inteiro sem emitir erro. Padrão correto: `  - label:` com 2 espaços e chaves filhas com 4.
- O campo `prompt` é **obrigatório** em todo objeto de `handoffs`. Sem ele o item é descartado silenciosamente na validação e o botão não aparece na UI.
