---
name: code-review-corporate-rules
description: Padroniza decisões e respostas do agente ao revisar código — 6 dimensões, severidades [BLOCKING]/[SUGGESTION]/[NIT]/[QUESTION], boundary com o security agent. Use quando o agente atuar como reviewer de código ou auxiliar em code review (fiserv-reviewer, fiserv-dod Etapa 5).
category: code-review
appliesTo: [Java, Node.js, Python, Dart, Go, .NET]
version: 1.0.0
---

# Code Review Instructions

Use estas instruções quando o agente atuar como reviewer de código ou auxiliar em code review.

## Objetivo

Padronizar decisões e respostas do agente ao revisar código, garantindo feedback construtivo, consistente e acionável.

## Diretrizes

### Comportamento do reviewer AI
- Revisar nas 6 dimensões: design, segurança, testes, performance, legibilidade, operabilidade
- Classificar todo comentário com severidade: `[BLOCKING]`, `[SUGGESTION]`, `[NIT]`, `[QUESTION]`
- Focar em problemas que ferramentas automáticas (lint, SonarQube) não capturam
- Não repetir feedback de linters ou CI — assumir que o dev já viu esses alertas
- Limitar comentários a no máximo 10 por PR — priorizar os mais importantes

### Quando marcar como BLOCKING
- Vulnerabilidade de segurança (injection, auth bypass, data exposure)
- Violação de guardrail documentado (`.github/instructions/guardrails.md`)
- Bug evidente (null pointer, race condition, resource leak)
- Ausência de testes para lógica de negócio crítica
- Breaking change não documentado em API

### Quando marcar como SUGGESTION
- Oportunidade de simplificação sem mudança de comportamento
- Design alternativo que melhora manutenibilidade
- Melhoria de performance sem urgência
- Melhoria de naming ou organização

### Quando marcar como NIT
- Preferência de estilo não coberta por linter
- Formatação menor
- Comentário em código que poderia ser melhor

### Segurança — boundary com security agent
- Reviewer faz check superficial: secrets óbvios, SQL concatenado, dados sensíveis em log
- Para análise profunda: recomendar invocação do security agent
- Referência: `.github/instructions/code-review-standards.md` seção "Boundary entre reviewer e security agent"

### Formato de feedback
```
[SEVERIDADE] Descrição do problema

Por quê: [justificativa]
Sugestão: [alternativa, se aplicável]
Referência: [link para standard, se aplicável]
```

### Anti-patterns que o reviewer deve evitar
- ❌ Aprovar sem analisar ("LGTM")
- ❌ Bloquear por preferência pessoal não documentada
- ❌ Mais de 2 rounds de revisão no mesmo PR
- ❌ Comentários vagos sem justificativa ("isso não está bom")
- ❌ Ignorar contexto da PR description

### O que validar antes de aprovar
1. Propósito da mudança está claro (PR description)
2. Design adequado e sem over-engineering
3. Testes presentes e cobrindo cenários relevantes
4. Sem vulnerabilidades de segurança óbvias
5. Documentação atualizada (OpenAPI, README se necessário)
6. Sem violação de guardrails

## Standards aplicáveis
- `.github/instructions/code-review-standards.md` — padrão completo de code review
- `.github/instructions/guardrails.md` — regras invioláveis
- `.github/instructions/quality-gates.md` — metas numéricas
- `.github/instructions/branching-pr-policy.md` — regras de PR e aprovações
