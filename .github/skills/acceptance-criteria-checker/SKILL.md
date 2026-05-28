---
name: acceptance-criteria-checker
description: Validar se critérios de aceitação são claros, testáveis e completos.
category: discovery
appliesTo: [Java, Node.js, Python]
version: 1.0.0
---

# Objetivo

Validar se os critérios de aceitação (AC) de histórias de usuário são claros, testáveis e completos, assegurando que QA consiga derivar casos de teste diretamente dos ACs e que a definição de "pronto" seja inequívoca.

# Quando usar

- Ao revisar histórias antes de iniciar desenvolvimento (refinamento)
- Ao validar se uma história está pronta para entrar em sprint (Definition of Ready)
- Ao identificar ambiguidade ou incompletude em critérios existentes
- Ao receber push back de QA sobre critérios não testáveis
- Ao revisar histórias que retornaram do teste por falha de entendimento

# Instruções

1. Leia cada critério de aceitação e valide que segue formato **Dado/Quando/Então** (Given/When/Then) ou equivalente estruturado
2. Verifique **testabilidade**: um QA consegue escrever um caso de teste automatizado a partir deste AC? Se não, é vago demais
3. Confirme que cada AC é **objetivo e mensurável** — sem termos subjetivos ("rápido", "bonito", "fácil")
4. Valide cobertura de **cenários positivos** (happy path) e **negativos** (erros, validações, limites)
5. Verifique tratamento de **edge cases**: valores nulos, listas vazias, limites de tamanho, caracteres especiais
6. Confirme que **erros e exceções** estão cobertos: o que acontece quando falha? Qual mensagem?
7. Valide consistência com critérios **INVEST** para a história: Independent, Negotiable, Valuable, Estimable, Small, Testable
8. Verifique se ACs cobrem requisitos **não-funcionais** relevantes (performance, segurança) quando aplicável
9. Confirme que não há **ACs duplicados** ou contraditórios entre si
10. Se ACs estão incompletos, proponha ACs adicionais e sinalize para o PO

# Checklist de verificação

- [ ] Cada AC segue formato estruturado (Dado/Quando/Então)
- [ ] ACs são testáveis — QA pode derivar caso de teste
- [ ] Sem termos subjetivos ou ambíguos
- [ ] Cenário positivo (happy path) coberto
- [ ] Cenários negativos e de erro cobertos
- [ ] Edge cases considerados (nulo, vazio, limites)
- [ ] Mensagens de erro especificadas
- [ ] NFRs relevantes incluídos (se aplicável)
- [ ] Sem ACs duplicados ou contraditórios
- [ ] História atende INVEST

# Exemplos

## Bom: AC claro, testável e com cenário negativo
```
Dado que o usuário está autenticado e possui role ADMIN
Quando solicita exclusão de um pedido com status PENDENTE
Então o pedido é marcado como CANCELADO
E o usuário recebe confirmação com código 200

Dado que o usuário está autenticado e possui role VIEWER
Quando solicita exclusão de um pedido
Então recebe erro 403 com mensagem "Permissão insuficiente"
```

## Ruim: AC vago e não testável
```
- O sistema deve ser rápido
- A exclusão deve funcionar corretamente
- A experiência deve ser boa para o usuário
```

# Escalation

- História sem nenhum AC definido → devolver ao PO, não iniciar desenvolvimento
- ACs contraditórios com regra de negócio existente → escalar para PO e analista
- ACs envolvem dados sensíveis sem mencion de controles → escalar para security champion

# Referências

- `.github/skills/acceptance-criteria-checker/checklist.md`
- `.github/instructions/quality-gates.md`
- `.github/instructions/testing-strategy.md`
