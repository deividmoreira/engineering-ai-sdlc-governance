# ADR-0003: Context Budget via Progressive Disclosure nas customizações do Copilot

**Status**: Aceito
**Data**: 2026-09-02
**Contexto**: `onefiserv-flow-framework` (governança de agentes/skills/instructions)
**Decisores**: Time de plataforma AI SDLC

---

## Contexto e problema

O framework injeta automaticamente, em **100% dos turnos de chat**, todo arquivo `.instructions.md` com `applyTo: "**"` mais os arquivos `AGENTS.md` de cada pasta do workspace multi-root. Medição real (`wc -c`) mostrou **32.326 caracteres always-on** só neste repositório: `AGENTS.md` (21.997), `task-context.instructions.md` (7.394, `applyTo: "**"`) e `code-review.instructions.md` (2.935, `applyTo: "**"`).

Esse overhead fixo é cobrado em toda mensagem — inclusive em modo `ask` sem edição de arquivo — e aumenta o consumo de tokens/AI Credits proporcionalmente ao número de agentes e ao tamanho do catálogo, sem relação com a relevância da tarefa atual.

**Drivers de decisão**:
- Cobrança do GitHub Copilot por AI Credits penaliza volume de tokens por sessão, não só a escolha do modelo
- `task-context.instructions.md` já é majoritariamente executado por hook (`session-start.sh`) — a versão em prompt raramente precisa estar sempre presente
- `code-review.instructions.md` só é relevante para `fiserv-reviewer` e a Etapa 5 do `fiserv-dod`, não para os demais agentes
- Nenhum arquivo de `governance/` tratava de custo/orçamento de contexto até esta ADR

---

## Decisão

1. **Converter instructions de escopo restrito em skills sob demanda.** `task-context.instructions.md` e `code-review.instructions.md` (ambos `applyTo: "**"`) foram migrados para `.github/skills/task-context-discovery/SKILL.md` e `.github/skills/code-review-corporate-rules/SKILL.md`. Só o par nome+descrição destas skills entra no prompt por padrão; o corpo completo só é carregado quando o agente decide que é relevante — mesmo princípio de progressive disclosure já usado pelas demais skills do framework.
2. **Reservar `applyTo: "**"` só para regras verdadeiramente universais.** Novas instructions candidatas a `applyTo: "**"` devem justificar por que não podem ser uma skill ou um `applyTo` restrito por linguagem/extensão.
3. **Adicionar disciplina de offload de contexto** em `AGENTS.md` (seção "Disciplina de contexto"): outputs grandes de tools devem ser filtrados antes de exibidos, e resultados que precisam atravessar turnos devem ser persistidos em `/memories/session/` em vez de reexibidos.
4. **Enxugar `AGENTS.md`** para um índice (tabela-resumo por agente + Regras de Ouro + disciplina de contexto), movendo exemplos de uso completos, fluxos típicos e troubleshooting para `docs/agents/README.md` (carregado só quando referenciado).
5. **Extrair templates de output dos `.agent.md` maiores** para a pasta `templates/`, seguindo a convenção já usada por `templates/adr/`: `fiserv-techdocs.agent.md` (README, TechDoc de feature, arquitetura, index, catalog-info.yml) → `templates/techdocs/README.md`; `fiserv-dod.agent.md` (relatório visual) → `templates/dod/README.md`. Esse ganho é condicional (só reduz contexto quando esses agentes estão ativos), não always-on.

---

## Alternativas consideradas

| Opção | Prós | Contras |
|-------|------|---------|
| Manter `applyTo: "**"` e apenas reduzir o texto | Menor esforço de migração | Continua pagando o custo em 100% dos turnos, só que menor; não resolve o problema estrutural |
| Restringir `applyTo` por extensão em vez de virar skill | Mudança mínima (1 linha de frontmatter) | `task-context` e `code-review` não são específicos de uma linguagem — restringir por extensão deixaria buracos (ex.: sessões `ask` sem arquivo aberto) |
| Adotar um harness de agente externo (ex.: LangChain Deep Agents) para gerenciar contexto | Context management, sub-agentes e memória "de fábrica" | Camada errada: exigiria um runtime LangGraph paralelo ao Copilot Chat; o Copilot já provê planning tool, sub-agentes isolados (`agents:`/handoffs) e memória em arquivo (`vscode/memory`) nativamente — avaliado e descartado |

---

## Consequências

**Positivas**:
- Redução medida de **83,1%** no overhead always-on do repositório (32.326 → 5.453 chars), validada por `wc -c` antes/depois em `docs/reports/context-budget/`
- `fiserv-techdocs.agent.md` caiu de 687 para 245 linhas (-64,3%) quando esse agente está ativo
- Nenhuma perda de conteúdo: todo bloco removido tem link correspondente (`docs/agents/README.md`, `templates/techdocs/README.md`, `templates/dod/README.md`)
- `app/manifest/assets-manifest.json` atualizado e validado — os presets `cucumber`, `backend-java`, `frontend-react` e `bankworks` agora referenciam as novas skills; suíte completa (`app/tests`, 159 testes, incluindo `manifestIntegrity.test.ts`) passando

**Negativas / Riscos**:
- Enforcement de `task-context-discovery` e `code-review-corporate-rules` agora depende da skill ser **invocada** pelo agente (via descrição ou referência explícita) em vez de injeção automática — mitigado referenciando as skills explicitamente no corpo dos agentes consumidores (`fiserv-reviewer`, `fiserv-dod`, `fiserv-implementation`, `fiserv-plan`, `fiserv-security`, `fiserv-techdocs`, `fiserv-tester`)
- YAML de frontmatter falha em silêncio — qualquer novo `applyTo` mal configurado não gera erro visível; mitigar sempre com Chat Diagnostics ao alterar `applyTo`
- Verificação de consumo real por sessão (Chat Debug view) ainda pendente de execução manual — a métrica formal desta ADR é a contagem estática de caracteres, não tokens medidos em runtime

---

## Referências

- [docs/reports/context-budget/baseline-before.md](../reports/context-budget/baseline-before.md)
- [docs/reports/context-budget/baseline-after.md](../reports/context-budget/baseline-after.md)
- [AGENTS.md](../../AGENTS.md)
- [docs/agents/README.md](../agents/README.md)
- Anthropic — [Effective context engineering for AI agents](https://www.anthropic.com/engineering/effective-context-engineering-for-ai-agents)
- Anthropic — [Equipping agents for the real world with Agent Skills](https://www.anthropic.com/engineering/equipping-agents-for-the-real-world-with-agent-skills)
- VS Code — [Use custom instructions in VS Code](https://code.visualstudio.com/docs/copilot/customization/custom-instructions)

Ver também [ADR-0004](0004-checkpoint-durvel-e-cache-multiroot.md) — checkpoint durável por task, que reusa a mesma disciplina de cache de sessão descrita aqui.
