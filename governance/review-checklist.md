# Review Checklist

## Objetivo

Checklist padronizado para revisão de skills, agents, instructions e hooks antes de aprovação. Cada item é avaliado com score de 0 a 5. Score ≥ 3.5 médio para aprovação.

---

## Checklist de revisão

### 1. Clareza e objetivo (peso: 20%)

| # | Critério | Score (0-5) |
|---|----------|-------------|
| 1.1 | O objetivo do asset está claro e em uma frase? | |
| 1.2 | O momento de uso no SDLC está explícito? | |
| 1.3 | O público-alvo está definido (dev, reviewer, security)? | |
| 1.4 | Non-goals e limitações estão documentados? | |

### 2. Qualidade das instruções (peso: 25%)

| # | Critério | Score (0-5) |
|---|----------|-------------|
| 2.1 | As instruções são acionáveis e não ambíguas? | |
| 2.2 | O asset segue padrão AAA ou step-by-step? | |
| 2.3 | Há exemplos de bom e mau uso? | |
| 2.4 | A linguagem evita comandos perigosos ou não auditáveis? | |
| 2.5 | Critérios de escalação estão definidos? | |

### 3. Aderência a padrões (peso: 20%)

| # | Critério | Score (0-5) |
|---|----------|-------------|
| 3.1 | Referencia standards corporativos (quality-gates, guardrails)? | |
| 3.2 | Incentiva apenas padrões aprovados? | |
| 3.3 | Há checklist verificável (sim/não)? | |
| 3.4 | Referencia instructions ou standards relevantes? | |

### 4. Segurança e compliance (peso: 20%)

| # | Critério | Score (0-5) |
|---|----------|-------------|
| 4.1 | Não expõe secrets em prompts ou exemplos? | |
| 4.2 | Não registra dados sensíveis em logs? | |
| 4.3 | Não instrui bypass de controles de segurança? | |
| 4.4 | Preserva rastreabilidade de decisões críticas? | |
| 4.5 | Revisão de DevSecOps necessária? (se sim, obtida?) | |

### 5. Manutenibilidade (peso: 15%)

| # | Critério | Score (0-5) |
|---|----------|-------------|
| 5.1 | Owner está definido no frontmatter? | |
| 5.2 | Versão e data de última atualização presentes? | |
| 5.3 | Referências cruzadas com outros assets estão corretas? | |
| 5.4 | O asset está no diretório correto (fase SDLC)? | |

---

## Classificação

| Score médio | Resultado | Ação |
|-------------|-----------|------|
| ≥ 4.0 | **Aprovado** | Publicar |
| 3.5 – 3.9 | **Aprovado com ressalvas** | Publicar + criar issues para itens < 3 |
| 3.0 – 3.4 | **Revisão necessária** | Devolver para autor com feedback |
| < 3.0 | **Rejeitado** | Reescrever. Necessário nova submissão |

## SLAs

| Ação | SLA |
|------|-----|
| Primeira resposta do revisor | ≤ 2 dias úteis |
| Revisão completa | ≤ 5 dias úteis |
| Re-review após correções | ≤ 2 dias úteis |
| Aprovação DevSecOps (quando aplicável) | ≤ 3 dias úteis |

## Quem revisa

| Tipo de asset | Revisores |
|---------------|-----------|
| Skill (build, test, discovery) | Engineering Enablement + 1 dev senior |
| Skill (security) | Engineering Enablement + DevSecOps |
| Agent | Engineering Enablement + Architecture |
| Hook | Platform Engineering + Engineering Enablement |
| Instruction | Engineering Enablement |
| Standard | Architecture + Engineering Enablement |
