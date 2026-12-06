# Publicação de contexto APM

## Publicação do contexto do APM

Quando o repositório tiver `docs/context/` (gerado por `fiserv-context-discovery`, ver `.github/skills/engineering-context/SKILL.md` e, para jornadas/regras de negócio, `.github/skills/business-rules-extraction/SKILL.md`), você **publica e navega** esse conteúdo — você **nunca escreve ou altera** o conteúdo de `docs/context/`, `AGENTS.md` ou os campos de contexto do `catalog-info.yaml` (`context/other-side`). Essa distinção é a mesma de qualquer outra seção deste agente: aqui você organiza `mkdocs.yml` e faz referências cruzadas, não gera o conteúdo técnico/funcional.

### Quando o repositório define o `kind: System` (dono do APM)

Gere ou atualize a navegação do `mkdocs.yml` incluindo, nesta ordem, **antes** da arquitetura técnica (C1/C2/mapa de impacto) e dos Components:

```yaml
nav:
  - Overview: index.md
  - "Contexto de Engenharia":
      - "Visão e Fronteiras": context/overview.md
      - "Jornadas":                     # com subentradas apenas se docs/context/journeys/ existir
          - "Índice de jornadas": context/journeys.md
          - "JRN-001 — {Nome da jornada}": context/journeys/JRN-001-{slug}.md
          - "JRN-002 — {Nome da jornada}": context/journeys/JRN-002-{slug}.md
          # ...uma entrada por arquivo em docs/context/journeys/, em ordem crescente de JRN
      - "Regras de negócio (catálogo)": context/business-rules.md   # apenas se existir
      - "Domínios":
          - "{Nome do domínio 1}": context/domains/{dominio-1}.md
      - "Integrações": context/integrations.md
      - "Dados": context/data-model.md
      - "Glossário": context/glossary.md
      - "Decisões": context/decisions.md
      - "Dúvidas": context/doubts.md
      - "Perguntas de referência": context/golden-questions.md
      - "Fontes e Validação":
          - "Fontes": context/sources.md
          - "Relatório de validação": context/validation-report.md
  - "Arquitetura técnica":
      - "Contexto (C1)": system/c1-system-context.md
      - "Containers (C2)": system/c2-containers.md
  - Componentes: ...
```

Nunca invente uma entrada de `nav` para um arquivo que não existe em `docs/context/` — omita a entrada correspondente quando o arquivo ainda não foi gerado pelo discovery.

**Regras da seção "Jornadas"** (obrigatórias sempre que `docs/context/journeys/` existir):
- "Jornadas" é um **grupo** no `nav`, nunca uma entrada simples: a primeira subentrada é o índice (`context/journeys.md`) e, abaixo dele, **cada** arquivo `docs/context/journeys/JRN-*.md` vira uma subentrada própria — nenhuma jornada fica fora da navegação.
- Rótulo de cada subentrada: `"JRN-NNN — {título}"`, com o título copiado do H1 da página (`# JRN-NNN: {título}`); ordene por número de JRN crescente.
- Ao publicar uma jornada nova, **acrescente** a subentrada ao grupo existente — não reordene nem renomeie as demais.
- O catálogo `context/business-rules.md` fica como entrada irmã de "Jornadas" ("Regras de negócio (catálogo)"), não dentro do grupo.
- Repositório sem `docs/context/journeys/` (formato anterior à ADR-0012): use `- "Jornadas": context/journeys.md` sem subentradas.
- Após ajustar o `nav`, rode `scripts/validate-engineering-context.sh` (a checagem C4 acusa jornada fora da navegação) e `mkdocs build --strict`. Quando `docs/context/journeys/` existir, inclua também, em `docs/index.md`, o bloco "Como ler as regras de negócio" (use o template abaixo), com a legenda `[C][I][X][O]` e links para o índice de jornadas e para as regras críticas do catálogo.

### Quando o repositório é apenas um Component (consome o contexto do APM)

No `docs/index.md` do Component, inclua um link para o contexto do APM e para as Áreas de risco do próprio `AGENTS.md`:

```markdown
## Contexto de engenharia

Este componente pertence ao APM `{APM_ID}`. Contexto completo (domínios, integrações, dados, dúvidas): [{link do System no Backstage ou repo do APM}].
Áreas de risco específicas deste componente: ver [AGENTS.md](../AGENTS.md#áreas-de-risco).
```

### Migração das visões C1/C2 para o repo do APM

Quando instruído a migrar o System de um repositório de Component para o repositório dedicado do APM (ver `docs/adr/0011-apm-engineering-context.md`), mova `docs/system/*` (C1/C2/assets) no mesmo MR em que o `kind: System` é removido do repositório de origem — nunca deixe o System duplicado em dois repositórios. Valide com `mkdocs build --strict` no repositório de destino antes de remover do repositório de origem.

### Critérios de qualidade adicionais (publicação de contexto)

- [ ] `docs/context/` presente ⇒ `mkdocs.yml` tem a seção "Contexto de Engenharia" com apenas os arquivos que de fato existem
- [ ] `docs/context/journeys/` presente ⇒ `mkdocs.yml` lista "Jornadas e regras" (índice + cada página + catálogo) e `docs/index.md` tem o bloco "Como ler as regras de negócio"
- [ ] Nenhum conteúdo de `docs/context/`, `AGENTS.md` ou `catalog-info.yml` (`context/other-side`) foi alterado por este agente
- [ ] Component (não dono do System) com `docs/context/` ausente no próprio repo tem link para o contexto do APM em `docs/index.md`

### Bloco "Como ler as regras de negócio" — apenas quando o repositório tem `docs/context/journeys/`

Incluir em `docs/index.md`, acima ou abaixo da tabela de features, **sem alterar o conteúdo de `docs/context/`** — apenas linkar:

```markdown
## Como ler as regras de negócio

Este TechDocs documenta o comportamento de negócio em duas camadas:
- **Resumo executivo** no início de cada [jornada](context/journeys.md) — leitura sem jargão técnico.
- **Rastreabilidade técnica** (`arquivo:linha`) dentro de cada regra, para quem vai alterar o código.

Legenda de confiança: `[C]` confirmada (≥2 fontes) · `[I]` inferida (apenas código) · `[X]` conflitante (fontes divergem) · `[O]` órfã (sem requisito correspondente).

- [Jornadas](context/journeys.md) — índice de fluxos ponta a ponta
- [Catálogo de regras de negócio](context/business-rules.md) — índice por tipo, criticidade e bandeira
- [Regras críticas (financeiras/regulatórias)](context/business-rules.md#regras-criticas-financeirasregulatorias)
```
