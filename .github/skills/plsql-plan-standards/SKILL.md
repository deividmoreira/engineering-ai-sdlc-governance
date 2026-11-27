---
name: plsql-plan-standards
description: 'Template de saída de planejamento para projetos de stack PL/SQL do repositório bankworks-core (cards BAN-XXXX). Use quando o agente fiserv-plan estiver planejando tarefas Oracle/PL-SQL — processos SOA, EDI, bandeiras/adquirentes e scripts de migração em scripts/BAN-XXXX/. Complementa o Template do Plano padrão com o modelo específico PL/SQL. Triggers: planejar BAN, plano PL/SQL, plano Oracle, bankworks-core, card BAN.'
argument-hint: 'Montar um plano com base no card BAN-XXXX'
category: plan
appliesTo: [SQL, PLSQL, Oracle]
version: 1.0.0
---

# Template de Planejamento — PL/SQL (bankworks-core)

## Quando usar

- Ao planejar uma tarefa do repositório `bankworks-core` (cards `BAN-XXXX`)
- Quando o contexto envolver Oracle/PL-SQL, processos SOA, EDI, bandeiras/adquirentes ou scripts de migração (`scripts/BAN-XXXX/`)
- Como **complemento** ao Template do Plano padrão do agente `fiserv-plan` — não o substitui

> **Aplicável somente ao repositório `bankworks-core`.** Quando o planejamento for para uma tarefa do `bankworks-core` (cards `BAN-XXXX`), **além** do Template do Plano padrão, complemente a saída com o modelo abaixo, voltado ao contexto Oracle/PL-SQL, processos SOA, EDI, bandeiras/adquirentes e scripts de migração (`scripts/BAN-XXXX/`).

---

## Template de saída

```markdown
# [BAN-XXXX] - Título do card

> Ex.: BAN-1234 - Processamento de estornos parciais

**Breve descrição:** *2 a 3 linhas explicando o objetivo de negócio do card e o problema que resolve.*

**Metadados**

| Campo | Valor |
|---|---|
| Card | BAN-XXXX |
| Épico / Feature | *link ou código* |
| Autor da análise | *nome* |
| Data | *AAAA-MM-DD* |
| Framework | *v<versão>* |
| Sistemas/Módulos impactados | *ex.: BW3, processo SOA 001438, EDI* |
| Bandeiras/Adquirentes afetados | *ex.: Visa, Master, ELO* |

---

## 1. Requisitos de Negócio

| ID | Requisito | Descrição resumida | Prioridade |
|----|-----------|--------------------|------------|
| RN1 | *título curto* | *descrição em 1 linha* | Must/Should/Could |
| RN2 | ... | ... | ... |
| RNn | ... | ... | ... |

> **Premissas e restrições:** *liste suposições feitas e o que está fora de escopo (out of scope).*

---

## 2. Detalhamento Técnico por Requisito

### RN1 - [Título]

| ID | Requisito | Descrição resumida | Prioridade |
|----|-----------|--------------------|------------|
| RN1 | *título curto* | *descrição em 1 linha* | Must/Should/Could |

**Descrição de negócio**
*O que o negócio espera. Regra, cálculo, comportamento esperado, exceções.*

**Análise funcional**
*Como o processo funciona hoje (fluxo atual) e como deve funcionar (fluxo proposto). Inclua atores, gatilhos e critérios de decisão.*

**Detalhamento técnico — Pontos de alteração**

| # | Objeto / Arquivo | Tipo | Alteração | Observação |
|---|------------------|------|-----------|------------|
| 1 | *ex.: PKG_BW_ESTORNO.prc* | Package/Procedure/Tabela/View/Trigger/Config SOA | *o que muda* | *ex.: cuidado com VARCHAR2→NUMBER* |
| 2 | ... | ... | ... | ... |

**Impacto em dados / migração**
*DDL, DML de carga, backfill, `sys_configuration`, releases (HVE). Necessita script Liquibase?*

**Riscos e pontos de atenção**
*Concorrência/locks, performance, conversões implícitas, retrocompatibilidade, dependências entre bandeiras.*

**Critérios de aceite (testáveis)**
- [ ] *Dado ... Quando ... Então ...*
- [ ] ...

**Estratégia de teste**
*Cenários felizes + borda + negativos. Dados de massa necessários. Como validar em homologação.*

**Rollback**
*Como reverter a alteração com segurança.*

---

### RN2 - [Título]

| ID | Requisito | Descrição resumida | Prioridade |
|----|-----------|--------------------|------------|
| RN2 | *título curto* | *descrição em 1 linha* | Must/Should/Could |

*(repetir a estrutura acima)*

---

## 3. Visão Consolidada de Alterações

| Objeto | Requisitos relacionados | Tipo de mudança | Ordem de deploy |
|--------|-------------------------|-----------------|-----------------|
| *obj* | RN1, RN3 | DDL / PL/SQL / Config | 1 |

---

## 4. Dependências e Sequenciamento

- **Ordem de execução:** *scripts DDL → PL/SQL → DML/config → recompile.*
- **Dependências externas:** *outros cards, times, ambientes.*
- **Pré-requisitos:** *releases, parâmetros, feature flags.*

## 5. Plano de Implantação

- Scripts (caminho `scripts/BAN-XXXX/`)
- Necessita janela de manutenção? Sim/Não
- Recompilação de inválidos necessária? Sim/Não


## 6. Critérios de aceitação

| Ref | Summary | Acceptance test |
|---------------|-----------------|-----------------
| AC_0 | Recepção de transações de estorno parcial de venda (Purchase) crédito à vista. | *Dado ... Quando ... Então ...* |
| AC_0 | Recepção de transações de estorno parcial de venda (Purchase) Parcelado lojista. | *Dado ... Quando ... Então ...*|
| AC_n | ... | ... |


## 7. Rastreabilidade (Requisito → Alteração)

| Requisito | Objetos alterados | Teste que cobre |
|-----------|-------------------|-----------------|
| RN1       | BW_PTLF           | AC_0, AC_1      |
| RN2       | BW_PTLF           | AC_3, AC_4      |
| RNn       | BW_PTLF           | AC_n      |


## 8. Questões em Aberto

- [ ] *dúvida a confirmar com negócio/PO*
```

---

## Regras de estilo

- SEM blocos de código no plano — descreva mudanças e referencie arquivos/funções específicas
- SEM perguntas bloqueantes ao final — pergunte durante o fluxo via `#tool:vscode/askQuestions`
- O plano DEVE ser apresentado ao usuário após ser salvo
- Sempre termine exibindo os botões de handoff disponíveis com contexto de quando usá-los
