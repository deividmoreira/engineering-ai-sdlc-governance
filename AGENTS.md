# Fiserv SDLC Agents

Documentação do sistema de agentes de IA assistida para o GitHub Copilot, implementando o modelo de governança corporativo Fiserv.

> Detalhes completos de cada agente (cobertura, critérios, exemplos de uso, fluxos típicos, padrões de invocação, troubleshooting): **[docs/agents/README.md](docs/agents/README.md)**.

## Visão Geral

O sistema é composto por **14 agentes especializados** que cobrem o ciclo completo de desenvolvimento: planejamento, implementação, revisão de segurança, code review, testes, documentação, release, especificação/automação de testes QA e levantamento/auditoria de contexto de engenharia de aplicações legado. Cada agente é focado em uma responsabilidade específica e se comunica com os demais via **handoffs estruturados**.

### Princípios de Design

- **Separação de responsabilidades**: Cada agente tem uma função clara e não invade a responsabilidade de outros
- **Orquestração sequencial**: O fluxo DoD garante que etapas críticas são respeitadas na ordem
- **Guardrails invioláveis**: Segurança e cobertura de testes bloqueiam progresso se não atenderem mínimos
- **Handoffs estruturados**: Comunicação entre agentes é explícita e rastreável
- **Suporte multi-stack**: Todos os agentes suportam Java, TypeScript, Python, Dart e outras linguagens corporativas

---

## Agentes Disponíveis

| Agente | Responsabilidade | Quando invocar | Handoff principal |
|---|---|---|---|
| `fiserv-plan` | Planejamento corporativo | Nova feature, bugfix complexo, mudança arquitetural | ▶ Start Implementation → `fiserv-implementation` |
| `fiserv-implementation` | Implementação multi-stack | Codificar features/bugfixes planejados | ✅ Validate DoD → `fiserv-dod` |
| `fiserv-dod` | Orquestrador de Definition of Done (6 etapas) | Ao concluir tarefa / antes de PR | 🚀 Release Check → `fiserv-release` |
| `fiserv-security` | Segurança profunda (OWASP, CVE, PCI/PII, Fortify) | Novo endpoint, auth, dependência, dado sensível | Code Review → `fiserv-reviewer` |
| `fiserv-reviewer` | Code review técnico (6 dimensões) | Revisão de PR | Generate TechDocs → `fiserv-techdocs` |
| `fiserv-architect` | Avaliação arquitetural e resiliência | Novo serviço/integração, ADR necessário | — (validação, escalado pelo DoD) |
| `fiserv-tester` | Cobertura e estratégia de testes (≥ 90%) | Verificar cobertura, gerar estratégia de testes | Security Review → `fiserv-security` |
| `fiserv-techdocs` | Documentação técnica + Backstage/catalog-info.yml | Documentar feature/plano concluído | Validate DoD (Full) → `fiserv-dod` |
| `fiserv-release` | Prontidão para release (go/no-go) | Antes de promover para produção | — |
| `fiserv-logger` | Logging estruturado (Splunk CIM/Dynatrace) | Criar/revisar código de logging | — |
| `fiserv-cucumber-automator` | Steps Gherkin com `DefaultRestAssuredExprSteps` | Automatizar cenário Cucumber | Validar com Tester → `fiserv-tester` |
| `fiserv-qa-specification` | Especificação BDD a partir do requisito (QA) | Escrever BDD/Gherkin funcional a partir de uma issue Jira | Automatizar API/Web/Mobile → `fiserv-cucumber-automator`/`fiserv-implementation` |
| `fiserv-context-discovery` | Levantamento de contexto de engenharia de um APM (código, UAT, JIRA, Confluence, SharePoint, Control-M, APM/Dynatrace) | Mapear aplicação legado (escopo `apm`) ou gerar `AGENTS.md`/Áreas de risco de um repo (escopo `component`) | 🔍 Validate Context → `fiserv-context-auditor` |
| `fiserv-context-auditor` | Auditoria independente do contexto de engenharia (proveniência, confiança, completude, segurança) | Validar levantamento completo (modo AUDITORIA) ou um PR que altera comportamento/integração/dados (modo PR) | ✅ Validate DoD → `fiserv-dod` |

Exemplos de uso, saídas detalhadas, critérios de severidade, fluxos típicos completos e guia de troubleshooting: **[docs/agents/README.md](docs/agents/README.md)**. Jornada QA completa (especificação → automação): **[docs/qa-workflow/README.md](docs/qa-workflow/README.md)**.

---

## Regras de Ouro

1. **Sempre planejar antes de implementar**: `fiserv-plan` identifica riscos, ADRs e DoD necessário
2. **DoD é inviolável**: Sem ≥ 90% de cobertura ou findings Crítico/Alto, tarefa não sai do DoD
3. **Handoffs são rastreáveis**: Toda transição entre agentes fica registrada em contexto
4. **Agentes não duplicam responsabilidades**: Reviewer não faz security profunda, Tester não faz design review
5. **Retomada de tarefa**: use o checkpoint e a versão aprovada do plano. Revalide o escopo antes de usar a memória de sessão
6. **Guardrails são invioláveis**: GR-SEC-01..07, GR-LOG-01, etc. bloqueiam implementação se violados
7. **Suporte multi-stack**: Detecção automática garante padrões corretos por linguagem

---

## Disciplina de contexto (context budget)

- Ao usar `run_in_terminal`/`get_errors`/tools com output potencialmente grande, prefira grep/filtrar antes de exibir.
- Se precisar preservar o resultado entre turnos, grave um resumo em `/memories/session/` em vez de reexibir o payload completo.
- Instructions com `applyTo: "**"` custam tokens em 100% dos turnos — reserve esse escopo só para regras universais; prefira skill sob demanda para protocolos usados por um subconjunto de agentes.

---

## Estrutura do Projeto

Este projeto é uma estrutura de governança corporativa para desenvolvimento assistido por IA com o GitHub Copilot. Todos os componentes estão organizados dentro da pasta `.github`:

```
.github/
├── agents/          # Definições de agentes especializados (.agent.md)
├── skills/          # Skills reutilizáveis para tarefas específicas (SKILL.md)
├── instructions/    # Padrões e standards por linguagem e tema
├── hooks/           # Git hooks e validações automáticas
├── prompts/         # Prompts pre-configurados para casos de uso
└── AGENTS.md        # Este documento
```

Cada arquivo na pasta `.github` faz parte integrante do framework de desenvolvimento corporativo.

---

## Referências

- **Guardrails**: Ver `instructions/guardrails.md`
- **Skills**: Ver `skills/` (cada skill tem SKILL.md)
- **Instruções**: Ver `instructions/` (padrões por linguagem e tema)
- **Detalhes, exemplos e fluxos dos agentes**: [docs/agents/README.md](docs/agents/README.md)
- **Exemplos de agentes**: Ver `agents/` (cada arquivo `.agent.md` tem detalhes internos)
