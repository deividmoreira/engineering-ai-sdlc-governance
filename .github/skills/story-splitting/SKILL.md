---
name: story-splitting
description: Dividir épicos ou histórias grandes em histórias pequenas e entregáveis.
category: discovery
appliesTo: [Java, Node.js, Python]
version: 1.0.0
---

# Objetivo

Dividir épicos ou histórias grandes em histórias menores, independentes e entregáveis, garantindo que cada história caiba em um sprint, entregue valor ao usuário e siga os critérios INVEST.

# Quando usar

- Ao encontrar história grande demais para caber em 1 sprint
- Ao identificar história com múltiplas responsabilidades ou personas
- Ao refinar épico em histórias implementáveis
- Ao encontrar dificuldade de estimar uma história (sinal de que é grande demais)
- Ao identificar histórias com dependências cíclicas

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
3. Garanta que cada história resultante **entrega valor** — não é apenas uma tarefa técnica
4. Defina **critérios de aceitação** específicos para cada história resultante
5. Mapeie **dependências** entre histórias e ordene pela sequência natural
6. Identifique e elimine **anti-patterns** de splitting
7. Valide que nenhuma história resultante é maior que 1 sprint
8. Confirme com PO que cada história entrega valor independente

# Checklist de verificação

- [ ] Cada história atende critérios INVEST
- [ ] Cada história cabe em 1 sprint
- [ ] Cada história entrega valor ao usuário (não é tarefa técnica)
- [ ] Critérios de aceitação definidos por história
- [ ] Dependências mapeadas e ordenadas
- [ ] Sem anti-patterns (tarefas técnicas disfarcçadas, histórias horizontais)
- [ ] Happy path separado de edge cases
- [ ] Validado com PO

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

## Ruim: split técnico sem valor de negócio (anti-pattern)
```markdown
1. Criar tabela de pedidos no banco
2. Implementar repository
3. Implementar service
4. Implementar controller
5. Criar testes
```

# Escalation

- História não pode ser dividida sem perder valor → escalar para PO e arquiteto
- Dependências cíclicas entre histórias resultantes → repensar a divisão com tech lead
- Épico com > 15 histórias após split → considerar se é realmente 1 épico ou múltiplos

# Referências

- `.github/skills/story-splitting/templates/story-template.md`
- `.github/instructions/documentation-standards.md`
