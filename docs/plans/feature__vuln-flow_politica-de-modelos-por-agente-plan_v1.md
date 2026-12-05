# Plano: Política de Modelos por Agente (billing por token)

> Recalibrar a lista `model:` dos 20 agentes `fiserv-*` para o billing por token do Copilot (vigente desde 01/06/2026), removendo modelos descontinuados/caros sem ganho e distribuindo cada agente no modelo de melhor relação efetividade × performance × custo para sua responsabilidade. A abordagem cria 5 tiers normativos na política, um ADR com toda a evidência comparativa, um teste de conformidade que impede drift e um piloto medido via telemetria 1Flow.

**Branch**: `feature/vuln-flow` (recomendado implementar em branch dedicada, ex.: `feature/model-policy-token-billing`) | **Data**: 2026-11-25 | **Requisito/Spec**: solicitação do usuário em chat + pesquisa web (fontes na seção "Fontes")
**Classificação de Risco**: 🟡 Médio — sem código de produção/segurança, mas altera o modelo de 100% dos fluxos SDLC (qualidade e custo)
**ADR necessário**: Sim — `docs/adr/0013-roteamento-de-modelos-por-custo-token.md`
**Task Context**: Nenhum (branch sem chave Jira)
**Arquivo do plano**: `docs/plans/feature__vuln-flow_politica-de-modelos-por-agente-plan_v1.md` (repo onefiserv-flow-framework)

---

## Contexto Técnico

| Aspecto | Situação / decisão | Evidência ou pendência |
|---------|-------------------|-----------------------|
| Linguagem e versão | Markdown + YAML frontmatter (`.agent.md`); teste em TypeScript 5.8 / Vitest 4.1.5 | `.github/agents/*.agent.md`, `app/package.json` |
| Dependências principais | Nenhuma nova | — |
| Persistência | N/A — configuração versionada em git | — |
| Testes e ferramentas | `vitest run` (`cd app && npm test`); contrato de frontmatter em `app/tests/frontmatterValidation.test.ts` (só `name`/`description`) | `app/src/validation/frontmatter.ts`, `app/src/validation/scanGithubAssets.ts` |
| Plataforma e tipo de projeto | Framework de governança para GitHub Copilot (VS Code) + CLI `1flow-sdlc` (Node) | `AGENTS.md`, `app/` |
| Metas de performance | Custo de referência por turno ≤ atual em todos os agentes; −50% nos agentes leves; zero abortos de subagente por cost tier | Medir com `.1flow/metrics/*.json` (skill `ai-usage-analysis`) |
| Restrições | (1) `instructions-guard` bloqueia agente de editar `.github/instructions/*` existentes; (2) regra "cost tier do orquestrador ≥ worker"; (3) lista `model:` só cai para reserva se o modelo estiver indisponível, nunca por qualidade | `.github/hooks/instructions-guard/protect-instructions.sh`, `.github/instructions/agent-model-policy.instructions.md` |
| Escala e escopo | 20 agentes, 1 instruction, 1 ADR novo, 1 teste novo, CHANGELOG | `.github/agents/` |

### Situação atual observada (drift)

| Achado | Evidência | Impacto |
|---|---|---|
| Reserva 3 do Tier C (`GPT-5.6 Terra`) descontinuada em 16/11/2026 | 12 agentes; [changelog GitHub](https://github.blog/changelog/2026-11-16-github-copilot-models-deprecated-on-november-16-2026/) | Lista efetiva tem só 2 opções |
| Reserva 3 do Tier A (`Claude Opus 5`) descontinuada em 16/11/2026 | `fiserv-plan`, `fiserv-context-discovery` | Idem |
| `GPT-5.3-Codex` (reserva 2 de 12 agentes) não aparece no seletor do usuário | print do seletor; GA com LTS até 04/02/2027 (Business/Enterprise) | Provável bloqueio por policy da org → reserva inexistente |
| Reserva 2 do Tier A (`GPT-6 Astra`) custa 2,9× o Opus 5.5 com desempenho equivalente no harness GitHub | tabela de preços | Fallback caro sem ganho |
| `fiserv-dba` usa `model: inherit` (valor inexistente, proibido pela política) | `.github/agents/fiserv-dba.agent.md:5` | Comportamento indefinido |
| `fiserv-cucumber-automate` usa lista fora da política (Opus 5.5 como reserva, Haiku 4.5 em descontinuação) | `.github/agents/fiserv-cucumber-automate.agent.md:5` | Salto de custo e risco de abortar como subagente |
| 4 agentes sem `model` (Auto): `fiserv-cucumber-bdd`, `fiserv-cucumber-automator`, `fiserv-qtest`, `fiserv-zephyr-qtest-migration` | frontmatter | Custo/qualidade imprevisíveis |
| Documento da política divergente dos agentes (Tier A cita Opus 5/GPT-5.6 Sol; `fiserv-dod` listado como A mas usa lista C; Tier B sem uso) | `agent-model-policy.instructions.md` vs. agentes | Fonte da verdade não confiável |
| Nenhum teste valida a lista `model:` | `app/tests/frontmatterValidation.test.ts` | Drift reincide silenciosamente |

## Pesquisa Comparativa de Modelos (base da decisão)

### Modelo de cobrança

- Desde **01/06/2026** o Copilot cobra **por token** em AI Credits (1 crédito = US$ 0,01), com preço por modelo; multiplicadores de premium request valem apenas para planos anuais legados Pro/Pro+ ([preços](https://docs.github.com/en/copilot/reference/copilot-billing/models-and-pricing), [multiplicadores legados](https://docs.github.com/en/copilot/reference/copilot-billing/request-based-billing-legacy/model-multipliers-for-annual-plans)).
- Multiplicadores legados ainda publicados: Claude Haiku 4.5 = **0,33×**; GPT-5.3-Codex = **6×**. Demais modelos: não publicados.
- Modelos OpenAI e Anthropic cobram também *cache write*; Google não. OpenAI aplica faixa "Long context" quando a requisição passa de 272K tokens de entrada (Luna 5.6: 200K; Haiku 5.5: 100K).
- Completions/next edit suggestions não consomem AI Credits.

### Tabela comparativa — modelos do seletor do usuário

Preços em US$ por 1M tokens (faixa default). **Custo ref.** = turno agêntico ilustrativo com 2M tokens de entrada distribuídos em várias requisições < 272K (10% sem cache, 90% com cache) + 50K de saída: `0,2×input + 1,8×cached + 0,05×output`, sem cache write. **TB4.0 (GitHub)** = Terminal-Bench 4.0 no harness Copilot CLI, esforço *medium*, média de 66 tarefas. **Pts/US$** = TB4.0 GitHub ÷ custo ref. (indicador de eficiência; não mede qualidade de review/docs).

| Modelo | Fornecedor | Categoria GitHub | Status no Copilot | Input | Cached | Cache write | Output | Custo ref. | Contexto (API do fornecedor) | TB4.0 GitHub | TB4.0 fornecedor | Pts/US$ | Recomendação GitHub / posicionamento | Latência |
|---|---|---|---|---:|---:|---:|---:|---:|---|---:|---:|---:|---|---|
| Claude Opus 5.5 | Anthropic | Powerful | GA | 4,00 | 0,20 | 5,00 | 20,00 | 2,16 | 1M | 48,79% | 66,4% (xhigh) | 22,6 | Trabalho longo e autônomo | Moderada |
| Claude Sonnet 5 | Anthropic | Versatile | GA (30/06) — "Agent Preferred" no seletor | 2,00 | 0,20 | 2,50 | 10,00 | 1,26 | 1M | não publicado | não publicado | — | Agentes e terminal no dia a dia | Competitiva |
| Claude Haiku 4.5 | Anthropic | Versatile | GA — **descontinua 14/12/2026** → Haiku 5.5 (mantido p/ anual individual) | 1,00 | 0,10 | 1,25 | 5,00 | 0,63 | 200K | não publicado | não publicado | — | Tarefas pequenas e rápidas | Rápida |
| GPT-6 Astra | OpenAI | Powerful | GA (04/09) | 10,00 | 1,00 | 12,50 | 50,00 | **6,30** | 1,05M | 49,70% | 57,9% | 7,9 | Trabalho longo e autônomo | Lenta |
| GPT-6 Sol | OpenAI | Powerful | GA (22/09) | 2,00 | 0,20 | 2,50 | 10,00 | 1,26 | 1,05M | não publicado | não publicado | — | Código interativo/agêntico (superado pelo 6.1 Sol) | — |
| GPT-6.1 Sol | OpenAI | Powerful | GA (29/09) | 2,00 | 0,10 | 2,50 | 10,00 | **1,08** | 1,05M | 47,27% | não publicado | **43,8** | Código complexo e **segurança** | — |
| GPT-6.1 Terra | OpenAI | Versatile | GA (26/10) | 1,00 | 0,05 | 1,25 | 5,00 | **0,54** | 1,05M | 38,18% | não publicado | **70,7** | Agentes e terminal no dia a dia | Rápida |
| GPT-6 Luna | OpenAI | Lightweight | GA (22/09) | 0,10 | 0,01 | 0,125 | 0,50 | 0,06 | 1,05M | **6,06%** | não publicado | 96 (absoluto inviável p/ agente) | Tarefas pequenas e rápidas | Muito rápida |
| Gemini 4 Carbon | Google | Powerful | GA (10/11) — promo até **01/12/2026**, depois 4,00 / 0,20 / 20,00 | 2,00 → 4,00 | 0,10 → 0,20 | — | 10,00 → 20,00 | 1,08 → 2,16 | 1.048.576 | não publicado | não publicado | — | Raciocínio profundo, código complexo e **segurança** | Maior |
| Gemini 4 Neon | Google | Versatile | GA (18/11) | 3,00 | 0,15 | — | 15,00 | 1,62 | 1.048.576 | não publicado | não publicado | — | Trabalho complexo com conclusão mais rápida | Início mais rápido que Carbon |
| Gemini 4 Hydrogen | Google | Versatile | GA (13/11) — substituto do 3.8 Flash | 1,50 | 0,075 | — | 7,50 | 0,81 | 1.048.576 | não publicado | não publicado | — | Código rápido, tool use e agentes | Rápida |
| Gemini 4 Argon | Google | Powerful | GA (13/10) — promo até 01/12 — **descontinua 14/12/2026** → Carbon | 2,00 | 0,10 | — | 10,00 | 1,08 | 1.048.576 | não publicado | não publicado | — | Código complexo, mais rápido que Carbon | — |
| Gemini 3.8 Flash | Google | Versatile | GA — promo até 31/12 — **descontinua 14/12/2026** → Hydrogen | 0,75 | 0,075 | — | 3,75 | 0,47 | 1.048.576 | não publicado | não publicado | — | Terminal e agentes rápidos | Rápida |

### Modelos referenciados hoje pelos agentes, mas fora do seletor

| Modelo | Status | Preço (in / cached / out) | Custo ref. | Observação |
|---|---|---|---:|---|
| GPT-5.3-Codex | GA; LTS até 04/02/2027 (Business/Enterprise); API OpenAI marcada como deprecated | 1,75 / 0,175 / 14,00 | 1,37 | Não aparece no seletor do usuário → provável policy da org. Contexto: 400K (OpenAI) vs. opção 1M (GitHub, VS Code/CLI) |
| GPT-5.6 Terra | **Descontinuado 16/11/2026** → GPT-6.1 Sol ou GPT-6 Luna | — | — | Reserva 3 de 12 agentes hoje |
| Claude Opus 5 | **Descontinuado 16/11/2026** → Claude Opus 5.5 | — | — | Reserva 3 do Tier A hoje; TB4.0 fornecedor 52,3% |
| GPT-5.6 Sol | GA | 4,00 / 0,40 / 20,00 | 2,52 | Mais caro que GPT-6.1 Sol e pior no benchmark (37,3% fornecedor) |

### Modelos na tabela de preços do GitHub, ausentes do seletor (monitorar)

Capacidade não verificada nesta pesquisa; reavaliar se a org habilitar.

| Modelo | In / cached / out | Interesse potencial |
|---|---|---|
| Claude Haiku 5.5 | 0,10 / 0,01 / 0,50 (≤100K) | Substituto oficial do Haiku 4.5; candidato a agentes leves |
| Claude Sonnet 5.5 | 2,00 / 0,10 / 10,00 | Mesmo preço do Sonnet 5 com cache mais barato |
| GPT-6.2 Sol | 2,00 / 0,10 / 10,00 | Mesmo preço do 6.1 Sol |
| GPT-6.2 Astra | 8,00 / 0,40 / 40,00 | Astra mais barato |
| MAI Code 2 / MAI Code 2 Flash | 0,50 / 0,025 / 2,50 e 0,05 / 0,005 / 0,25 (promo até 17/05/2027) | Custo muito baixo |
| Kimi K3, Grok 4.5–4.7 | 3,00/15,00; 2,00/6,00 | Sem caso de uso identificado |

### Recomendações oficiais do GitHub por tipo de tarefa

| Tipo de tarefa | Modelos recomendados |
|---|---|
| Trabalho longo e autônomo | GPT-6 Astra, Claude Opus 5.5 |
| Código complexo e segurança | GPT-6.1 Sol, Gemini 4 Carbon |
| Agentes/terminal no dia a dia | GPT-6.1 Terra, Claude Sonnet 5 |
| Tarefas pequenas e rápidas | GPT-6 Luna, Claude Haiku 4.5, Gemini 4 Hydrogen |
| Trabalho complexo com conclusão mais rápida | Gemini 4 Neon |

### Calendário que afeta a decisão

| Data | Evento | Ação no plano |
|---|---|---|
| 16/11/2026 | GPT-5.6 Terra e Claude Opus 5 descontinuados | Remover de todas as listas (Fase 3) |
| **01/12/2026** | Fim da promoção do Gemini 4 Carbon (2,00/10,00 → 4,00/20,00) e do Argon | Carbon só como reserva de Tier A/orquestrador |
| **14/12/2026** | Saída de Gemini 3.8 Flash, Gemini 4 Argon e Claude Haiku 4.5 | Não adotar; remover Haiku 4.5 do `fiserv-cucumber-automate` |
| 31/12/2026 | Fim da promo do Gemini 3.8 Flash (já descontinuado) | — |
| 04/02/2027 | Fim do LTS do GPT-5.3-Codex | Não usar como reserva |

### Conclusões da pesquisa

1. **GPT-6.1 Sol** tem a melhor relação qualidade/custo entre os modelos "Powerful": 47,27% no TB4.0 (vs. 48,79% Opus 5.5 e 49,70% Astra) por metade do custo do Opus e 1/6 do Astra; cache mais barato que Sonnet 5; recomendado pelo GitHub para segurança. Fornecedor diferente do Sonnet 5 (que escreve o código) → olhar independente nos gates.
2. **GPT-6.1 Terra** é o melhor custo-benefício geral (70,7 pts/US$) e custa o mesmo que o Haiku 4.5 sendo muito mais capaz → padrão para agentes de checklist, consulta e geração de texto.
3. **Claude Opus 5.5** continua justificado só onde o erro se propaga (planejamento e levantamento de contexto legado), com o maior resultado publicado pelo fornecedor (66,4% xhigh).
4. **Claude Sonnet 5** permanece padrão para escrever código (marcado "Agent Preferred" e recomendado pelo GitHub) e como orquestrador do DoD.
5. **GPT-6 Astra** não compensa (2,9× o Opus 5.5 para desempenho equivalente no harness GitHub).
6. **Gemini**: Carbon serve como reserva multi-fornecedor de alto nível (preço de Opus após 01/12); Hydrogen como 3ª reserva de agentes leves; Neon sem espaço (mais caro que Sonnet/6.1 Sol, sem benchmark); Argon e 3.8 Flash não adotar. Nenhum Gemini tem benchmark publicado → não usar como principal sem piloto.
7. **GPT-6 Luna** só para tarefa mecânica e determinística, após piloto (6,06% no benchmark agêntico).

## Verificação de Governança

| Gate / padrão aplicável | Evidência antes do design | Resultado após o design | Ação necessária |
|------------------------|---------------------------|-------------------------|-----------------|
| `agent-model-policy` — nomes qualificados `Nome (copilot)` | Seguido | Conforme | Manter em todas as listas |
| `agent-model-policy` — proibido `model: inherit` | Violado em `fiserv-dba` | Conforme | Fase 3 |
| `agent-model-policy` — cost tier orquestrador ≥ worker | Atendido hoje; regra não documentada para billing por token | Conforme (ver mapa de orquestração) | Fase 2 documenta; Fase 4 testa por rank; Fase 5 valida em runtime |
| `agent-model-policy` — reserva de outro fornecedor | Reservas descontinuadas/ausentes | Conforme (3 fornecedores ativos) | Fase 3 |
| `instructions-guard` — `.github/instructions/*` existentes imutáveis por agente | Política existente | Conforme se aplicado por humano | Fase 2 executada por humano via PR |
| GR-SEC-01 / GR-SEC-03 (secrets/PII/PCI) | N/A — sem dados sensíveis | N/A justificado | — |
| GR-OPS-01 / GR-OPS-03 / GR-OPS-07 | N/A — sem endpoint, integração ou logging novo | N/A justificado | — |
| Telemetria 1Flow (`byModel`/`byAgent`) | Coleta ativa (hooks verificados nesta sessão) | Usada como evidência do piloto | Fases 0 e 7 |

## Arquitetura da Solução

**Mudança arquitetural**: Não — não há criação/remoção de agentes, alteração de `agents:`, handoffs, skills ou fluxo SDLC; muda apenas o roteamento de modelo (`model:`) e sua política.
**Arquitetura atual**: 20 agentes em `.github/agents/`; 2 orquestradores com subagentes `fiserv-*` (`fiserv-plan` → architect/security/implementation; `fiserv-dod` → tester/security/architect/reviewer/logger/techdocs/context-auditor); `fiserv-implementation` e `fiserv-dba` chamam apenas o `Explore` (herda o modelo do pai). Política em `.github/instructions/agent-model-policy.instructions.md` com Tiers A/B/C/Auto.
**Arquitetura proposta**: mesma topologia; política reescrita com 5 tiers por responsabilidade e regra de custo explicitada para billing por token; teste de conformidade passa a garantir política ↔ agentes.

| Componente / módulo | Responsabilidade | Alteração planejada | Interfaces / dependências |
|---------------------|------------------|---------------------|---------------------------|
| `.github/instructions/agent-model-policy.instructions.md` | Fonte normativa dos tiers e atribuição | alterado (por humano) | Lida pelo Copilot ao editar `.agent.md`; parseada pelo novo teste |
| `.github/agents/*.agent.md` (20) | Definição dos agentes | alterado — só a linha `model:` | VS Code resolve a lista em ordem |
| `docs/adr/0013-roteamento-de-modelos-por-custo-token.md` | Evidência e decisão | novo | Referenciado pela política e CHANGELOG |
| `app/tests/agentModelPolicy.test.ts` | Conformidade política ↔ agentes | novo | Lê arquivos do repo; roda em `npm test` |
| `CHANGELOG.md` | Registro de mudança | alterado | — |

**Fluxos e contratos**: o contrato `model:` (lista YAML de nomes qualificados) permanece; muda o conteúdo. Mapa de orquestração × custo após a mudança (preço input/output por 1M):

```mermaid
flowchart TD
    plan["fiserv-plan — Tier A<br/>Opus 5.5 4/20"] -->|subagente| arch["fiserv-architect — Tier G<br/>GPT-6.1 Sol 2/10"]
    plan -->|subagente| sec["fiserv-security — Tier G<br/>GPT-6.1 Sol 2/10"]
    plan -->|subagente| impl["fiserv-implementation — Tier C<br/>Sonnet 5 2/10"]
    plan -->|handoff| dod["fiserv-dod — Tier O<br/>Sonnet 5 2/10"]
    impl -->|handoff| dod
    dod -->|subagente| tester["fiserv-tester — Tier L<br/>GPT-6.1 Terra 1/5"]
    dod -->|subagente| sec
    dod -->|subagente| arch
    dod -->|subagente| rev["fiserv-reviewer — Tier G<br/>GPT-6.1 Sol 2/10"]
    dod -->|subagente| log["fiserv-logger — Tier L<br/>GPT-6.1 Terra 1/5"]
    dod -->|subagente| docs["fiserv-techdocs — Tier L<br/>GPT-6.1 Terra 1/5"]
    dod -->|subagente| aud["fiserv-context-auditor — Tier G<br/>GPT-6.1 Sol 2/10"]
    disc["fiserv-context-discovery — Tier A<br/>Opus 5.5 4/20"] -->|handoff| aud
    dod -->|handoff| rel["fiserv-release — Tier L<br/>GPT-6.1 Terra 1/5"]
```

Em todas as posições da lista, o preço do orquestrador é ≥ ao do principal de cada worker (dod: Sonnet 5 → 6.1 Sol → Carbon; nenhum abaixo de US$ 2/10).

**Aspectos transversais**: sem impacto em auth, dados sensíveis, resiliência ou logs. Custo e qualidade observados via telemetria 1Flow (`byModel`, `byAgent`, `outcome`).
**Compatibilidade e transição**: consumidores do framework recebem os novos `.agent.md` via `1flow-sdlc update`; se algum modelo não estiver habilitado na org do consumidor, o VS Code tenta a próxima opção e, sem nenhuma, cai no seletor (comportamento atual). Rollback = `git revert` do commit.
**Decisões e alternativas**:

| Alternativa | Decisão | Motivo |
|---|---|---|
| Manter tiers A/B/C atuais e só trocar modelos descontinuados | Rejeitada | Mantém 7 agentes leves em Sonnet (2,3× o custo do Terra) e 4 em Auto |
| Opus 5.5 também nos gates (security/reviewer) | Rejeitada | Quebra cost tier sob `fiserv-dod` (Sonnet) e dobra custo dos gates |
| Gemini 4 Carbon como principal de security | Rejeitada por ora | Sem benchmark; após 01/12 custa como Opus e ultrapassa o orquestrador dod. Fica como reserva onde o pai é ≥ |
| GPT-6.1 Sol como principal do `fiserv-plan` | Adiada para piloto | Melhor pts/US$, mas planejamento depende de raciocínio longo; Opus 5.5 tem o maior resultado de fornecedor. Avaliar A/B na Fase 7 |
| GPT-6 Luna em agentes leves | Só piloto no `fiserv-zephyr-qtest-migration` | 6,06% no benchmark agêntico |
| Fixar modelo em todos os agentes (eliminar Auto) | Escolhida | Previsibilidade de custo/qualidade |

### Diagrama de Arquitetura

N/A — sem mudança arquitetural (topologia, `agents:` e handoffs inalterados). O mapa acima ilustra apenas a restrição de custo.

**Delta arquitetural**: nenhum componente/relação adicionado ou removido.

## Tiers propostos

| Tier | Responsabilidade | Lista `model:` (ordem) | Custo ref. do principal | Rank de custo |
|---|---|---|---:|---:|
| **A — Raciocínio profundo** | Planejamento e levantamento de contexto, onde o erro se propaga | `['Claude Opus 5.5 (copilot)', 'GPT-6.1 Sol (copilot)', 'Gemini 4 Carbon (copilot)']` | 2,16 | 4 |
| **O — Orquestrador de gates** | Coordena workers do DoD; deve ser ≥ que todos | `['Claude Sonnet 5 (copilot)', 'GPT-6.1 Sol (copilot)', 'Gemini 4 Carbon (copilot)']` | 1,26 | 3 |
| **G — Gate independente** | Emitir bloqueio (segurança, review, arquitetura, auditoria) com fornecedor diferente de quem escreveu o código | `['GPT-6.1 Sol (copilot)', 'Claude Sonnet 5 (copilot)', 'GPT-6.1 Terra (copilot)']` | 1,08 | 3 |
| **C — Código** | Escrever/alterar código e automação | `['Claude Sonnet 5 (copilot)', 'GPT-6.1 Sol (copilot)', 'GPT-6.1 Terra (copilot)']` | 1,26 | 3 |
| **L — Leve / estruturado** | Checklists, consulta, docs, conversão de texto, tags | `['GPT-6.1 Terra (copilot)', 'Claude Sonnet 5 (copilot)', 'Gemini 4 Hydrogen (copilot)']` | 0,54 | 2 |

Tier "Auto" é extinto: todo agente passa a ter `model` explícito.

## Atribuição proposta por agente

| Agente | Responsabilidade | Lista atual | Tier proposto | Principal → reservas | Custo ref. atual → proposto | Justificativa |
|---|---|---|---|---|---|---|
| `fiserv-plan` | Planejamento; chama architect/security/implementation | Opus 5.5 → GPT-6 Astra → Opus 5 | A | Opus 5.5 → GPT-6.1 Sol → Gemini 4 Carbon | 2,16 → 2,16 (reserva 6,30 → 1,08) | Erro aqui se propaga; tira Astra (2,9×) e Opus 5 (descontinuado) |
| `fiserv-context-discovery` | Levantamento multi-fonte de APM legado, contexto longo | Opus 5.5 → GPT-6 Astra → Opus 5 | A | Opus 5.5 → GPT-6.1 Sol → Gemini 4 Carbon | 2,16 → 2,16 | Mesmo raciocínio longo; contexto de 1M |
| `fiserv-dod` | Orquestra 7 workers | Sonnet 5 → GPT-5.3-Codex → GPT-5.6 Terra | O | Sonnet 5 → GPT-6.1 Sol → Gemini 4 Carbon | 1,26 → 1,26 | Todas as posições ≥ workers; Terra sai (abortaria workers) |
| `fiserv-security` | Gate OWASP/CVE/PCI/Fortify | Tier C | G | GPT-6.1 Sol → Sonnet 5 → GPT-6.1 Terra | 1,26 → 1,08 (−14%) | Recomendado pelo GitHub para segurança; fornecedor diferente do implementador |
| `fiserv-reviewer` | Code review com `[BLOCKING]` | Tier C | G | GPT-6.1 Sol → Sonnet 5 → GPT-6.1 Terra | 1,26 → 1,08 (−14%) | Revisão independente do autor; cache mais barato |
| `fiserv-architect` | Resiliência, contratos, ADR | Tier C | G | GPT-6.1 Sol → Sonnet 5 → GPT-6.1 Terra | 1,26 → 1,08 (−14%) | "Powerful" sem exceder o dod |
| `fiserv-context-auditor` | Auditoria independente do discovery | Tier C | G | GPT-6.1 Sol → Sonnet 5 → GPT-6.1 Terra | 1,26 → 1,08 (−14%) | Garante modelo e fornecedor ≠ do discovery (Opus) |
| `fiserv-implementation` | Código multi-stack | Tier C | C | Sonnet 5 → GPT-6.1 Sol → GPT-6.1 Terra | 1,26 → 1,26 | "Agent Preferred"; reservas válidas |
| `fiserv-dba` | PL/SQL, table functions, plano de execução | `inherit` (inválido) | C | Sonnet 5 → GPT-6.1 Sol → GPT-6.1 Terra | indefinido → 1,26 | Corrige violação; exige raciocínio de performance |
| `fiserv-cucumber-automate` | Automação multi-stack com catálogo de steps | Sonnet 5 → Opus 5.5 → Haiku 4.5 | C | Sonnet 5 → GPT-6.1 Sol → GPT-6.1 Terra | 1,26 → 1,26 (reserva 2,16 → 1,08) | Tira Opus (salto de custo/abort) e Haiku 4.5 (sai 14/12) |
| `fiserv-qa-specification` | BDD a partir do Jira | Tier C | C | Sonnet 5 → GPT-6.1 Sol → GPT-6.1 Terra | 1,26 → 1,26 | Interpretar requisito com qualidade vale o custo |
| `fiserv-tester` | Cobertura e estratégia de testes | Tier C | L | GPT-6.1 Terra → Sonnet 5 → Gemini 4 Hydrogen | 1,26 → 0,54 (−57%) | Trabalho estruturado com ferramentas |
| `fiserv-logger` | Logging por padrão | Tier C | L | GPT-6.1 Terra → Sonnet 5 → Gemini 4 Hydrogen | 1,26 → 0,54 (−57%) | Regras determinísticas |
| `fiserv-techdocs` | Documentação e catálogo | Tier C | L | GPT-6.1 Terra → Sonnet 5 → Gemini 4 Hydrogen | 1,26 → 0,54 (−57%) | Geração de texto guiada por template |
| `fiserv-release` | Checklist go/no-go | Tier C | L | GPT-6.1 Terra → Sonnet 5 → Gemini 4 Hydrogen | 1,26 → 0,54 (−57%) | Checklist declarativo |
| `fiserv-ask` | Consulta read-only, alta frequência | Tier C | L | GPT-6.1 Terra → Sonnet 5 → Gemini 4 Hydrogen | 1,26 → 0,54 (−57%) | Maior volume → maior economia |
| `fiserv-cucumber-automator` | Steps REST de catálogo fixo | Auto | L | GPT-6.1 Terra → Sonnet 5 → Gemini 4 Hydrogen | imprevisível → 0,54 | Mapeamento em catálogo fechado |
| `fiserv-cucumber-bdd` | Texto → Gherkin | Auto | L | GPT-6.1 Terra → Sonnet 5 → Gemini 4 Hydrogen | imprevisível → 0,54 | Conversão de texto |
| `fiserv-qtest` | Tags e diagnóstico do plugin qTest | Auto | L | GPT-6.1 Terra → Sonnet 5 → Gemini 4 Hydrogen | imprevisível → 0,54 | Referência autoritativa em skill |
| `fiserv-zephyr-qtest-migration` | Conversão mecânica de tags | Auto | L (Luna só após piloto) | GPT-6.1 Terra → Sonnet 5 → Gemini 4 Hydrogen | imprevisível → 0,54 (→ 0,06 se o piloto aprovar Luna) | Determinístico; candidato a Luna |

Resumo: 2 agentes A, 1 O, 4 G, 4 C, 9 L. Economia estimada no custo de referência: −57% em 5 agentes hoje fixos, −14% em 4 gates, custo previsível em 5 agentes hoje indefinidos, reservas do Tier A 83% mais baratas.

## Estrutura do Projeto

```text
onefiserv-flow-framework/
├── .github/
│   ├── agents/
│   │   ├── fiserv-*.agent.md (16 com model)      # alterado — linha model: conforme tier
│   │   ├── fiserv-dba.agent.md                   # alterado — inherit → Tier C
│   │   ├── fiserv-cucumber-bdd.agent.md          # alterado — adiciona model (Tier L)
│   │   ├── fiserv-cucumber-automator.agent.md    # alterado — adiciona model (Tier L)
│   │   ├── fiserv-qtest.agent.md                 # alterado — adiciona model (Tier L)
│   │   └── fiserv-zephyr-qtest-migration.agent.md # alterado — adiciona model (Tier L)
│   └── instructions/
│       └── agent-model-policy.instructions.md    # alterado por humano — tiers A/O/G/C/L, atribuição, calendário, regra de custo
├── app/
│   └── tests/
│       └── agentModelPolicy.test.ts              # novo — conformidade política ↔ agentes
├── docs/
│   ├── adr/
│   │   └── 0013-roteamento-de-modelos-por-custo-token.md # novo — evidência comparativa e decisão
│   └── plans/
│       └── feature__vuln-flow_politica-de-modelos-por-agente-plan_v1.md # este plano
└── CHANGELOG.md                                  # alterado — Unreleased
```

**Decisão de estrutura**: segue os padrões locais — ADR numerado em `docs/adr/` (próximo livre: 0013), teste Vitest em `app/tests/` ao lado de `frontmatterValidation.test.ts`, política normativa enxuta em `.github/instructions/` (carregada a cada edição de agente, por isso a evidência longa fica no ADR). `app/manifest/assets-manifest.json` já inclui a política em todos os presets — sem alteração.
**Artefatos do plano**: este arquivo (versão imutável) e cópia de sessão em `~/.copilot/session-state/.../files/plan.md` (ferramenta `vscode/memory` indisponível nesta sessão).

## Controle de Complexidade

| Complexidade / desvio | Por que é necessário | Alternativa mais simples rejeitada e motivo | ADR / aprovação necessária |
|----------------------|----------------------|--------------------------------------------|----------------------------|
| 5 tiers em vez de 3 | Separar gate independente (G), orquestrador (O) e leve (L) é o que gera a economia e a independência de fornecedor | 3 tiers forçariam gates e leves no mesmo modelo | ADR-0013 |
| Teste que parseia a política Markdown | Única forma de impedir o drift observado sem criar outro arquivo de verdade | Duplicar listas no teste geraria 2 fontes da verdade | ADR-0013 |

## Fases de Implementação

### Fase 0 — Baseline e confirmação de disponibilidade

**Objetivo e critérios de aceite atendidos**: CA-1 (nomes válidos), CA-7 (baseline de custo)
**Pré-requisitos**: nenhum

1. Abrir o seletor de modelos e confirmar a grafia exata: `Claude Opus 5.5`, `Claude Sonnet 5`, `GPT-6.1 Sol`, `GPT-6.1 Terra`, `Gemini 4 Carbon`, `Gemini 4 Hydrogen`, `GPT-6 Luna`.
2. Confirmar com o administrador Copilot da org: se `GPT-5.3-Codex`, `Claude Haiku 5.5`, `Claude Sonnet 5.5` e `GPT-6.2 Sol` estão bloqueados por policy e se há intenção de habilitá-los (pode mudar reservas).
3. Rodar a skill `ai-usage-analysis` sobre `.1flow/metrics/*.json` e registrar baseline por agente/modelo (tokens, créditos, outcome) — *paralelo com 1–2*.

**Arquivos a modificar**: nenhum.

**Verificação**
- Lista de nomes confirmada anexada ao PR; baseline com custo por agente anotado no ADR.

---

### Fase 1 — ADR-0013

**Objetivo e critérios de aceite atendidos**: CA-2 (decisão rastreável)
**Pré-requisitos**: Fase 0

1. Criar `docs/adr/0013-roteamento-de-modelos-por-custo-token.md` no formato das ADRs existentes (contexto, decisão, alternativas, consequências), contendo integralmente a seção "Pesquisa Comparativa de Modelos" deste plano, fontes, tiers, atribuição e alternativas rejeitadas.
2. Registrar validade da evidência (data 2026-11-25) e gatilhos de revisão: 01/12/2026, 14/12/2026, 04/02/2027, entrada de novo modelo no seletor.

**Arquivos a modificar**
- `docs/adr/0013-roteamento-de-modelos-por-custo-token.md` — novo

**Verificação**
- Revisão humana do ADR; links de fonte acessíveis.

---

### Fase 2 — Atualizar a política (executada por humano)

**Objetivo e critérios de aceite atendidos**: CA-3 (fonte normativa única e coerente)
**Pré-requisitos**: Fase 1. **Bloqueio conhecido**: `instructions-guard` impede o agente de editar este arquivo; o agente prepara o texto e o humano aplica no PR.

1. Em `.github/instructions/agent-model-policy.instructions.md`: substituir a tabela "Tiers" pelos tiers A/O/G/C/L com listas e coluna **Rank de custo**; remover Tier "Auto" e Tier B.
2. Substituir "Atribuição atual" pela tabela de 20 agentes (formato `| \`fiserv-x\` | <Tier> | <motivo> |`).
3. Atualizar "Regra estrutural" para billing por token: rank do tier do orquestrador ≥ rank de cada worker em todas as posições da lista; workers que excederem viram handoff.
4. Adicionar seção "Modelos descontinuados / proibidos" (lista em backticks: `GPT-5.6 Terra`, `Claude Opus 5`, `Claude Haiku 4.5`, `Gemini 3.8 Flash`, `Gemini 4 Argon`, `GPT-6 Astra` (custo), `GPT-5.3-Codex`) e "Calendário de revisão"; referenciar ADR-0013.

**Arquivos a modificar**
- `.github/instructions/agent-model-policy.instructions.md` — alterado por humano

**Verificação**
- Política sem menção a Opus 5 / GPT-5.6 Terra como opção válida (`grep`); revisão humana.

---

### Fase 3 — Atualizar os 20 agentes

**Objetivo e critérios de aceite atendidos**: CA-4 (todo agente com lista válida do seu tier)
**Pré-requisitos**: Fase 2 (*a lista pode ser aplicada em paralelo no mesmo PR, desde que idêntica à da política*)

1. Substituir a linha `model:` dos 16 agentes que já a possuem pela lista do tier atribuído (copiar exatamente da política).
2. `fiserv-dba.agent.md`: trocar `model: inherit` pela lista do Tier C.
3. Adicionar `model:` (Tier L) logo após `description`/`argument-hint` em `fiserv-cucumber-bdd`, `fiserv-cucumber-automator`, `fiserv-qtest`, `fiserv-zephyr-qtest-migration`, preservando a indentação YAML (risco de falha silenciosa do frontmatter).

**Arquivos a modificar**
- `.github/agents/*.agent.md` (20) — somente a linha `model:`

**Verificação**
- `git diff --stat` mostra apenas 1 linha alterada/adicionada por agente.
- `grep -rn "GPT-5.6 Terra\|Opus 5 (copilot)\|Astra\|GPT-5.3-Codex\|Haiku 4.5\|inherit" .github/agents` → sem resultado.

---

### Fase 4 — Teste de conformidade

**Objetivo e critérios de aceite atendidos**: CA-5 (drift detectado automaticamente)
**Pré-requisitos**: Fases 2 e 3

1. Criar `app/tests/agentModelPolicy.test.ts` (Vitest) que lê `.github/instructions/agent-model-policy.instructions.md` e `.github/agents/*.agent.md` e verifica:
   - todo agente tem `model:` em lista, nunca `inherit` nem ausente;
   - a lista do agente é idêntica à do tier atribuído na tabela "Atribuição atual";
   - todo arquivo de agente aparece na tabela de atribuição e vice-versa;
   - nenhuma lista contém modelo da seção "Modelos descontinuados / proibidos";
   - para cada agente com `agents:` contendo `fiserv-*`, rank do tier do orquestrador ≥ rank de cada worker.
2. Casos negativos com fixtures inline (string de frontmatter/política sintética) para `inherit`, modelo proibido e orquestrador com rank menor.

**Arquivos a modificar**
- `app/tests/agentModelPolicy.test.ts` — novo

**Verificação**
- `cd app && npx vitest run tests/agentModelPolicy.test.ts tests/frontmatterValidation.test.ts` → verde.
- Reverter temporariamente um agente para `model: inherit` → teste falha (verificação manual de sensibilidade, depois desfazer).
- `cd app && npm test` → suíte completa verde.

---

### Fase 5 — Validação em runtime no VS Code

**Objetivo e critérios de aceite atendidos**: CA-6 (nenhum abort por cost tier; modelo efetivo correto)
**Pré-requisitos**: Fase 3

1. Recarregar a janela; Chat view → botão direito → **Diagnostics**: nenhum agente com frontmatter inválido; modelo resolvido por agente confere com a tabela.
2. Invocar `@fiserv-dod` numa mudança de teste pequena e confirmar que os 7 subagentes rodam sem erro de cost tier.
3. Invocar `@fiserv-plan` com pedido que dispare subagente `fiserv-architect` e `fiserv-security`.
4. Invocar um agente de cada tier e conferir o modelo efetivo no marcador/telemetria (`byModel`).

**Arquivos a modificar**: nenhum.

**Verificação**
- Capturas/registro no PR: Diagnostics limpo, dod e plan sem abort, modelo efetivo por tier conforme.

---

### Fase 6 — CHANGELOG

**Objetivo e critérios de aceite atendidos**: CA-2
**Pré-requisitos**: Fases 1–4

1. Em `CHANGELOG.md` → `## Unreleased`: "Alterado" (política e 20 agentes, com resumo dos tiers), "Adicionado" (ADR-0013, teste), "Corrigido" (`fiserv-dba` `inherit`, reservas descontinuadas, 4 agentes em Auto).

**Arquivos a modificar**
- `CHANGELOG.md` — alterado

**Verificação**
- Entradas referenciam ADR-0013.

---

### Fase 7 — Piloto medido e revisões datadas (pós-merge)

**Objetivo e critérios de aceite atendidos**: CA-7 (economia comprovada sem perda de qualidade)
**Pré-requisitos**: merge das Fases 1–6

1. Após 2 semanas de uso, rodar `ai-usage-analysis` e comparar com o baseline da Fase 0: créditos por agente, tokens, `outcome` (taxa de `blocked`/`error`) e retrabalho (re-invocações do mesmo agente).
2. Critério de reversão por agente Tier L/G: piora > 20% na taxa de `error`/re-invocação → voltar o agente para Tier C via nova versão da política.
3. Piloto Luna: testar `GPT-6 Luna` no `fiserv-zephyr-qtest-migration` em 10 arquivos `.feature` reais; promover só se o resultado for idêntico ao do Terra.
4. A/B opcional do `fiserv-plan` com GPT-6.1 Sol em 3–5 planos, revisado por humano.
5. Revisões datadas: 01/12/2026 (preço do Carbon), 14/12/2026 (saídas), habilitação de Haiku 5.5 / Sonnet 5.5 / GPT-6.2 Sol.

**Arquivos a modificar**: política/agentes apenas se o piloto indicar ajuste (novo plano/PR).

**Verificação**
- Relatório comparativo anexado ao ADR-0013 como "Resultado do piloto".

---

### Fase Final — Validação DoD ⚠️ OBRIGATÓRIA

1. Concluídas as Fases 0–6, invocar **obrigatoriamente**:
   ```
   @fiserv-dod Valide o DoD desta tarefa: Política de Modelos por Agente (billing por token)
   ```
   Ou usar o botão **✅ Validate DoD** no agente `fiserv-plan`.
2. Aguardar decisão **APROVADO ✅** — sem aprovação, a tarefa não está concluída
3. Se **BLOQUEADO ❌**: corrigir os itens apontados e re-invocar `@fiserv-dod`

---

## Rastreabilidade e Estratégia de Testes

| Requisito / critério de aceite | Fase / arquivos | Nível e cenário de teste | Comando / evidência esperada |
|-------------------------------|----------------|-------------------------|-----------------------------|
| CA-1 Todos os modelos usados existem no seletor | Fase 0 | Manual | Lista confirmada no PR |
| CA-2 Decisão rastreável com evidência comparativa | Fases 1, 6 — ADR-0013, CHANGELOG | Revisão | ADR aprovado no PR |
| CA-3 Política coerente e única fonte da verdade | Fase 2 — política | Unitário (parse) | `agentModelPolicy.test.ts` verde |
| CA-4 20 agentes com lista exata do tier; sem `inherit`/Auto/descontinuados | Fase 3 — agentes | Unitário + grep | teste verde; grep vazio |
| CA-5 Drift detectado em CI | Fase 4 — teste | Unitário positivo e negativo | `npx vitest run tests/agentModelPolicy.test.ts` |
| CA-6 Sem abort de subagente por cost tier | Fase 5 | Manual E2E no VS Code | dod e plan executam subagentes |
| CA-7 Custo menor sem perda de qualidade | Fases 0, 7 | Comparação de telemetria | Relatório `ai-usage-analysis` antes/depois |
| Preservação: frontmatter dos agentes continua válido | Fase 3 | Regressão | `frontmatterValidation.test.ts` verde + Diagnostics |

---

## Definition of Done (DoD)

| # | Critério | Aplicável? | Como verificar |
|---|----------|------------|----------------|
| 1 | Cobertura ≥ 90% | N/A — sem código de produção; apenas teste novo | `cd app && npm test` verde |
| 2 | Segurança | ✅ sempre | `@fiserv-security` — GR-SEC-01..07 (sem secrets/PII nos arquivos) |
| 3 | Resiliência | N/A — sem integração externa | — |
| 4 | OpenAPI | N/A — sem endpoint | — |
| 5 | Code Review | ✅ sempre | `@fiserv-reviewer` — zero [BLOCKING] |
| 6 | TechDocs | ✅ sempre | `@fiserv-techdocs` — ADR-0013 + política; sem `docs/{slug}/README.md` novo (conteúdo é de governança) |

> ⚠️ **Gate obrigatório**: ao concluir todas as fases, execute a **Fase Final — Validação DoD** acima ou use o botão **✅ Validate DoD**.
> A tarefa **NÃO está concluída** sem aprovação **APROVADO ✅** do `fiserv-dod`.

---

## TechDocs

**Feature slug**: `agent-model-policy`
**O que documentar**:
- Propósito dos tiers A/O/G/C/L e critério de atribuição
- Tabela comparativa de modelos (preço, status, benchmark, recomendação GitHub) e data da evidência
- Regra de custo orquestrador ≥ worker sob billing por token
- Calendário de revisão e procedimento de manutenção

**Arquivo principal**: `docs/adr/0013-roteamento-de-modelos-por-custo-token.md` (+ política normativa)
**Atualizar também**: `CHANGELOG.md`; `docs/index.md`/`mkdocs.yml` apenas se o repositório publicar ADRs na navegação

> Após a implementação: **📄 Generate TechDocs** (botão acima)

---

## Riscos e Guardrails

| Item | Detalhe |
|------|---------|
| Guardrails aplicáveis | GR-SEC-01/GR-SEC-03 (verificar ausência de dados sensíveis); `instructions-guard` (política editada por humano); política de modelos |
| ADR necessário | Sim — `docs/adr/0013-roteamento-de-modelos-por-custo-token.md` |
| Escalação | Nenhuma obrigatória; administrador Copilot da org para habilitação de modelos (Fase 0) |
| SLO impact | Médio — qualidade de todos os fluxos; mitigado por piloto e critério de reversão |
| Risco: regra de cost tier sob billing por token não documentada pela Microsoft/GitHub | Mitigação: ranks conservadores + validação em runtime (Fase 5) |
| Risco: modelos Gemini e Sonnet 5 sem benchmark publicado | Mitigação: Gemini só como reserva; Sonnet 5 mantido onde já é padrão |
| Risco: benchmark mede trabalho agêntico de terminal, não review/docs | Mitigação: piloto medido (Fase 7) |
| Risco: preço/status mudam rápido (3 eventos em 3 meses) | Mitigação: calendário de revisão + teste de modelos proibidos |
| Risco: consumidores do framework com policy de org diferente | Mitigação: lista com 3 fornecedores; fallback do VS Code para o seletor |
| Risco: YAML de frontmatter falha em silêncio | Mitigação: alterar só a linha `model:`; Diagnostics + teste |

---

## Fluxo SDLC desta Tarefa

```
fiserv-plan (este plano)
  ↓ ▶ Start Implementation
fiserv-implementation (Fases 1, 3, 4, 6; prepara texto da Fase 2)
  ↓ humano aplica Fase 2 (instructions-guard)
  ↓ ✅ Validate DoD
fiserv-dod  →  fiserv-tester → fiserv-security → fiserv-reviewer → fiserv-techdocs
  ↓ 🚀 Release Check
fiserv-release
  ↓ Fase 7 — piloto medido (pós-merge)
```

---

## Decisões e Escopo

- **Incluído**: política de modelos, 20 agentes, ADR-0013 com toda a pesquisa comparativa, teste de conformidade, CHANGELOG, validação em runtime e piloto medido.
- **Excluído deliberadamente**: alterar `agents:`/handoffs/skills; validação de `model` no `1flow-sdlc doctor` para repositórios consumidores (possível evolução); modelos fora do seletor do usuário até habilitação pela org.
- **Suposições**: (1) o VS Code compara custo de subagente pelo preço/categoria do modelo, de forma monotônica com os ranks definidos; (2) preços e status são os publicados em 2026-11-25; (3) o rótulo "Agent Preferred" do Sonnet 5 é a preferência atual do VS Code (não verificado em fonte pública).

## Fontes

- Preços por token: https://docs.github.com/en/copilot/reference/copilot-billing/models-and-pricing
- Multiplicadores legados: https://docs.github.com/en/copilot/reference/copilot-billing/request-based-billing-legacy/model-multipliers-for-annual-plans
- Modelos suportados: https://docs.github.com/en/copilot/reference/ai-models/supported-models
- Comparação/recomendação por tarefa: https://docs.github.com/en/copilot/reference/ai-models/model-comparison
- Descontinuação 16/11/2026: https://github.blog/changelog/2026-11-16-github-copilot-models-deprecated-on-november-16-2026/
- Descontinuação 14/12/2026: https://github.blog/changelog/2026-11-13-upcoming-deprecation-of-selected-github-copilot-models-in-december/
- LTS GPT-5.3-Codex: https://github.blog/changelog/2026-03-18-gpt-5-3-codex-long-term-support-in-github-copilot/
- Benchmarks GitHub e metodologia: https://benchmarks.github.com/ e https://github.blog/changelog/2026-11-17-github-copilot-benchmarks-site-adds-harness-comparisons/
- Especificações dos fornecedores: https://platform.claude.com/docs/en/models/overview, https://www.anthropic.com/claude-opus-5-5, https://developers.openai.com/api/docs/models, https://aistudio.google.com/docs/models
