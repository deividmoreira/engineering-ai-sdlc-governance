---
name: acceptance-criteria-checker
description: Validar se critérios de aceitação são claros, testáveis e completos.
category: discovery
appliesTo: [Java, Node.js, Python, SQL, PLSQL, Oracle]
version: 1.1.0
---

# Objetivo

Validar se os critérios de aceitação (AC) de histórias de usuário são claros, testáveis e completos, assegurando que QA consiga derivar casos de teste diretamente dos ACs e que a definição de "pronto" seja inequívoca.

# Quando usar

- Ao revisar histórias antes de iniciar desenvolvimento (refinamento)
- Ao validar se uma história está pronta para entrar em sprint (Definition of Ready)
- Ao identificar ambiguidade ou incompletude em critérios existentes
- Ao receber push back de QA sobre critérios não testáveis
- Ao revisar histórias que retornaram do teste por falha de entendimento

## Específico para PL/SQL

- Ao validar critérios de mudanças em packages, processos SOA, layouts EDI ou scripts em `scripts/BAN-XXXX/`
- Ao revisar histórias que envolvem DDL, migração de dados ou backfill histórico
- Ao definir critérios para regras que variam por bandeira, adquirente ou instituição
- Quando o critério depende de estado de dados pré-existente no banco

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
11. Em histórias PL/SQL, valide adicionalmente que os ACs explicitam:
    - **Massa de dados de partida** (tabelas, chaves e estado inicial) para o cenário ser reproduzível
    - **Resultado verificável por consulta SQL** — tabela, coluna e valor esperado, não apenas "processou com sucesso"
    - **Escopo por bandeira/adquirente/instituição** quando a regra não é global
    - **Comportamento com dados históricos** já existentes (afeta, ignora ou exige backfill)
    - **Idempotência**: reexecução do script ou reprocessamento da transação não duplica nem corrompe dados
    - **Rollback**: o que precisa ser revertido e como validar que a reversão funcionou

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
- [ ] (PL/SQL) Massa de dados inicial descrita e reproduzível
- [ ] (PL/SQL) Resultado esperado verificável por consulta SQL
- [ ] (PL/SQL) Escopo por bandeira/adquirente/instituição explícito
- [ ] (PL/SQL) Comportamento com dados históricos definido (backfill ou não)
- [ ] (PL/SQL) Critério de rollback definido e validável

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

## Bom: AC PL/SQL com massa, verificação por SQL e idempotência
```
Dado uma transação Visa em INT_TRANSACTION com STATUS = 'A' e AMOUNT = 100,00
Quando o processo SOA 001438 recebe um estorno parcial de 30,00
Então INT_TRANSACTION.RESIDUAL_AMOUNT passa a 70,00
E é gravado 1 registro em INT_REVERSAL_LOG com REVERSAL_TYPE = 'P'
E a consulta de validação retorna exatamente 1 linha:
  SELECT COUNT(*) FROM INT_REVERSAL_LOG WHERE TRANSACTION_ID = :id

Dado que o mesmo estorno é reenviado com o mesmo TRANSACTION_ID
Quando o processo SOA 001438 é executado novamente
Então nenhum novo registro é criado em INT_REVERSAL_LOG
E RESIDUAL_AMOUNT permanece 70,00

Dado transações anteriores à data de deploy
Quando o script BAN-11132 é executado
Então os registros históricos permanecem inalterados (sem backfill nesta história)
```

## Ruim: AC vago e não testável
```
- O sistema deve ser rápido
- A exclusão deve funcionar corretamente
- A experiência deve ser boa para o usuário
```

## Ruim: AC PL/SQL sem massa nem verificação
```
- O script deve rodar sem erro
- A tabela deve ser atualizada corretamente
- O processo SOA deve tratar o estorno
```
> Não define estado inicial, não diz qual coluna muda nem como validar o resultado.

# Escalation

- História sem nenhum AC definido → devolver ao PO, não iniciar desenvolvimento
- ACs contraditórios com regra de negócio existente → escalar para PO e analista
- ACs envolvem dados sensíveis sem mencion de controles → escalar para security champion
- AC exige DDL ou migração sem estratégia de rollback definida → envolver DBA (agente `fiserv-dba`)
- AC depende de massa de produção não reproduzível em ambiente de teste → escalar para DBA e QA

# Referências

- `.github/skills/acceptance-criteria-checker/checklist.md`
- `.github/instructions/quality-gates.md`
- `.github/instructions/testing-strategy.md`
- `.github/instructions/plsql.instructions.md`
- `.github/skills/plsql-plan-standards/SKILL.md`
