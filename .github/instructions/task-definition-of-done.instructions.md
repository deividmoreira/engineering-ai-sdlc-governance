---
applyTo: "**/*.java, **/*.ts, **/*.py, **/*.dart"
---

# Definition of Done — Critérios por Tarefa

Toda tarefa de desenvolvimento está COMPLETA somente quando **todos** os critérios abaixo estiverem atendidos.
Use esta instrução como checklist antes de abrir PR ou solicitar revisão.

## Critérios obrigatórios (DoD)

### ✅ 1. Cobertura ≥ 90%
- Cobertura de linhas e branches do código novo/alterado deve ser ≥ 90%
- Verificar com: `ci-hooks/coverage-gate.sh` ou relatório de CI
- Referência: `.github/instructions/quality-gates.md` → GQ-TEST-01
- **Bloqueante imediato**: PR sem cobertura adequada interrompe o fluxo DoD

### ✅ 2. Revisão de Segurança aprovada (sempre)
- Obrigatória em **todo** PR sem exceção — não é condicional
- Secrets jamais no código (GR-SEC-01)
- PII/PCI nunca logado (GR-SEC-03)
- Dependências sem CVE crítico ou alto (validado via `ci-hooks/sbom-check.sh`)
- **Bloqueante imediato**: qualquer finding Crítico ou Alto interrompe o fluxo DoD
- Referência: `.github/instructions/guardrails.md` → GR-SEC-01..07

### ✅ 3. Resiliência verificada (quando aplicável)
- Obrigatório quando: nova chamada a serviço externo, banco de dados, fila ou API externa
- Implementar: timeout explícito, circuit breaker ou retry com backoff, fallback/degradação graceful
- Validar que o serviço não propaga falha de dependência como erro 500 não tratado
- **Bloqueante acumulado**: registrado no Relatório DoD final
- Referência: `.github/instructions/guardrails.md` → GR-OPS-03

### ✅ 4. Documentação OpenAPI atualizada (quando aplicável)
- Obrigatório quando: novo endpoint REST adicionado ou contrato alterado
- Anotar com `@Operation`, `@ApiResponse`, `@Schema` (Java) ou decoradores equivalentes
- Validar com: `ci-hooks/openapi-validate.sh` (verifica spec gerada contra contrato commitado)
- **Bloqueante acumulado**: registrado no Relatório DoD final
- Referência: `.github/instructions/guardrails.md` → GR-OPS-01

### ✅ 5. Code Review aprovado (sempre)
- Obrigatório em **todo** PR — não é condicional
- Pelo menos 1 aprovação do agent `fiserv-reviewer` (skill `pr-review-corporate`) ou de tech lead humano
- Zero comentários `[BLOCKING]` pendentes; máximo 10 comentários priorizados por impacto
- Mudanças públicas de API documentadas no CHANGELOG
- **Bloqueante acumulado**: registrado no Relatório DoD final
- Referência: `.github/instructions/code-review-standards.md`

### ✅ 6. Logging estruturado validado (quando aplicável)
- Obrigatório quando: código novo/alterado emite logs, trata erros ou altera configuração de logging
- Logs estruturados com `event.category` e `event.action` (GR-OPS-07)
- Nunca logar PII/PCI — CPF, cartão, e-mail, senha, token (GR-SEC-03)
- Propagação de contexto compatível com Dynatrace (`dt.trace_id`, `dt.span_id`) e Splunk CIM
- Invocar: `@fiserv-logger Valide o logging desta mudança`
- **Bloqueante acumulado**: registrado no Relatório DoD final
- Referência: `instructions/guardrails.md` → GR-OPS-07, GR-SEC-03

### ✅ 7. TechDocs atualizada (sempre para feature nova / integração / endpoint)
- Obrigatório quando: feature nova, nova integração externa ou novo endpoint REST adicionado
- Criar ou atualizar: `docs/{feature-slug}/README.md`
- Atualizar obrigatoriamente: `docs/index.md`
- Criar ADR em `docs/adr/` quando decisão arquitetural foi tomada
- Invocar: `@fiserv-techdocs Documente [feature]`
- **Bloqueante acumulado**: registrado no Relatório DoD final
- Referência: `.github/instructions/documentation-standards.md`

---

## Checklist rápido (copie para o PR)

```
## Definition of Done

- [ ] 1. Cobertura ≥ 90% (delta e total) — BLOQUEANTE IMEDIATO
- [ ] 2. Sem CVE crítico/alto em dependências — BLOQUEANTE IMEDIATO
- [ ] 3. Resiliência implementada (ou N/A — sem integração externa nova)
- [ ] 4. OpenAPI atualizado (ou N/A — sem endpoint novo/alterado)
- [ ] 5. Code review aprovado, zero [BLOCKING] abertos
- [ ] 6. Logging estruturado validado (ou N/A — sem novo log/tratamento de erro)
- [ ] 7. TechDocs criado/atualizado em docs/ (ou N/A — bugfix/refactor interno)
```

---

## Como usar o agent fiserv-dod

Para orquestrar a validação completa do DoD, invoque:

```
@fiserv-dod Valide o DoD desta tarefa: [descrição breve]
```

O agent `fiserv-dod` irá sequencialmente:
1. Acionar `fiserv-tester` — validar cobertura ≥ 90%; **PARAR** se abaixo do limite
2. Acionar `fiserv-security` — verificar CVEs e guardrails; **PARAR** se finding Crítico ou Alto
3. Acionar `fiserv-architect` (condicional) — se integração externa detectada: skill `resilience-pattern-checker`; ou se mudança estrutural
4. Verificar spec OpenAPI (condicional) — se endpoint REST adicionado/alterado; referência GR-OPS-01
5. Acionar `fiserv-reviewer` — revisão via skill `pr-review-corporate`, máximo 10 comentários priorizados
6. Acionar `fiserv-logger` (condicional) — se logs/tratamento de erro alterados: validar `event.category`/`event.action` e ausência de PII/PCI
7. Acionar `fiserv-techdocs` — criar ou atualizar `docs/{feature-slug}/README.md` e `docs/index.md`
8. Emitir **Relatório DoD** com decisão `APROVADO` ou `BLOQUEADO`
