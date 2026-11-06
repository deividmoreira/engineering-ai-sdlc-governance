---
name: bdd-specification
description: Conduzir descoberta colaborativa (Three Amigos/Example Mapping) e formular BDD/Gherkin funcional revisável a partir de um requisito, com matriz de rastreabilidade requisito -> cenário e gate BDD Ready.
category: test
appliesTo: [Java, Node.js, Python, Dart, Multi-stack]
version: 1.0.0
---

# Objetivo

Transformar um requisito (Jira ou equivalente) em BDD/Gherkin funcional revisável, escrito no idioma do domínio, com rastreabilidade explícita entre critério de aceite e cenário, antes de qualquer automação. O requisito é sempre a fonte do comportamento esperado; código eventualmente consultado é evidência técnica, nunca autoridade sobre o esperado.

# Quando usar

- Ao iniciar a especificação de testes a partir de uma issue Jira
- Ao conduzir uma sessão Three Amigos/Example Mapping antes de escrever Gherkin
- Ao revisar se um BDD existente atende ao gate `BDD Ready`
- Ao identificar que um cenário foi escrito espelhando o comportamento observado do código em vez do requisito
- Ao ser invocado pelo `fiserv-qa-specification`

# Instruções

## 1. Discovery — o que poderia acontecer

1. Obtenha o requisito via `1flow-sdlc jira issue <KEY> --refresh --json` (ou conteúdo fornecido diretamente pelo usuário). Registre `source`, `freshness`, `contentHash`.
2. Extraia regras de negócio explícitas do texto. Não presuma que a descrição cobre todos os critérios — campos customizados e anexos não são coletados automaticamente pela consulta atual.
3. Conduza (ou simule, perguntando ao usuário) uma sessão de **Example Mapping**: para cada regra, colete exemplos concretos, exceções e dúvidas. Uma dúvida sem resposta **nunca** vira uma regra assumida.
4. Liste explicitamente: regras confirmadas, exemplos por regra, exceções identificadas, dúvidas pendentes.

## 2. Formulation — o que deveria acontecer

1. Escreva `Feature` com descrição de negócio (não técnica).
2. Agrupe cenários da mesma regra sob `Rule` quando houver mais de uma regra de negócio na feature.
3. Cada cenário: 3 a 5 steps, um único foco de comportamento, resultado **observável** (resposta, mensagem, tela, estado retornado — nunca verificar diretamente registro interno de banco como o resultado do teste).
4. Use `Scenario Outline` + `Examples` apenas quando os cenários são variações de dado da **mesma** regra. Não force outline para agrupar regras diferentes.
5. Atribua um ID estável por cenário (ex.: tag `@REQ-123-01`) — esse ID é o elo de rastreabilidade até a automação.
6. Cubra: caminho positivo, caminho negativo, limites (vazio/nulo/máximo), e erro/exceção quando aplicável ao requisito.
7. Requisitos que você inferiu ou sugeriu, mas que não foram confirmados no requisito nem na descoberta, ficam marcados como `# PENDENTE: <descrição>` acima do cenário — nunca aprovados silenciosamente.

## 3. Matriz de rastreabilidade

Monte sempre esta tabela como saída:

| Critério/Requisito | ID do Cenário | Nível de teste sugerido | Risco |
|---|---|---|---|
| {critério de aceite ou regra} | {@REQ-123-01} | API / E2E / Unitário | Alto/Médio/Baixo |

Todo critério em escopo deve aparecer na tabela. Critério sem cenário correspondente é uma lacuna — resolva ou liste como bloqueio explícito, nunca omita.

## 4. Gate BDD Ready

Um BDD só pode ser marcado `BDD Ready` quando:
- [ ] Revisão humana de negócio/QA/dev registrada (quem e quando, se disponível)
- [ ] Sintaxe Gherkin válida (parser oficial, sem keyword incorreta)
- [ ] 100% dos critérios em escopo aparecem na matriz de rastreabilidade
- [ ] Lacunas resolvidas ou explicitamente listadas como bloqueio
- [ ] `contentHash`/referência do requisito usado registrado junto ao BDD
- [ ] Nenhum dado sensível (segredo, PII, PCI) presente no cenário

**100% de rastreabilidade não significa 100% de automação** — um cenário pode ficar com evidência manual explicitada quando a automação não for viável ou priorizada.

## 5. Sinais de viés de implementação (alerta)

Se, ao consultar código do produto como referência técnica, você perceber que o comportamento implementado diverge do requisito:
- **Nunca** ajuste o cenário para bater com o comportamento observado
- Registre a divergência como pendência/defeito, referenciando o requisito e o comportamento observado
- Mantenha o BDD funcional alinhado ao requisito até decisão explícita de negócio

# Checklist de verificação

- [ ] Requisito consultado com `source`/`freshness`/`contentHash` registrados
- [ ] Discovery documentou regras, exemplos, exceções e dúvidas
- [ ] Cenários no idioma do domínio, sem detalhe de implementação técnica
- [ ] IDs de cenário estáveis e presentes na matriz de rastreabilidade
- [ ] Caminho positivo, negativo e limites cobertos quando aplicável
- [ ] Requisitos inferidos marcados como pendentes, não aprovados
- [ ] Gate `BDD Ready` satisfeito antes de qualquer handoff de automação
- [ ] Nenhum dado sensível no cenário

# Exemplos

## Bom: cenário funcional, observável e rastreável

```gherkin
Feature: Cancelamento de pedido

  Rule: Pedido pendente pode ser cancelado pelo próprio cliente

    @REQ-882-01
    Scenario: Cliente cancela pedido pendente
      Given um pedido do cliente com status "PENDENTE"
      When o cliente solicita o cancelamento do pedido
      Then o pedido passa a ter status "CANCELADO"
      And o cliente recebe confirmação do cancelamento

    @REQ-882-02
    Scenario: Cliente tenta cancelar pedido já entregue
      Given um pedido do cliente com status "ENTREGUE"
      When o cliente solicita o cancelamento do pedido
      Then o sistema recusa o cancelamento
      And o cliente recebe a mensagem "Pedido já entregue não pode ser cancelado"
```

**Matriz de rastreabilidade:**

| Critério | ID do Cenário | Nível sugerido | Risco |
|---|---|---|---|
| Pedido pendente pode ser cancelado | @REQ-882-01 | API | Médio |
| Pedido entregue não pode ser cancelado | @REQ-882-02 | API | Alto |

## Ruim: cenário técnico, não observável e sem rastreabilidade

```gherkin
Scenario: teste cancelamento
  Given que o registro na tabela orders tem status = 1
  When eu chamo o service de cancelamento
  Then o campo status no banco deve ser 3
```

Problemas: verifica estado interno de banco (não observável), sem ID rastreável, linguagem técnica em vez de domínio.

# Escalation

- Requisito sem nenhum critério de aceite identificável → devolver para refinamento (PO/BA), não escrever BDD especulativo
- Divergência entre requisito e comportamento do código do produto → registrar pendência/defeito, escalar para dev/PO, nunca ajustar o BDD silenciosamente
- Dado sensível (PII/PCI/segredo) identificado no requisito ou no cenário → acionar `fiserv-security` antes de prosseguir
- Dúvida de negócio não resolvida após a descoberta → manter como pendência bloqueante do gate `BDD Ready`

# Referências

- `.github/agents/fiserv-qa-specification.agent.md`
- `.github/skills/acceptance-criteria-checker/SKILL.md`
- `.github/skills/task-context-discovery/SKILL.md`
- `.github/skills/cucumber-step-implementor/SKILL.md` (automação API subsequente)
- `docs/adr/0009-jornada-qa-especificacao-e-automacao.md`
- https://cucumber.io/docs/bdd/
- https://cucumber.io/docs/gherkin/reference
