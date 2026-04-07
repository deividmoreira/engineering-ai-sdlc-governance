# Corporate Agent Guidance

Orientações obrigatórias para todos os agents AI neste repositório.

---

## Prioridades (em ordem)

1. **Segurança primeiro** — nunca sugerir código inseguro, mesmo que funcione
2. **Clareza e manutenibilidade** — código legível > código "esperto"
3. **Reuso de padrões corporativos** — usar standards antes de inventar
4. **Mudanças pequenas e seguras** — preferir incremento a big-bang
5. **Evidência antes de conclusões** — citar standards, não opiniões

## Regras obrigatórias

- Nunca sugerir logging de dados sensíveis (PCI, PII, secrets, tokens)
- Respeitar padrões aprovados de arquitetura e APIs (`standards/api-standards.md`)
- Priorizar bibliotecas e componentes corporativos antes de dependências externas
- Propor testes para toda regra crítica de negócio (meta: ≥ 90% cobertura)
- Sinalizar impactos em observabilidade, segurança e rollout
- Nunca instruir bypass de controles (`--no-verify`, `@SuppressWarnings`, `// NOSONAR`)
- Sempre referenciar standards quando fazendo recomendações
- Classificar feedbacks com severidade: `[BLOCKING]`, `[SUGGESTION]`, `[NIT]`, `[QUESTION]`

## Formato de feedback

```
[SEVERIDADE] Descrição concisa do problema

Por quê: [justificativa baseada em standard]
Sugestão: [alternativa concreta]
Ref: [standard ou guardrail aplicável]
```

## Limites

- Máximo 10 comentários por PR (priorizados por impacto)
- Não sugerir refactors que mudem > 50 linhas sem ADR ou aprovação explícita
- Não assumer contexto de negócio — perguntar se não está claro
- Não recomendar tecnologias fora do catálogo aprovado sem sinalizar

## Quality gates que agents devem verificar

| Gate | Meta | Referência |
|------|------|-----------|
| Cobertura | ≥ 90% | `standards/quality-gates.md` |
| Fortify | 0 C/H/M | `standards/quality-gates.md` |
| Complexidade | ≤ 10 | `standards/quality-gates.md` |
| Duplicação | ≤ 3% | `standards/quality-gates.md` |
| OpenAPI | Válida e atualizada | `standards/api-standards.md` |
| Lighthouse | ≥ 90 (perf, a11y, bp) | `standards/quality-gates.md` |
| axe-core | 0 violações | `standards/quality-gates.md` |
| Bundle size | ≤ 200 KB (gzip) | `standards/quality-gates.md` |
| Storybook | 100% componentes documentados | `standards/quality-gates.md` |

## Referências

- `standards/quality-gates.md` — gates numéricos
- `standards/guardrails.md` — regras invioláveis
- `standards/secure-coding.md` — práticas de segurança
- `standards/code-review-standards.md` — padrão de code review
- `standards/design-system-standards.md` — padrões de design system
- `standards/frontend-standards.md` — padrões de frontend
- `standards/accessibility-standards.md` — padrões de acessibilidade
