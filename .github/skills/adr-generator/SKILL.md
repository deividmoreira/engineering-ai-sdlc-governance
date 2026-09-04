---
name: adr-generator
description: Estruturar ADRs claras para decisões arquiteturais.
category: design
appliesTo: [Java, Node.js, Python, SQL, PLSQL, Oracle]
version: 1.1.0
---

# Objetivo

Estruturar Architecture Decision Records (ADRs) claras, rastreáveis e padronizadas para registrar decisões arquiteturais significativas, garantindo que o contexto, alternativas e consequências fiquem documentados para consulta futura.

# Quando usar

- Ao escolher ou trocar framework, linguagem ou plataforma
- Ao alterar padrão arquitetural (ex: monólito → microsserviços, REST → eventos)
- Ao adotar serviço gerenciado (ex: RDS, ElastiCache, SQS)
- Ao desviar de um padrão corporativo estabelecido (com justificativa)
- Ao definir estratégia de integração entre serviços

## Específico para PL/SQL (bankworks-core)

- Ao mudar a estratégia de versionamento/deploy de objetos de banco (ex: scripts `scripts/BAN-XXXX/` → Liquibase)
- Ao alterar o padrão de integração de processos SOA/EDI (ex: nova fila, novo contrato XML, mudança de orquestração)
- Ao decidir sobre particionamento, indexação ou estratégia de purge/retenção em tabelas de grande volume
- Ao escolher onde a regra de negócio reside (package PL/SQL vs. serviço de aplicação)
- Ao introduzir novo padrão de package/table function que se torne referência para outros times

# Instruções

1. Identifique a decisão arquitetural que precisa ser registrada e confirme que se enquadra nos critérios de obrigatoriedade
2. Crie o arquivo seguindo a convenção de nomes: `docs/adr/NNNN-titulo-kebab-case.md` (ex: `0001-adocao-postgresql.md`)
3. Preencha o **Status**: `Proposta`, `Aceita`, `Substituída` ou `Rejeitada`
4. Descreva o **Contexto**: problema, restrições técnicas, requisitos de negócio e pressões que motivam a decisão
5. Registre a **Decisão**: declaração clara e objetiva do que foi decidido, usando linguagem afirmativa ("Adotaremos X")
6. Documente no mínimo 2 **Alternativas consideradas** com prós e contras de cada uma
7. Liste as **Consequências** positivas e negativas da decisão, incluindo impactos em manutenção, custo e complexidade
8. Adicione seção de **Conformidade** indicando guardrails e standards atendidos ou que necessitam exceção
9. Vincule a ADR ao ticket/issue relacionado (Jira, GitLab Issue).
10. Em decisões PL/SQL, documente também: objetos impactados (packages, tabelas, views, triggers, processos SOA), estratégia de deploy (script `scripts/BAN-XXXX/` ou changelog Liquibase), plano de rollback e impacto em performance/volume
11. Submeta a ADR para revisão de pelo menos 1 arquiteto antes de aceitar (em mudanças de modelo de dados, inclua também o DBA)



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
- [ ] (PL/SQL) Objetos de banco impactados listados
- [ ] (PL/SQL) Estratégia de deploy e rollback definida (script versionado ou Liquibase)
- [ ] (PL/SQL) Impacto em performance e volume de dados avaliado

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

## Bom: ADR de decisão PL/SQL com objetos e deploy
```markdown
# ADR-0007: Centralizar regras de estorno parcial em package PL/SQL

## Status
Aceita

## Contexto
As regras de estorno parcial estão duplicadas entre o processo SOA 001438 e a
camada de aplicação, causando divergência de resultado entre canais (card BAN-11132).
O volume é de ~2M transações/dia na tabela `INT_TRANSACTION`.

## Decisão
Centralizaremos as regras em `PKG_BW_ESTORNO`, exposto por table function PIPELINED,
consumido pelo processo SOA e pela aplicação.

## Alternativas consideradas
1. **Manter duplicação** — Prós: sem esforço imediato. Contras: divergência persiste, custo de manutenção dobrado.
2. **Centralizar na aplicação** — Prós: testes mais simples. Contras: processo SOA passaria a depender de chamada externa, latência e ponto de falha adicionais.
3. **Centralizar em package PL/SQL** — Prós: fonte única, execução próxima ao dado. Contras: lógica de negócio no banco, testes exigem massa Oracle.

## Objetos impactados
| Objeto | Tipo | Alteração |
|---|---|---|
| `PKG_BW_ESTORNO` | Package | Criação (spec + body) |
| Processo SOA 001438 | Config SOA | Passa a chamar a table function |
| `INT_TRANSACTION` | Tabela | Novo índice `IDX_INT_TRX_REVERSAL` |

## Deploy e rollback
- Deploy: `scripts/BAN-11132/` versionado + changelog Liquibase
- Rollback: `DROP PACKAGE PKG_BW_ESTORNO` e restauração do XML anterior do processo SOA

## Consequências
- (+) Fonte única de verdade para a regra de estorno
- (+) Redução de round-trips do processo SOA
- (-) Lógica de negócio adicional no banco
- (-) Necessidade de massa de teste Oracle para cobertura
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
- ADR altera modelo de dados, particionamento ou estratégia de migração → escalar para DBA (agente `fiserv-dba`)

# Referências

- `.github/instructions/documentation-standards.md`
- `.github/instructions/engineering-principles.md`
- `.github/instructions/plsql.instructions.md`
- `.github/skills/plsql-plan-standards/SKILL.md`
- `.github/skills/plsql-bw-table-function-standards/SKILL.md`
