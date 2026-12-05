# Branching and PR Policy

## Convenção de nomes de branch

| Tipo | Padrão | Exemplo |
|------|--------|---------|
| Feature | `feature/JIRA-123-descricao-curta` | `feature/PAY-456-checkout-pix` |
| Bug fix | `bugfix/JIRA-123-descricao-curta` | `bugfix/PAY-789-fix-timeout-payment` |
| Hotfix | `hotfix/JIRA-123-descricao-curta` | `hotfix/PAY-999-fix-prod-null-pointer` |
| Release | `release/vX.Y.Z` | `release/v2.1.0` |
| Chore | `chore/descricao-curta` | `chore/update-spring-boot-3.2` |

- Sempre incluir ticket ID quando existir
- Descrição em kebab-case, máximo 50 caracteres
- Branch base: `main` (ou `develop` quando o projeto usar GitFlow)

## Regras de pull request

### Toda mudança relevante via pull request

- Nenhum commit direto em `main` — branch protegida
- Squash merge como padrão (histórico limpo)
- Branch deletada automaticamente após merge

### PR description obrigatória

Toda PR deve seguir o template abaixo:

```markdown
## O que mudou
[Descrição clara do que foi alterado e por quê]

## Tipo de mudança
- [ ] Feature
- [ ] Bug fix
- [ ] Hotfix
- [ ] Refactoring
- [ ] Infra/CI
- [ ] Documentação

## Risco
[Baixo / Médio / Alto — justificativa]

## Mudança crítica?
[Sim/Não — se sim, por qual critério: PCI, auth, infra, >500 linhas, >3 serviços, core banking]

## Evidência de testes
- [ ] Testes unitários adicionados/atualizados
- [ ] Testes de integração adicionados/atualizados
- [ ] Cobertura ≥ 90% confirmada
- [ ] Testes executados com sucesso no pipeline

## Checklist
- [ ] Code review solicitado
- [ ] Sem secrets no código
- [ ] Fortify sem findings C/H/M
- [ ] OpenAPI atualizada (se API REST)
- [ ] README atualizado (se necessário)
- [ ] Changelog atualizado (se release)
```

- Enforcement: Hook `pr-description-check.sh` valida preenchimento mínimo

### Revisão obrigatória

| Tipo de mudança | Aprovações necessárias | SLA |
|-----------------|----------------------|-----|
| Normal | ≥ 1 reviewer | 4 horas |
| Crítica | ≥ 2 reviewers (incluindo owner do domínio) | 4 horas |
| Hotfix | ≥ 1 reviewer | 1 hora |

- Referência de "mudança crítica": ver `.github/instructions/quality-gates.md` seção "Definição de mudança crítica"
- Reviewer deve seguir `.github/instructions/code-review-standards.md`

### Quality gates para merge

O merge só é permitido quando todos os gates abaixo passam:

| Gate | Condição | Enforcement |
|------|----------|-------------|
| Pipeline CI | Verde (build + lint + test) | GitLab CI — automático |
| Cobertura | ≥ 90% | `coverage-gate.sh` + SonarQube |
| Fortify | 0 findings C/H/M | `fortify-gate.sh` |
| SonarQube | Quality gate "passed" | SonarQube — automático |
| Review | Aprovações mínimas | GitLab merge rules |
| PR description | Template preenchido | `pr-description-check.sh` |
| Secrets | Nenhum secret detectado | `validate-no-secrets.sh` |

### Conflitos

- Rebase sobre `main` antes de merge — não usar merge commits
- Resolver conflitos localmente, nunca via interface web para mudanças complexas

## Referências

- `.github/instructions/quality-gates.md` — metas numéricas e definição de mudança crítica
- `.github/instructions/code-review-standards.md` — padrão de code review
- `.github/instructions/guardrails.md` — GR-QUA-04 (code review obrigatório)
- `ci-hooks/pr-description-check.sh` — validação de PR description
