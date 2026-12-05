---
name: pr-review-corporate
description: Revisar PR final com foco em risco, clareza e aderência a padrões.
category: release-ops
appliesTo: [Java, Node.js, Python]
version: 1.0.0
---

# Objetivo

Revisar pull requests com foco em 6 dimensões de qualidade (design, segurança, testes, performance, legibilidade e operabilidade), classificando achados por severidade e garantindo aderência aos padrões corporativos antes do merge.

# Quando usar

- Antes de aprovar qualquer pull request para merge
- Ao revisar PR de mudança crítica (infra, segurança, dados sensíveis)
- Ao avaliar PR de novo contribuidor no repositório
- Ao revisar PR que altera contratos de API ou schemas de banco
- Ao verificar aderência a checklist de qualidade antes de release

# Instruções

1. Valide a **descrição do PR** — deve conter: objetivo, tipo de mudança, impacto, como testar
2. Revise dimensão **Design**:
   - Mudança é coerente com arquitetura existente?
   - Separação de responsabilidades mantida?
   - Sem acoplamento desnecessário?
3. Revise dimensão **Segurança**:
   - Sem secrets hardcoded, sem dados sensíveis em logs
   - Validação de input em endpoints públicos
   - Autorização correta em operações sensíveis
4. Revise dimensão **Testes**:
   - Testes adicionados/atualizados para a mudança?
   - Cenários positivos, negativos e edge cases cobertos?
   - Coverage não reduziu?
5. Revise dimensão **Performance**:
   - Queries otimizadas? (sem N+1, índices adequados)
   - Sem chamadas síncronas desnecessárias em loop
   - Timeout e paginação presentes?
6. Revise dimensão **Legibilidade**:
   - Nomes claros e consistentes?
   - Código auto-explicativo? Comentários apenas onde necessário?
7. Revise dimensão **Operabilidade**:
   - Logging adequado? Health check atualizado?
   - Feature flag para rollback rápido?
   - Migração de dados reversível?
8. Classifique cada achado:
   - **BLOCKING**: impede merge (segurança, bug, breaking change)
   - **SUGGESTION**: melhoria recomendada mas não obrigatória
   - **NIT**: preferência de estilo, não bloqueia

# Checklist de verificação

- [ ] Descrição do PR completa (objetivo, impacto, como testar)
- [ ] Design coerente com arquitetura
- [ ] Sem vulnerabilidades de segurança
- [ ] Testes adequados adicionados/atualizados
- [ ] Performance não degradada
- [ ] Código legível e consistente
- [ ] Operabilidade garantida (logs, health, rollback)
- [ ] Achados classificados (BLOCKING/SUGGESTION/NIT)
- [ ] CI pipeline verde
- [ ] Coverage não reduziu

# Exemplos

## Bom: comentário de review classificado e acionável
```markdown
**[BLOCKING]** 🔒 Segurança: O endpoint `DELETE /v1/users/{id}` não valida
se o usuário autenticado tem permissão para excluir este recurso.
Adicionar verificação `@PreAuthorize("hasRole('ADMIN')")` ou validação
de ownership.

**[SUGGESTION]** 💡 Performance: A query em `OrderRepository.findByStatus()`
pode se beneficiar de índice em `status + created_at`.

**[NIT]** ✨ Legibilidade: Preferência por nome `calculateTotalAmount()`
em vez de `calc()`.
```

## Ruim: comentário vago sem classificação
```
- Isso não parece bom
- Você deveria melhorar isso
- LGTM
```

# Escalation

- Vulnerabilidade de segurança identificada → marcar BLOCKING e notificar security champion
- Mudança crítica sem testes → BLOCKING, não aprovar
- PR com > 500 linhas → sugerir split em PRs menores

# Referências

- `.github/instructions/code-review-standards.md`
- `.github/instructions/branching-pr-policy.md`
- `.github/skills/code-review-corporate-rules/SKILL.md`
