---
applyTo: "**/*.java, **/*.ts, **/*.py, **/*.dart"
---

# Definition of Done — Critérios por Tarefa

Toda tarefa de desenvolvimento está COMPLETA somente quando **todos** os critérios abaixo estiverem atendidos.
Use esta instrução como checklist antes de abrir PR ou solicitar revisão.

## Critérios obrigatórios (DoD)

### ✅ 1. Cobertura ≥ 90%
- Cobertura de linhas e branches do código novo/alterado deve ser ≥ 90%
- Verificar com: `hooks/coverage-gate.sh` ou relatório de CI
- Referência: `standards/quality-gates.md` → GQ-TEST-01
- **Bloqueante**: PR sem cobertura adequada não passa no gate de CI

### ✅ 2. Revisão de Segurança aprovada
- Toda mudança que toque: autenticação, autorização, persistência, serialização, entrada externa — requer review do agent `security`
- Secrets jamais no código (GR-SEC-01)
- PII/PCI nunca logado (GR-SEC-03)
- Dependências sem CVE crítico/high (validado via `hooks/sbom-check.sh`)
- Referência: `standards/guardrails.md` → GR-SEC-01..07

### ✅ 3. Code Review aprovado
- Pelo menos 1 aprovação do agent `reviewer` ou de tech lead humano
- Zero comentários `[BLOCKING]` pendentes
- Mudanças públicas de API documentadas no CHANGELOG
- Referência: `standards/code-review-standards.md`

### ✅ 4. Documentação OpenAPI atualizada (quando aplicável)
- Obrigatório quando: novo endpoint REST adicionado ou contrato alterado
- Anotar com `@Operation`, `@ApiResponse`, `@Schema` (Java) ou decoradores equivalentes
- Validar com: `hooks/openapi-validate.sh` (verifica spec gerada contra contrato commitado)
- Referência: `standards/guardrails.md` → GR-OPS-04

### ✅ 5. Resiliência verificada (quando aplicável)
- Obrigatório quando: nova chamada a serviço externo, banco de dados, fila ou API externa
- Implementar: timeout explícito, circuit breaker ou retry com backoff, fallback/degradação graceful
- Validar que o serviço não propaga falha de dependência como erro 500 não tratado
- Referência: `standards/guardrails.md` → GR-OPS-03

---

## Checklist rápido (copie para o PR)

```
## Definition of Done

- [ ] Cobertura ≥ 90% (delta e total)
- [ ] Sem CVE crítico/high em dependências novas
- [ ] Code review aprovado, zero [BLOCKING] abertos
- [ ] OpenAPI atualizado (ou N/A — sem endpoint novo/alterado)
- [ ] Resiliência implementada (ou N/A — sem integração externa nova)
```

---

## Como usar o agent task-reviewer

Para orquestrar a validação completa do DoD, invoque:

```
@task-reviewer Valide o DoD desta tarefa: [descrição breve]
```

O agent `task-reviewer` irá sequencialmente:
1. Acionar `tester` — validar cobertura e qualidade dos testes
2. Acionar `security` — verificar vulnerabilidades e guardrails de segurança
3. Acionar `architect` (condicional) — se houver mudança arquitetural significativa
4. Acionar `reviewer` — revisão final de código e padrões
5. Emitir **Relatório DoD** com decisão `APROVADO` ou `BLOQUEADO`
