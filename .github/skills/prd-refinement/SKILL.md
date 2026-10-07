---
name: prd-refinement
description: Transformar demandas vagas em requisitos claros e priorizáveis.
category: discovery
appliesTo: [Java, Node.js, Python, SQL, PLSQL, Oracle]
version: 1.1.0
---

# Objetivo

Transformar demandas vagas, incompletas ou ambíguas em requisitos claros, priorizáveis e implementáveis, garantindo que o time de desenvolvimento tenha todas as informações necessárias para estimar e executar com confiança.

# Quando usar

- Ao receber demanda sem objetivo claro ou escopo definido
- Ao identificar ambiguidade em requisitos durante refinamento
- Ao transformar email/conversa em história estruturada
- Ao receber demanda de stakeholder não-técnico que precisa ser traduzida
- Ao preparar PRD (Product Requirements Document) para nova funcionalidade

## Específico para PL/SQL (bankworks-core)

- Ao refinar um card `BAN-XXXX` antes do planejamento em `fiserv-plan`
- Ao traduzir demanda de bandeira/adquirente (Visa, Master, ELO) ou circular regulatória em requisitos de processamento
- Ao especificar mudança em processo SOA, layout EDI ou rotina batch agendada
- Ao definir regra de cálculo (taxas, tarifas, liquidação, estorno) que será implementada em package PL/SQL
- Ao demandar migração/backfill de dados ou alteração de modelo com impacto em processos existentes

# Instruções

1. Identifique se a demanda é **vaga demais para prosseguir** — se não tem objetivo, público ou critério de sucesso, não é implementável
2. Estruture o PRD com as seções obrigatórias:
   - **Objetivo**: o que resolver e por quê (métrica de sucesso)
   - **Escopo**: o que está incluído nesta entrega
   - **Fora de escopo**: o que explicitamente NÃO está incluído
   - **Regras de negócio**: lógica que governa o comportamento
   - **Critérios de aceitação**: condições testáveis para "pronto"
   - **NFRs**: requisitos não-funcionais (performance, segurança)
   - **Riscos e dependências**: o que pode bloquear ou atrasar
3. Para cada regra de negócio, pergunte: "E se...?" para descobrir edge cases
4. Valide que o objetivo é mensurável ("reduzir tempo de X em Y%" vs "melhorar")
5. Confirme que escopo é realizável em 1-2 sprints — se não, sugira split
6. Liste **dúvidas abertas** explicitamente e atribua responsável por resolução
7. Valide com PO/stakeholder antes de considerar o PRD aprovado
8. Referencie templates disponíveis para padronização
9. Em demandas PL/SQL, complemente o PRD com:
   - **Sistemas/módulos impactados** (ex.: BW3, processo SOA 001438, EDI) e **bandeiras/adquirentes afetados**
   - **Vigência e retroatividade**: a regra vale a partir de qual data? Registros anteriores precisam de reprocessamento/backfill?
   - **Volume esperado** por execução e **janela de processamento** (batch diário, online, agendado)
   - **Origem e destino dos dados**: tabelas, arquivos de entrada/saída, layout e máscara de arquivo
   - **Comportamento em reprocessamento**: a rotina deve ser idempotente? O que acontece em execução parcial?
   - **Configuração parametrizável**: valores devem ir para `sys_configuration`/tabela de parâmetros ou podem ser fixos?

# Checklist de verificação

- [ ] Objetivo claro e mensurável definido
- [ ] Escopo e fora-de-escopo explícitos
- [ ] Regras de negócio documentadas
- [ ] Critérios de aceitação testáveis
- [ ] NFRs identificados (performance, segurança, observabilidade)
- [ ] Riscos e dependências listados
- [ ] Dúvidas abertas registradas com responsável
- [ ] Edge cases considerados ("E se...?")
- [ ] Escopo cabe em 1-2 sprints
- [ ] Validado com PO/stakeholder
- [ ] (PL/SQL) Sistemas/módulos e bandeiras/adquirentes impactados identificados
- [ ] (PL/SQL) Vigência definida e necessidade de retroatividade/backfill respondida
- [ ] (PL/SQL) Volume e janela de processamento estimados
- [ ] (PL/SQL) Comportamento em reprocessamento e execução parcial definido
- [ ] (PL/SQL) Parâmetros configuráveis vs. valores fixos decididos

# Exemplos

## Bom: PRD estruturado com escopo claro
```markdown
## PRD: Implementar limite diário de transferência PIX

### Objetivo
Reduzir fraudes em transferências PIX limitando o valor diário por usuário.
Métrica de sucesso: redução de 30% em chargebacks PIX em 90 dias.

### Escopo
- Configurar limite diário por tipo de conta (PF: R$ 5.000, PJ: R$ 50.000)
- Permitir ajuste de limite pelo usuário (com confirmação via biometria)
- Bloquear transferência que exceda limite com mensagem clara

### Fora de escopo
- Limite por transação individual
- Limite noturno diferenciado (fase 2)

### Riscos
- Integração com motor de limites depende do time Core Banking
```

## Bom: PRD PL/SQL com vigência, volume e reprocessamento
```markdown
## PRD: [BAN-11132] Estorno parcial de transações Visa

### Objetivo
Permitir estorno parcial de transações Visa para atender à circular da bandeira.
Métrica de sucesso: 100% dos estornos parciais processados sem intervenção manual.

### Sistemas impactados
BW3, processo SOA 001438, EDI de retorno. Bandeiras: Visa (fase 1), Master (fase 2).

### Escopo
- Aceitar valor de estorno menor que o valor original da transação
- Registrar valor residual e atualizar saldo disponível do portador
- Gerar registro de retorno EDI com o valor efetivamente estornado

### Fora de escopo
- Estorno parcial Master e ELO (fase 2)
- Estorno de transações parceladas

### Regras de negócio
- RN1: soma dos estornos parciais não pode exceder o valor original
- RN2: estorno só é permitido até D+120 da data da transação
- RN3: transação já liquidada gera estorno na próxima janela de liquidação

### Vigência e retroatividade
Vigente a partir de 01/09/2026. Sem backfill — transações anteriores seguem a regra atual.

### Volume e janela
~2M transações/dia em `INT_TRANSACTION`; estornos parciais estimados em ~0,5%.
Janela batch: 02h–04h.

### Reprocessamento
Rotina deve ser idempotente por `id_transacao + sequencial_estorno`.
Execução parcial deve permitir retomada sem duplicar registros.

### Configuração
Prazo de D+120 parametrizável em `sys_configuration`.

### Critérios de aceitação
- CA1: estorno de valor menor que o original é aceito e reflete no saldo
- CA2: estorno que excede o saldo residual é rejeitado com código específico
- CA3: reexecução do batch não duplica estornos já processados

### Riscos e dependências
- Alteração de layout EDI depende de homologação com a bandeira
- Novo índice em `INT_TRANSACTION` requer janela de manutenção (validar com DBA)
```

## Ruim: demanda vaga sem estrutura
```
Precisamos melhorar a segurança do PIX. Façam algo com limites.
```

# Escalation

- Demanda sem objetivo claro após 2 tentativas de refinamento → devolver ao stakeholder
- Regras de negócio contraditórias → escalar para PO e analista de negócio
- Escopo muito grande para 1 sprint → aplicar story-splitting skill
- Demanda exige migração/backfill de grande volume ou mudança de modelo de dados → envolver DBA (agente `fiserv-dba`) ainda no refinamento
- Regra dependente de especificação de bandeira/adquirente não disponível → registrar como dúvida aberta bloqueante

# Referências

- `.github/skills/prd-refinement/examples.md`
- `.github/skills/prd-refinement/templates/prd-template.md`
- `.github/instructions/documentation-standards.md`
- `.github/instructions/plsql.instructions.md`
- `.github/skills/plsql-plan-standards/SKILL.md`
- `.github/skills/story-splitting/SKILL.md`