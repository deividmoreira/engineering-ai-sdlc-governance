# Fluxo de geração do contexto de engenharia de um APM

> Decisão de arquitetura: [ADR-0011](../adr/0011-apm-engineering-context.md) (repositório dedicado por APM, dono do `kind: System`) e [ADR-0012](../adr/0012-regras-de-negocio-por-jornada.md) (regras de negócio por jornada).

## Os três agentes responsáveis

O contexto do APM é gerado por três agentes:

- **`fiserv-context-discovery`** faz o levantamento.
- **`fiserv-context-auditor`** confere esse levantamento de forma independente.
- **`fiserv-techdocs`** publica o resultado no Backstage.

## Diagrama

```mermaid
flowchart TD
    U([Usuário / Arquiteto]) -->|"escopo=apm · foco=completo<br/>APM ID + fontes"| CD

    subgraph GEN["Geração do contexto do APM (repositório dedicado do APM)"]
        CD["fiserv-context-discovery<br/>Fases 1–9<br/>(retoma via _progress.md)"]
        CA["fiserv-context-auditor<br/>modo AUDITORIA · V1..V10<br/>(sessão nova, outro modelo)"]
        TD["fiserv-techdocs<br/>publica mkdocs.yml / nav / index<br/>(não altera docs/context/)"]
    end

    CD -->|"AGENTS.md · catalog-info.yaml (System)<br/>docs/context/*"| CD_OUT[(Contexto gerado)]
    CD -->|"🔍 Validate Context"| CA
    CA -->|"validation-report.md"| V{Veredito}
    V -->|"Reprovado<br/>Bloqueante/Alto"| R["🔁 Revisar Levantamento<br/>(foco: completo ou regras)"]
    R --> CD
    V -->|"Aprovado / com ressalvas"| OW{{"Validação do application owner<br/>golden-questions + dúvidas Críticas"}}
    OW -->|"📄 Publish TechDocs"| TD
    TD -->|"validate-engineering-context.sh<br/>mkdocs build --strict"| PUB([Contexto publicado no Backstage])

    PUB --> CC["fiserv-context-discovery<br/>escopo=component<br/>(um por repo de Component)"]
    CC --> AG([AGENTS.md curto + Áreas de risco<br/>+ link para o contexto do APM])
```

## Ordem das etapas

| # | Etapa | Responsável | Entrada | Saída |
|---|---|---|---|---|
| 1 | Levantamento de contexto (escopo `apm`, Fases 1–9: fontes, código, UAT, JIRA, Confluence, SharePoint, Control-M, APM/Dynatrace) | `fiserv-context-discovery` | APM ID, repositório(s), fontes disponíveis | `AGENTS.md`, `catalog-info.yaml` (`kind: System`), `docs/context/*` |
| 2 | Auditoria independente (modo `AUDITORIA`, verificações V1–V10) | `fiserv-context-auditor` | `docs/context/*` gerado | `docs/context/validation-report.md` + veredito |
| 2a | Revisão do levantamento (somente se reprovado/achados Bloqueante ou Alto) | `fiserv-context-discovery` | Achados do relatório de validação | `docs/context/*` corrigido, seguido de nova auditoria |
| 3 | Validação humana | Application owner | `golden-questions.md` + dúvidas Críticas de `doubts.md` | Respostas registradas com fonte `owner, {data}` |
| 4 | Publicação no Backstage/TechDocs | `fiserv-techdocs` | `docs/context/*` aprovado | `mkdocs.yml` (nav) + `docs/index.md` atualizados — conteúdo de `docs/context/` nunca é alterado |
| 5 | Geração de `AGENTS.md` por Component (um por repositório de código do APM) | `fiserv-context-discovery` (escopo `component`) | Contexto do APM já publicado | `AGENTS.md` curto + Áreas de risco + link para o contexto do APM |
| 6 | Manutenção contínua a cada PR que muda comportamento/integração/dados | `fiserv-dod` (Etapa 7) delega a `fiserv-techdocs` + `fiserv-context-auditor` (modo `PR`) | Diff da tarefa | Achado Bloqueante soma ao critério `docs-techdocs` do DoD — não é um critério novo |

## Regras

- Somente leitura fora de `docs/context/`, `AGENTS.md` e `catalog-info.yaml` — nenhum agente de contexto altera código de produção, banco, JIRA, Confluence ou SharePoint.
- Fonte inacessível não bloqueia o levantamento: vira lacuna registrada em `sources.md` (fail-open).
- Toda afirmação tem fonte e nível de confiança `[C] [I] [X] [O]`; divergência nunca é resolvida pelo agente — vira dúvida.
- `fiserv-context-auditor` roda, idealmente, em sessão nova e com modelo diferente do `fiserv-context-discovery`, para reduzir correlação de erro.
- `fiserv-techdocs` só publica navegação (`mkdocs.yml`, `docs/index.md`) — nunca escreve o conteúdo técnico/funcional de `docs/context/`.
- UAT: apenas metadados e agregações, nunca valor individual de linha; toda consulta é registrada em `sources.md`.

## Referências

- [.github/agents/fiserv-context-discovery.agent.md](../../.github/agents/fiserv-context-discovery.agent.md)
- [.github/agents/fiserv-context-auditor.agent.md](../../.github/agents/fiserv-context-auditor.agent.md)
- [.github/agents/fiserv-techdocs.agent.md](../../.github/agents/fiserv-techdocs.agent.md)
- [.github/agents/fiserv-dod.agent.md](../../.github/agents/fiserv-dod.agent.md) — Etapa 7 (manutenção contínua via modo PR)
- [.github/skills/engineering-context/SKILL.md](../../.github/skills/engineering-context/SKILL.md)
- [.github/skills/business-rules-extraction/SKILL.md](../../.github/skills/business-rules-extraction/SKILL.md)
