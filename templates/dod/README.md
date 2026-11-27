# Template: Relatório visual de Definition of Done

## O que é este template

Template do relatório Markdown emitido pelo `fiserv-dod` ao final da orquestração das 7 etapas do DoD. Extraído do corpo do agente para reduzir a carga de contexto quando `@fiserv-dod` está ativo.

Para o contrato JSON obrigatório (schema, campos, regras de valores), ver o template já existente em `.github/templates/dod/fiserv-dod-report.template.json` — as regras de mapeamento entre este relatório visual e o JSON permanecem no corpo de `fiserv-dod.agent.md`.

---

## Arquivo: `relatorio-dod-template.md`

```markdown
## Formato do Relatório DoD

Após executar todas as etapas, emita o relatório final **obrigatoriamente** neste formato:

```
## 📋 Relatório de Definition of Done

**Tarefa**: [nome/descrição]
**Data**: [data atual]
**Framework**: v[frameworkVersion]
**Revisor AI**: fiserv-dod
**Task Context**: [path do arquivo de contexto | Nenhum]

---

| Etapa | Critério | Status | Detalhe |
|-------|----------|--------|---------|
| 1 | ✅/❌ Cobertura ≥ 90% | APROVADO / BLOQUEADO | Ex: 94.2% linhas, 91.5% branches |
| 2 | ✅/⚠️/❌ Segurança | APROVADO / ATENCAO / BLOQUEADO | Ex: 0 CVE crítico/alto, guardrails OK; ou scanner indisponível com aprovação manual pendente |
| 3 | ✅/❌ Resiliência | APROVADO / N/A / BLOQUEADO | Ex: timeout 5s + retry 3x configurados |
| 4 | ✅/❌ OpenAPI | APROVADO / N/A / BLOQUEADO | Ex: spec atualizada em openapi.yaml |
| 5 | ✅/❌ Code Review | APROVADO / BLOQUEADO | Ex: 2 SUGGESTION, 0 BLOCKING |
| 6 | ✅/❌ Logging | APROVADO / N/A / BLOQUEADO | Ex: event.category/action presentes, sem PII/PCI |
| 7 | ✅/❌ TechDocs | APROVADO / N/A / BLOQUEADO | Ex: docs/jira-integration/README.md criado |

---

### Decisão final: [APROVADO ✅ | BLOQUEADO ❌]

Observação: `APROVADO ✅` pode conter **ponto de atenção** quando houver falha técnica de scanner sem evidência conclusiva de CVE Crítico/Alto, desde que a aprovação manual esteja registrada.

**Itens bloqueantes**: [lista de critérios BLOQUEADO com ação necessária]

**Próximos passos**: [o que deve ser feito antes de reabrir a revisão]
```

```
