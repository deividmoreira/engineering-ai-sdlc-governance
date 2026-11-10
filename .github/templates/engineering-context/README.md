# Templates: Contexto de engenharia do APM

## O que é este template

Modelos de cada entregável produzido por `fiserv-context-discovery` e auditado por `fiserv-context-auditor`. Convenções (confiança, fonte, UAT, frontmatter): `.github/skills/engineering-context/SKILL.md`. Decisão arquitetural: `docs/adr/0011-apm-engineering-context.md`.

Substitua todo placeholder `{...}` por dado real levantado — nunca deixe o placeholder no arquivo final. Toda afirmação de negócio leva fonte + nível de confiança (`[C]`/`[I]`/`[X]`/`[O]`).

---

## Arquivo: `AGENTS.md` (repo do APM e de cada Component)

```markdown
# {Nome do APM ou Component}

{3 a 5 linhas: o que faz, qual problema de negócio resolve}

- Contexto completo do APM: [docs/context/overview.md](docs/context/overview.md) (ou link para o repo do APM, se este arquivo for de um Component)
- Convenção de confiança: `[C]` confirmada · `[I]` inferida · `[X]` conflitante · `[O]` órfã

## Build e testes

| Comando | Descrição |
|---|---|
| `{comando de build}` | {descrição} |
| `{comando de teste}` | {descrição} |

## Áreas de risco

> ⚠️ **Não alterar sem revisão humana.** Dúvida Crítica em aberto.

| Dúvida | Módulos/arquivos afetados | Referência |
|---|---|---|
| {pergunta ao owner, resumida} | {caminhos} | `docs/context/doubts.md#{id}` |

## Regra de manutenção

Todo PR que altera comportamento, integração ou modelo de dados deve atualizar o documento correspondente em `docs/context/` e o `catalog-info.yaml` no mesmo PR. Dúvida respondida pelo owner deve ser movida para o documento do domínio, com fonte `owner, {data}`.
```

---

## Arquivo: `catalog-info.yaml` — System (repo dono do APM)

```yaml
apiVersion: backstage.io/v1alpha1
kind: System
metadata:
  name: {apm-id-slug}          # ex.: apm0002806-chargeback
  title: "{APM ID} — {Nome do APM}"
  description: |
    {Propósito de negócio do APM em 2-3 frases}
  annotations:
    context/other-side: pending   # remover quando não houver integração pendente
spec:
  owner: {squad dono do APM}
  domain: {dominio-de-negocio}
```

## Arquivo: `catalog-info.yaml` — Component/API/Resource (cada repo)

```yaml
apiVersion: backstage.io/v1alpha1
kind: Component
metadata:
  name: {component-slug}
  title: "{Nome legível}"
  annotations:
    context/other-side: pending   # apenas se houver integração com outro lado desconhecido
spec:
  type: service
  owner: {squad}
  system: {apm-id-slug}
  providesApis: [{api-slug}]       # remover se não expõe API
  consumesApis: [{api-slug-externa}]  # remover se não consome
  dependsOn: [Resource:{recurso}]
```

---

## Arquivo: `docs/context/overview.md`

```markdown
---
apm_id: {APM_ID}
type: overview
domain: transversal
components: [{component-1}, {component-2}]
owner: {squad}
last_reviewed: {YYYY-MM-DD}
validation_status: pendente
---

# Visão geral — {Nome do APM}

## Propósito
{O que o APM faz, para quem, por quê — fonte e confiança}

## Fronteiras
### O que é responsabilidade deste APM
- {item} ({fonte}, `[C|I|X|O]`)

### O que NÃO é responsabilidade deste APM (pertence a outro APM)
- {item} — pertence a {outro APM ou "pendente"} ({fonte})

## Capacidades de negócio
| Capacidade | Descrição | Domínio relacionado |
|---|---|---|
| {nome} | {descrição} | `docs/context/domains/{dominio}.md` |

## C4 — Contexto

```mermaid
flowchart TB
    user["Usuário / Sistema consumidor"] --> apm["{Nome do APM}"]
    apm --> ext["Sistema externo (outro lado pendente ou identificado)"]
```

## C4 — Containers

```mermaid
flowchart TB
    subgraph apm["{Nome do APM}"]
        c1["{Component 1}"]
        c2["{Component 2}"]
    end
    c1 --> db[("Banco compartilhado")]
```

## Stack
| Component | Linguagem/Framework | Fonte |
|---|---|---|
| {component} | {stack} | {manifesto:caminho} |
```

---

## Arquivo: `docs/context/domains/{dominio}.md`

```markdown
---
apm_id: {APM_ID}
type: domain
domain: {dominio}
components: [{component}]
owner: {squad}
last_reviewed: {YYYY-MM-DD}
validation_status: pendente
---

# Domínio: {Nome do domínio}

## RN-{NNN}: {Nome da regra}
**Confiança**: `[C|I|X|O]` — **Fonte**: {fonte}

{Descrição da regra/validação/cálculo}

**Fluxo**: entrada → {processamento} → saída
**Estados e transições**: {se aplicável}
**Erro/reprocessamento**: {comportamento em falha}
```

---

## Arquivo: `docs/context/journeys.md`

```markdown
---
apm_id: {APM_ID}
type: journey
domain: transversal
components: [{component-1}, {component-2}]
owner: {squad}
last_reviewed: {YYYY-MM-DD}
validation_status: pendente
---

# Jornadas ponta a ponta

## JRN-{NNN}: {Nome da jornada}
**Confiança**: `[C|I|X|O]` — **Fonte**: {fonte}

{Passo a passo atravessando componentes/domínios, referenciando `RN-NNN` por ID}
```

---

## Arquivo: `docs/context/integrations.md`

```markdown
---
apm_id: {APM_ID}
type: integrations
domain: transversal
components: [{component}]
owner: {squad}
last_reviewed: {YYYY-MM-DD}
validation_status: pendente
---

# Integrações

## INT-{NNN}: {Nome da integração}
**Confiança**: `[C|I|X|O]` — **Fonte**: {fonte}

| Direção | Tipo | Endereço/fila/arquivo | Outro lado | Control-M | APM (Dynatrace) |
|---|---|---|---|---|---|
| entrada/saída | REST/fila/arquivo/DB link | {endereço} | {identificado ou "pendente"} | {job ou N/A} | {observado/não observado, janela} |
```

---

## Arquivo: `docs/context/data-model.md`

```markdown
---
apm_id: {APM_ID}
type: data-model
domain: transversal
components: [{component}]
owner: {squad}
last_reviewed: {YYYY-MM-DD}
validation_status: pendente
---

# Modelo de dados

## {NOME_DA_TABELA}
**Tipo**: própria | compartilhada (suspeita) | compartilhada (confirmada)
**Confiança**: `[C|I|X|O]` — **Fonte**: {fonte}

| Módulo | Leitura | Escrita |
|---|---|---|
| {módulo} | ✅/— | ✅/— |

**Triggers/procedures relevantes**: {lista}
**Domínio de valores**: {coluna} → {valores observados via UAT agregado}
```

---

## Arquivo: `docs/context/glossary.md`

```markdown
---
apm_id: {APM_ID}
type: glossary
domain: transversal
components: [{component}]
owner: {squad}
last_reviewed: {YYYY-MM-DD}
validation_status: pendente
---

# Glossário

## TERM-{NNN}: {Termo}
**Sinônimos**: {lista}
**Nomenclatura por bandeira** (se aplicável): {Visa: X; Mastercard: Y; Elo: Z}
**Definição**: {definição} ({fonte}, `[C|I|X|O]`)
```

---

## Arquivo: `docs/context/decisions.md`

```markdown
---
apm_id: {APM_ID}
type: decisions
domain: transversal
components: [{component}]
owner: {squad}
last_reviewed: {YYYY-MM-DD}
validation_status: pendente
---

# Restrições e decisões

## DEC-{NNN}: {Nome da restrição}
**Confiança**: `[C|I|X|O]` — **Fonte**: {fonte}

{Prazo regulatório, SLA, ou link para ADR relacionado}
```

---

## Arquivo: `docs/context/doubts.md`

```markdown
---
apm_id: {APM_ID}
type: doubts
domain: transversal
components: [{component}]
owner: {squad}
last_reviewed: {YYYY-MM-DD}
validation_status: pendente
---

# Registro de dúvidas

**Resumo**: {N} Críticas, {N} Importantes, {N} Médias, {N} Nice to have

## As 10 perguntas que mais destravam o conhecimento
1. {pergunta}

## Tabela completa

| ID | Prioridade | Tipo | Domínio | Pergunta ao owner | Hipótese | Evidências | Impacto se errado | Status |
|---|---|---|---|---|---|---|---|---|
| DBT-{NNN} | Crítica/Importante/Média/Nice to have | X/O/I | {domínio} | {pergunta fechada} | {hipótese} | {fontes} | {impacto} | aberta/respondida |
```

---

## Arquivo: `docs/context/golden-questions.md`

```markdown
---
apm_id: {APM_ID}
type: golden-questions
domain: transversal
components: [{component}]
owner: {squad}
last_reviewed: {YYYY-MM-DD}
validation_status: pendente
---

# Perguntas de referência

| # | Pergunta | Resposta esperada | Fonte | Status |
|---|---|---|---|---|
| 1 | {pergunta sobre integração/regra/dado/fluxo/impacto} | {resposta} | {fonte} | pendente de validação do owner |
```

---

## Arquivo: `docs/context/sources.md`

```markdown
---
apm_id: {APM_ID}
type: sources
domain: transversal
components: [{component}]
owner: {squad}
last_reviewed: {YYYY-MM-DD}
validation_status: pendente
---

# Fontes e cobertura

| Fonte | Acessível | Volume | Período | Lacunas |
|---|---|---|---|---|
| JIRA | sim/não | {N tickets} | {período} | {lacuna ou "nenhuma"} |
| Confluence | sim/não | {N páginas} | {período} | |
| SharePoint | sim/não | {N arquivos} | {período} | |
| UAT | sim/não | {N schemas} | — | |
| Control-M | sim/não | {N jobs} | {período} | |
| APM (Dynatrace) | sim/não | — | {janela observada, ex.: 90 dias} | |

## Consultas UAT executadas
| Consulta (resumo) | Motivo | Data |
|---|---|---|
| {ex.: COUNT(*) GROUP BY status em PEDIDO} | {confirmar hipótese X} | {data} |

## Padrões de busca utilizados
{lista por stack, conforme `.github/skills/engineering-context/SKILL.md`}
```

---

## Arquivo: `docs/context/_progress.md`

```markdown
# Progresso do levantamento — {APM_ID}

**Última atualização**: {YYYY-MM-DD HH:MM}
**Escopo desta sessão**: apm | component ({component})

## Fases concluídas
- [x] Fase 1 — Inventário de fontes
- [ ] Fase 2 — Extração estrutural

## Módulos/componentes já analisados
- {componente/módulo}

## Próximos passos
{uma frase objetiva}
```

---

## Arquivo: `docs/context/validation-report.md` (gerado pelo `fiserv-context-auditor`)

```markdown
# Relatório de validação do contexto — {APM_ID}

**Modo**: AUDITORIA | PR
**Data**: {YYYY-MM-DD}
**Auditor**: fiserv-context-auditor ({modelo})

## Veredito: Aprovado | Aprovado com ressalvas | Reprovado

| Critério | Resultado |
|---|---|
| Achados Bloqueantes | {N} |
| Proveniência suportada (V2) | {%} |
| Completude de integrações (V4) | {%} |
| Completude de tabelas (V4) | {%} |
| Perguntas de referência corretas (V7) | {%} |
| Dúvidas com prioridade correta (V6) | {%} |

## Achados

| ID | Severidade | Verificação | Descrição | Evidência | Correção sugerida |
|---|---|---|---|---|---|
| F-{NNN} | Bloqueante/Alta/Média/Baixa | V{N} | {descrição} | {fonte revisitada} | {correção} |

## Dúvidas novas encontradas pelo auditor
{no formato de doubts.md, para o levantamento incorporar}
```

---

## Exemplo: schema de frontmatter em JSON Schema (para o validador de CI — Fase 6)

Ver `scripts/validate-engineering-context.sh` e o schema embutido nele.
