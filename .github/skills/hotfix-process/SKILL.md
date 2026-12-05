---
name: hotfix-process
description: Orienta o processo de hotfix de ponta a ponta — desde diagnóstico rápido até deploy emergencial e postmortem, respeitando guardrails de qualidade mesmo em situação de urgência
version: 1.0.0
appliesTo:
  - Multi-stack
  - Release
  - Operations
---

# Skill: Hotfix Process

## Quando aplicar esta skill

Use esta skill quando um bug crítico ou P1 é detectado em produção e precisa de correção emergencial. Esta skill garante que a velocidade não sacrifique qualidade e segurança. Referência: `.github/instructions/guardrails.md` GR-QUA-04.

---

## Instrução 1 — Diagnóstico rápido antes do código

```
Para o incidente [descrição do bug em produção]:

ANTES de codar qualquer correção:

1. Confirmar impacto real:
   - Quantos usuários afetados?
   - Funcionalidade crítica para negócio? (pagamento, auth, etc.)
   - Workaround disponível para usuários?
   - SLO sendo violado? Verificar error budget restante.

2. Identificar causa raiz (máximo 15 min):
   - Qual deploy introduziu o bug? (git log, pipeline history)
   - Reproduzir localmente em < 5 min?
   - Stack trace / logs disponíveis?

3. Decisão: hotfix vs rollback?
   - Se deploy recente (< 2h): PREFIRA rollback
   - Se rollback impossível (migração de dados): hotfix necessário
   - Se causa desconhecida: rollback primeiro, investigar depois
```

**Regra de ouro**: Rollback é sempre mais rápido e seguro que hotfix.

---

## Instrução 2 — Processo de hotfix (quando rollback não é opção)

### Criação da branch

```sh
# Branch a partir do último tag de produção — NUNCA de main desatualizado
git fetch --tags
LAST_PROD_TAG=$(git tag --sort=-v:refname | grep -E '^v[0-9]' | head -1)
git checkout -b hotfix/[descricao-curta] $LAST_PROD_TAG

# Exemplo
git checkout -b hotfix/fix-payment-null-check v2.4.1
```

### Convenções do hotfix

| Item | Regra |
|------|-------|
| Branch | `hotfix/[descricao-slug]` (a partir do último tag de produção) |
| Commit | `fix: [descrição clara do bug corrigido]` |
| Scope mínimo | Corrigir APENAS o bug — sem refatoração, sem features |
| Tests | Obrigatório — pelo menos 1 teste que falha antes e passa depois |
| PR title | `[HOTFIX] [descrição] — impacto: [P1/P2]` |

---

## Instrução 3 — Checklist de qualidade do hotfix

Mesmo em situação de urgência, este checklist DEVE ser seguido:

```
[ ] Correção isolada — toca apenas o que é necessário
[ ] Teste que reproduz o bug ANTES da correção (TDD do hotfix)
[ ] Teste que valida a correção DEPOIS
[ ] Sem regressões óbvias (rodar suite de testes críticos)
[ ] Nenhum secret hardcoded (GR-SEC-01)
[ ] Sem dados sensíveis em logs (GR-SEC-03)
[ ] Code review por pelo menos 1 pessoa — mesmo que rápido (GR-QUA-04)
[ ] PR description explica: causa raiz, solução, como testar
[ ] Rollback plan documentado se hotfix falhar
```

**GR-QUA-04 aplica-se a hotfixes**: review é obrigatório, SLA é 1h — não pular review.

---

## Instrução 4 — Template de PR de hotfix

```markdown
## [HOTFIX] [Título do bug corrigido]

### Impacto
- **Severidade**: P1 | P2
- **Usuários afetados**: [estimativa]
- **Funcionalidade impactada**: [nome]
- **SLO**: [violado/em risco/estável]

### Causa raiz
[Explicação clara da causa raiz em 2-3 linhas]

### Solução aplicada
[O que foi modificado e por quê essa abordagem resolveu o problema]

### Como reprozduzir (antes do fix)
1. [passo a passo]

### Como validar (após o fix)
1. [passo a passo]

### Testes adicionados
- [ ] `[NomeDoTeste]` — testa [o que]

### Rollback plan
Se este hotfix introduzir novo problema:
1. [passo de rollback]
2. [alternativa]

### Checklist
- [ ] Correção mínima e isolada
- [ ] Teste adicionado que falha antes / passa depois
- [ ] Code review realizado
- [ ] Pipeline CI passou
- [ ] Deploy testado em staging (se disponível)
```

---

## Instrução 5 — Deploy e pós-hotfix

### Sequência de deploy

```sh
# 1. Após merge, criar tag de hotfix
git tag v2.4.2-hotfix.1
git push origin v2.4.2-hotfix.1

# 2. Monitorar deploy por 30 minutos
# Acompanhar: taxa de erro, latência p99, logs

# 3. Merge back para main IMEDIATAMENTE após confirmar fix estável
git checkout main
git merge hotfix/fix-payment-null-check
git push origin main

# 4. Merge back para develop (se existir)
git checkout develop
git merge main
```

### Monitoramento pós-hotfix (30 minutos obrigatórios)

```sh
# Checar taxa de erro
# [URL do dashboard de observabilidade]

# Checar health check
curl -f https://[host]/actuator/health

# Checar métricas da funcionalidade afetada
# [queries específicas do problema]
```

---

## Instrução 6 — Postmortem obrigatório

Todo P1 exige postmortem em até 48h após resolução. Usar skill `postmortem-generator`.

Perguntas básicas para o postmortem de hotfix:

```
1. Timeline (detectado → diagnosticado → corrigido → recuperado)
2. Por que o bug chegou a produção? (falta de teste? caso de borda não coberto?)
3. Rollback foi considerado? Por que hotfix foi escolhido?
4. O que o acelerou? O que atrasou?
5. Como prevenir recorrência? (teste adicionado ao regression suite? gate novo?)
6. Ações de follow-up com owners e prazo
```

---

## Anti-padrões de hotfix

| Anti-padrão | Por que não fazer | Alternativa |
|-------------|------------------|-------------|
| Codar sem reproduzir o bug | Pode corrigir coisa errada | Reproduzir primeiro, sempre |
| Incluir refatorações aproveitando o hotfix | Amplia blast radius | Separar em PR de follow-up |
| Pular code review por urgência | Hotfix pode introduzir regressão | Review de 15-30min é suficiente |
| Não fazer merge-back para main/develop | Próximo deploy reverte o hotfix | Merge-back obrigatório |
| Não criar postmortem | Bug similar pode recorrer | Postmortem em 48h |
| Feature flag sem data de remoção | Flag debt acumula | Criar issue de remoção ao criar a flag |

---

## Referências

- `.github/instructions/guardrails.md` — GR-QUA-04 (code review obrigatório mesmo em hotfixes)
- `.github/instructions/branching-pr-policy.md` — políticas de branch
- `.github/skills/rollback-checklist/` — quando priorizar rollback
- `.github/skills/postmortem-generator/` — postmortem após hotfix
- `.github/instructions/slo-governance.md` — Error Budget Policy com hotfixes
