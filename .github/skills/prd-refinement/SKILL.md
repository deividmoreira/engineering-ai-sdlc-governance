---
name: prd-refinement
description: Transformar demandas vagas em requisitos claros e priorizáveis.
category: discovery
appliesTo: [Java, Node.js, Python]
version: 1.0.0
---

# Objetivo

Transformar demandas vagas, incompletas ou ambíguas em requisitos claros, priorizáveis e implementáveis, garantindo que o time de desenvolvimento tenha todas as informações necessárias para estimar e executar com confiança.

# Quando usar

- Ao receber demanda sem objetivo claro ou escopo definido
- Ao identificar ambiguidade em requisitos durante refinamento
- Ao transformar email/conversa em história estruturada
- Ao receber demanda de stakeholder não-técnico que precisa ser traduzida
- Ao preparar PRD (Product Requirements Document) para nova funcionalidade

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

## Ruim: demanda vaga sem estrutura
```
Precisamos melhorar a segurança do PIX. Façam algo com limites.
```

# Escalation

- Demanda sem objetivo claro após 2 tentativas de refinamento → devolver ao stakeholder
- Regras de negócio contraditórias → escalar para PO e analista de negócio
- Escopo muito grande para 1 sprint → aplicar story-splitting skill

# Referências

- `.github/skills/prd-refinement/examples.md`
- `.github/skills/prd-refinement/templates/prd-template.md`
- `.github/instructions/documentation-standards.md`
