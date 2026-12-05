---
name: story-splitting
description: Dividir épicos ou histórias grandes em histórias pequenas e entregáveis.
category: discovery
appliesTo: [Java, Node.js, Python, SQL, PLSQL, Oracle]
version: 1.1.0
---

# Objetivo

Dividir épicos ou histórias grandes em histórias menores, independentes e entregáveis, garantindo que cada história caiba em um sprint, entregue valor ao usuário e siga os critérios INVEST.

# Quando usar

- Ao encontrar história grande demais para caber em 1 sprint
- Ao identificar história com múltiplas responsabilidades ou personas
- Ao refinar épico em histórias implementáveis
- Ao encontrar dificuldade de estimar uma história (sinal de que é grande demais)
- Ao identificar histórias com dependências cíclicas

## Específico para PL/SQL

- Ao separar mudança de modelo de dados (DDL) da regra de negócio que a consome
- Ao separar backfill/migração histórica do processamento de novas transações
- Ao dividir alteração que toca package PL/SQL, processo SOA e layout EDI ao mesmo tempo
- Quando o script de deploy fica grande demais para revisar ou reverter com segurança

# Instruções

1. Avalie se a história atende os critérios **INVEST**:
   - **I**ndependent: pode ser implementada sem depender de outra história?
   - **N**egotiable: é flexível o suficiente para discussão?
   - **V**aluable: entrega valor perceptível ao usuário ou negócio?
   - **E**stimable: o time consegue estimar com confiança?
   - **S**mall: cabe em 1 sprint (3-5 dias de dev)?
   - **T**estable: pode ser testada de forma independente?
2. Se a história não atende INVEST, aplique **heurísticas de split**:
   - **Por dados**: CRUD separado (criar, ler, atualizar, deletar)
   - **Por operação**: cada ação de negócio vira uma história
   - **Por persona**: separar por tipo de usuário (admin, cliente, operador)
   - **Por etapa do workflow**: separar por passo do fluxo
   - **Por regra de negócio**: cada regra complexa vira história separada
   - **Por interface**: API vs UI vs batch
   - **Por cenário**: happy path primeiro, edge cases depois
   - **(PL/SQL) Por bandeira/adquirente**: Visa primeiro, Master e ELO depois
   - **(PL/SQL) Por canal/processo**: processo SOA, rotina batch e retorno EDI como histórias distintas
   - **(PL/SQL) Por horizonte de dados**: novas transações primeiro, backfill histórico depois
   - **(PL/SQL) Por instituição/produto**: piloto em uma instituição antes do rollout geral
3. Garanta que cada história resultante **entrega valor** — não é apenas uma tarefa técnica
4. Defina **critérios de aceitação** específicos para cada história resultante
5. Mapeie **dependências** entre histórias e ordene pela sequência natural
6. Identifique e elimine **anti-patterns** de splitting
7. Valide que nenhuma história resultante é maior que 1 sprint
8. Confirme com PO que cada história entrega valor independente
9. Em histórias PL/SQL, garanta que cada uma seja **deployável e reversível isoladamente**: script próprio em `scripts/BAN-XXXX/` (ou changelog Liquibase), rollback definido e compatibilidade mantida com o código em produção até a história seguinte entrar

# Checklist de verificação

- [ ] Cada história atende critérios INVEST
- [ ] Cada história cabe em 1 sprint
- [ ] Cada história entrega valor ao usuário (não é tarefa técnica)
- [ ] Critérios de aceitação definidos por história
- [ ] Dependências mapeadas e ordenadas
- [ ] Sem anti-patterns (tarefas técnicas disfarcçadas, histórias horizontais)
- [ ] Happy path separado de edge cases
- [ ] Validado com PO
- [ ] (PL/SQL) Cada história é deployável e reversível isoladamente
- [ ] (PL/SQL) DDL compatível com a versão anterior do código (sem breaking change entre histórias)
- [ ] (PL/SQL) Backfill histórico separado do processamento corrente
- [ ] (PL/SQL) Ordem de execução dos scripts entre histórias documentada

# Exemplos

## Bom: split por operação e persona
```markdown
Épico: Gerenciamento de pedidos

Histórias resultantes:
1. Como cliente, quero criar um pedido com itens selecionados
2. Como cliente, quero visualizar o status do meu pedido
3. Como operador, quero atualizar o status de um pedido
4. Como admin, quero cancelar um pedido com justificativa
5. Como cliente, quero receber notificação quando o status mudar
```

## Bom: split PL/SQL por bandeira, canal e horizonte de dados
```markdown
Épico: [BAN-11132] Estorno parcial de transações

Histórias resultantes:
1. Como portador Visa, quero receber estorno parcial na transação online
   (package `PKG_BW_ESTORNO` + DDL de valor residual, deploy reversível)
2. Como operador, quero que o processo SOA 001438 aceite estorno parcial Visa
3. Como adquirente, quero receber o valor efetivamente estornado no retorno EDI
4. Como portador Master, quero receber estorno parcial (reuso da regra da história 1)
5. Como área de conciliação, quero backfill dos estornos manuais dos últimos 90 dias

Ordem: 1 → 2 → 3 → 4 → 5 (backfill por último, após regra estável em produção)
```

## Ruim: split técnico sem valor de negócio (anti-pattern)
```markdown
1. Criar tabela de pedidos no banco
2. Implementar repository
3. Implementar service
4. Implementar controller
5. Criar testes
```

## Ruim: split PL/SQL por camada de objeto (anti-pattern)
```markdown
1. Criar as tabelas e índices
2. Criar a package spec
3. Criar a package body
4. Alterar o processo SOA
5. Escrever o script de deploy
```
> Nenhuma história entrega valor sozinha e nada é testável até a última.

# Escalation

- História não pode ser dividida sem perder valor → escalar para PO e arquiteto
- Dependências cíclicas entre histórias resultantes → repensar a divisão com tech lead
- Épico com > 15 histórias após split → considerar se é realmente 1 épico ou múltiplos
- Split exige DDL incompatível com a versão em produção → envolver DBA (agente `fiserv-dba`) para estratégia de migração em etapas
- Backfill de grande volume sem janela de execução disponível → escalar para DBA e time de operações

# Referências

- `.github/skills/story-splitting/templates/story-template.md`
- `.github/instructions/documentation-standards.md`
- `.github/instructions/plsql.instructions.md`
- `.github/skills/plsql-plan-standards/SKILL.md`
