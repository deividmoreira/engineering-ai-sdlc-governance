# Context Budget — Baseline DEPOIS

> Gerado via `wc -c`/`wc -l` reais, branch `release/reducao-tokens`, após as Fases 2-5.

## Always-on (chars — `wc -c`)

| Arquivo | Chars | Carga |
|---|---:|---|
| `AGENTS.md` (enxuto + disciplina de contexto) | 5.453 | always-on |
| `.github/skills/task-context-discovery/SKILL.md` | 7.645 | sob demanda (metadata no prompt, corpo só se invocada) |
| `.github/skills/code-review-corporate-rules/SKILL.md` | 3.337 | sob demanda |
| **Total always-on (repo)** | **5.453** | — |

## `.agent.md` maiores (linhas — `wc -l`, carga condicional)

| Arquivo | Linhas | Templates extraídos para |
|---|---:|---|
| `.github/agents/fiserv-techdocs.agent.md` | 245 | `templates/techdocs/README.md` |
| `.github/agents/fiserv-dod.agent.md` | 331 | `templates/dod/README.md` |

## Comparação Antes → Depois

| Métrica | Antes | Depois | Delta | % |
|---|---:|---:|---:|---:|
| Always-on (chars, repo) | 32.326 | 5.453 | -26.873 | **-83,1%** |
| `fiserv-techdocs.agent.md` (linhas) | 687 | 245 | -442 | -64,3% |
| `fiserv-dod.agent.md` (linhas) | 362 | 331 | -31 | -8,6% |

> Metodologia: contagem de caracteres/linhas via `wc`, valores reais capturados antes (`baseline-before.md`) e depois das Fases 2-5. Não há estimativa de tokens neste comparativo — apenas a métrica auditável (chars/linhas). Regressão validada: `app/tests` (159 testes) e `manifestIntegrity.test.ts` passando após atualização do `assets-manifest.json`.

## Verificação manual pendente (não automatizável por este agente)

- [ ] Chat view → clique direito → **Diagnostics**: confirmar que `task-context.instructions.md` e `code-review.instructions.md` não aparecem mais na lista de instructions carregadas em sessão limpa
- [ ] 1 sessão real curta (plan → implement → dod) no Chat Debug view, como sanity check qualitativo
