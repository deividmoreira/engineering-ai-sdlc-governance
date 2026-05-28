# Template: ADR (Architecture Decision Record)

## O que é este template

Template padronizado para Architecture Decision Records (ADRs) — registro de decisões arquiteturais relevantes com contexto, alternativas consideradas e consequências.

---

## Quando criar um ADR

Criar um ADR para toda decisão arquitetural que:

- **Afeta múltiplos serviços** ou squads
- **É difícil de reverter** (ex: escolha de banco de dados, protocolo de mensageria, framework)
- **Envolve um trade-off significativo** (performance vs. consistência, simplicidade vs. flexibilidade)
- **Contradiz um padrão existente** (e precisa de justificativa registrada)
- **Foi resultado de um spike técnico** relevante

**Não precisa de ADR**: decisões de implementação local, escolhas de bibliotecas menores, convenções de código.

---

## Uso

1. Copiar `adr-template.md` para `docs/adr/` no repositório do serviço ou repositório de arquitetura
2. Nomear como `ADR-[NNNN]-[titulo-slug].md` (ex: `ADR-0001-escolha-de-cache-layer.md`)
3. Preencher todas as seções
4. Abrir MR para aprovação (seguir `.github/instructions/branching-pr-policy.md`)
5. Após aprovação, marcar status como "Aceito"
6. Registrar em `docs/adr/README.md` (índice de ADRs)

---

## Arquivo: `adr-template.md`

```markdown
# ADR-[NNNN]: [Título da Decisão]

**Data**: [YYYY-MM-DD]  
**Status**: [Proposto | Aceito | Deprecado | Supersedido por ADR-XXXX]  
**Contexto**: [nome do serviço/sistema afetado]  
**Decisores**: [nomes dos participantes]  
**Spike relacionado**: [link se existir]

---

## Contexto e problema

[Descrever o problema ou necessidade que levou à decisão.
2-4 parágrafos explicando o contexto técnico, os requisitos,
as restrições e por que é necessário tomar uma decisão agora.]

**Drivers de decisão**:
- [Requisito funcional ou não-funcional 1]
- [Restrição técnica ou organizacional 2]
- [Trade-off principal a considerar]

---

## Opções consideradas

### Opção 1 — [Nome da opção]

[Descrição da opção em 1-2 parágrafos]

**Prós**:
- [Benefício 1]
- [Benefício 2]

**Contras**:
- [Desvantagem 1]
- [Desvantagem 2]

---

### Opção 2 — [Nome da opção]

[Descrição da opção em 1-2 parágrafos]

**Prós**:
- [Benefício 1]

**Contras**:
- [Desvantagem 1]

---

### Opção 3 — [Nome da opção] *(se aplicável)*

[...]

---

## Decisão

**Opção escolhida**: Opção [N] — [Nome]

### Justificativa

[Por que esta opção foi escolhida. Quais critérios foram decisivos.
Referenciar os drivers de decisão listados acima.]

### Condições de revisão

Esta decisão deve ser revisada se:
- [Condição 1 — ex: volume aumentar 10x]
- [Condição 2 — ex: surgir nova opção X madura]

---

## Consequências

### Positivas
- [Benefício esperado 1]
- [Benefício esperado 2]

### Negativas / Limitações
- [Custo ou limitação 1]
- [Dívida técnica antecipada, se houver]

### Riscos
- [Risco 1 + mitigação planejada]

---

## Implementação

**Passos de implementação**:
1. [Passo 1]
2. [Passo 2]

**Prazo estimado**: [data ou sprint]  
**Responsável**: [squad ou pessoa]

---

## Referências

- [Link para RFC, RFC ou spec relevante]
- [Link para spike que originou a decisão]
- [Link para ADR relacionado]
- [Documentação da tecnologia escolhida]
```

---

## Arquivo: `docs/adr/README.md` (índice)

```markdown
# ADR Index — [Nome do Serviço / Sistema]

Registro de Architecture Decision Records. Último atualizado: [data].

| ID | Título | Data | Status | Área |
|----|--------|------|--------|------|
| [ADR-0001](ADR-0001-titulo.md) | [Título] | [data] | Aceito | [área] |
| [ADR-0002](ADR-0002-titulo.md) | [Título] | [data] | Aceito | [área] |
```

---

## Ciclo de vida de um ADR

```
Proposto ──▶ Aceito ──▶ [em uso]
    │                       │
    ▼                       ▼
Rejeitado              Deprecado ──▶ Supersedido por ADR-XXXX
(mantido para          (não mais
 registro histórico)    recomendado)
```

- **Proposto**: em revisão, aguardando aprovação
- **Aceito**: aprovado e em vigor
- **Deprecado**: ainda em uso mas não recomendado para novos projetos
- **Supersedido**: substituído por novo ADR (referenciar o sucessor)

---

## Templates relacionados

- `.github/skills/adr-generator/` — skill para gerar ADR via AI com contexto de codebase
- `.github/instructions/documentation-standards.md` — padrões gerais de documentação

---

## Exemplos de ADRs

### Bons exemplos de títulos
- `ADR-0001-uso-de-kafka-para-eventos-de-dominio.md`
- `ADR-0002-cache-redis-para-tokens-jwt.md`
- `ADR-0003-estrategia-de-versionamento-de-api-por-url.md`
- `ADR-0004-rejeicao-de-graphql-em-favor-de-rest.md`

### Exemplos ruins (muito vagos)
- `ADR-0001-banco-de-dados.md` ← o que sobre banco?
- `ADR-0002-microservicos.md` ← qual decisão específica?
