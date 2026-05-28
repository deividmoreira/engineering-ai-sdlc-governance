---
name: adr-generator
description: Estruturar ADRs claras para decisões arquiteturais.
category: design
appliesTo: [Java, Node.js, Python]
version: 1.0.0
---

# Objetivo

Estruturar Architecture Decision Records (ADRs) claras, rastreáveis e padronizadas para registrar decisões arquiteturais significativas, garantindo que o contexto, alternativas e consequências fiquem documentados para consulta futura.

# Quando usar

- Ao escolher ou trocar framework, linguagem ou plataforma
- Ao alterar padrão arquitetural (ex: monólito → microsserviços, REST → eventos)
- Ao adotar serviço gerenciado (ex: RDS, ElastiCache, SQS)
- Ao desviar de um padrão corporativo estabelecido (com justificativa)
- Ao definir estratégia de integração entre serviços

# Instruções

1. Identifique a decisão arquitetural que precisa ser registrada e confirme que se enquadra nos critérios de obrigatoriedade
2. Crie o arquivo seguindo a convenção de nomes: `docs/adr/NNNN-titulo-kebab-case.md` (ex: `0001-adocao-postgresql.md`)
3. Preencha o **Status**: `Proposta`, `Aceita`, `Substituída` ou `Rejeitada`
4. Descreva o **Contexto**: problema, restrições técnicas, requisitos de negócio e pressões que motivam a decisão
5. Registre a **Decisão**: declaração clara e objetiva do que foi decidido, usando linguagem afirmativa ("Adotaremos X")
6. Documente no mínimo 2 **Alternativas consideradas** com prós e contras de cada uma
7. Liste as **Consequências** positivas e negativas da decisão, incluindo impactos em manutenção, custo e complexidade
8. Adicione seção de **Conformidade** indicando guardrails e standards atendidos ou que necessitam exceção
9. Vincule a ADR ao ticket/issue relacionado (Jira, GitLab Issue)
10. Submeta a ADR para revisão de pelo menos 1 arquiteto antes de aceitar

# Checklist de verificação

- [ ] Arquivo segue convenção `docs/adr/NNNN-titulo.md`
- [ ] Status está definido (Proposta, Aceita, Substituída, Rejeitada)
- [ ] Contexto descreve o problema e as restrições
- [ ] Decisão é clara, objetiva e afirmativa
- [ ] Mínimo 2 alternativas documentadas com prós/contras
- [ ] Consequências positivas e negativas listadas
- [ ] Impacto em custo e operação é mencionado
- [ ] Referência ao ticket/issue incluída
- [ ] Revisão de arquiteto solicitada

# Exemplos

## Bom: ADR com contexto completo e alternativas
```markdown
# ADR-0003: Adoção de PostgreSQL como banco de dados principal

## Status
Aceita

## Contexto
O serviço de pagamentos precisa de banco relacional com suporte a transações ACID.
Atualmente usamos Oracle, mas a licença expira em 6 meses e o custo de renovação
é 3x maior. Precisamos de compatibilidade com RDS para operação em nuvem.

## Decisão
Adotaremos PostgreSQL 15 via Amazon RDS como banco de dados principal.

## Alternativas consideradas
1. **Renovar Oracle** — Prós: sem migração. Contras: custo 3x, vendor lock-in.
2. **MySQL** — Prós: popular, RDS suportado. Contras: menor suporte a JSON, partitioning limitado.
3. **PostgreSQL** — Prós: open-source, RDS suportado, extensões ricas. Contras: migração necessária.

## Consequências
- (+) Redução de 70% no custo de licenciamento
- (+) Compatibilidade nativa com RDS e extensões como PostGIS
- (-) Necessidade de migração de schemas e procedures
- (-) Equipe precisa de treinamento em PostgreSQL
```

## Ruim: ADR sem alternativas e sem consequências
```markdown
# ADR: Usar PostgreSQL

## Decisão
Vamos usar PostgreSQL.
```

# Escalation

- ADR envolve mudança de stack principal → escalar para arquiteto líder
- ADR desvia de guardrail corporativo → escalar para comitê de arquitetura
- ADR impacta dados PCI/sensíveis → escalar para time de segurança

# Referências

- `.github/instructions/documentation-standards.md`
- `.github/instructions/engineering-principles.md`
