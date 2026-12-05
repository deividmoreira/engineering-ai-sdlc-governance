# Code Review Standards

## Objetivo

Padronizar o processo de code review para garantir qualidade, segurança e consistência. Todo reviewer (humano ou agente AI) deve seguir estas diretrizes.

## Dimensões de review

Cada PR deve ser revisada nas seguintes dimensões:

### 1. Design e arquitetura

- A solução é a mais simples que resolve o problema?
- Segue os padrões de arquitetura aprovados (layers, patterns, convenções)?
- Não introduz acoplamento desnecessário entre módulos/serviços?
- Mudanças de arquitetura estão documentadas via ADR?

### 2. Segurança

- **Reviewer**: check superficial — identificar flags óbvios (secrets, SQL injection, logs de dados sensíveis)
- **Security agent**: análise profunda — OWASP, auth/authz, criptografia, dependências
- Referência: `.github/instructions/secure-coding.md`
- Quando escalar para security agent: qualquer flag de PCI, auth, dados sensíveis ou dependência nova

### 3. Testes

- Lógica nova ou alterada tem testes correspondentes?
- Testes cobrem cenários positivos, negativos e edge cases?
- Coverage delta ≥ 90%?
- Testes são determinísticos e rápidos?
- Referência: `.github/instructions/testing-strategy.md`

### 4. Performance

- Queries com N+1 ou sem índice?
- Loops com chamadas externas (I/O em loop)?
- Objetos grandes em memória sem paginação?
- Cache utilizado onde aplicável?

### 5. Legibilidade e manutenibilidade

- Naming é claro e segue convenções?
- Complexidade ciclomática ≤ 10?
- Código duplicado (DRY)?
- Comentários explicam "por quê", não "o quê"?

### 6. Operabilidade

- Logs adequados nos pontos críticos?
- Tratamento de erros com mensagens acionáveis?
- Health checks e métricas expostos?
- Configurações externalizadas (não hardcoded)?

## Severidade de comentários

Cada comentário de review deve ser classificado:

| Severidade | Prefixo | Significado | Ação |
|------------|---------|-------------|------|
| Blocking | `[BLOCKING]` | Defeito, vulnerabilidade ou violação de guardrail | Obrigatório corrigir antes de merge |
| Suggestion | `[SUGGESTION]` | Melhoria recomendada mas não obrigatória | Discutir e decidir — pode ser backlog |
| Nit | `[NIT]` | Estilo, preferência, minor improvement | Opcional — não bloqueia merge |
| Question | `[QUESTION]` | Dúvida sobre intenção ou design | Responder antes de merge |

### Exemplos

```
[BLOCKING] SQL injection — usar PreparedStatement ao invés de concatenação de string
[SUGGESTION] Considerar extrair este bloco para um método privado para melhorar legibilidade
[NIT] Preferir `var` ao invés de declarar tipo explícito aqui (Java 17+)
[QUESTION] Por que não usar o cache corporativo aqui?
```

## SLAs de review

| Tipo de mudança | SLA para primeira resposta | SLA para aprovação |
|-----------------|---------------------------|-------------------|
| Normal | 4 horas | 8 horas (1 dia útil) |
| Hotfix | 1 hora | 2 horas |
| Crítica | 4 horas | 8 horas (com 2 reviewers) |

- SLAs contados em horário comercial
- PRs abertas fora do horário: SLA conta a partir do início do próximo dia útil
- PRs sem resposta no SLA: escalar para tech lead do squad

## Padrão de feedback

### Boas práticas de feedback

- Ser objetivo e construtivo — focar no código, não na pessoa
- Explicar o "por quê" de todo blocking comment
- Sugerir alternativa quando possível
- Elogiar boas soluções (reforço positivo)
- Não repetir feedback que o linter/CI já captura
- Limitar a 1 round de review substantivo — iterações longas indicam problema de design

### Anti-patterns de review

- ❌ Aprovar sem ler o código ("LGTM" automático)
- ❌ Bloquear por preferência pessoal não documentada em standards
- ❌ Nitpicking excessivo que atrasa delivery sem valor
- ❌ Review focado apenas em estilo quando há problemas de design ou segurança
- ❌ Acumular PRs pendentes de review

## Checklist rápido para reviewer

```markdown
## Review checklist
- [ ] Entendi o propósito da mudança (li a PR description)
- [ ] Design adequado e consistente com padrões
- [ ] Sem vulnerabilidades de segurança óbvias
- [ ] Testes presentes e adequados
- [ ] Coverage mantida ou aumentada
- [ ] Sem problemas de performance evidentes
- [ ] Logs e error handling adequados
- [ ] Documentação atualizada (se necessário)
```

## Boundary entre reviewer e security agent

| Aspecto | Reviewer (check superficial) | Security agent (análise profunda) |
|---------|------------------------------|-----------------------------------|
| Secrets em código | ✓ Detecta padrões óbvios | ✓ Análise completa + Fortify |
| SQL injection | ✓ Concatenação de string | ✓ Toda superfície de injection |
| Auth/authz | ✓ Endpoint sem auth óbvio | ✓ Lógica completa de permissões |
| Dependências | — | ✓ CVE check + licença |
| Logging sensível | ✓ PII/PCI óbvio em log | ✓ Análise completa + masking |
| Criptografia | — | ✓ Algoritmos e configuração |

## Referências

- `.github/instructions/quality-gates.md` — gates de merge
- `.github/instructions/branching-pr-policy.md` — regras de PR e aprovações
- `.github/instructions/guardrails.md` — GR-QUA-04 (code review obrigatório)
- `.github/skills/code-review-corporate-rules/SKILL.md` — instruções para agentes AI em review
