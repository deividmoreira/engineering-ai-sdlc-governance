---
name: quality-gate-readiness
description: Verificar prontidão de código para quality gates.
category: test
appliesTo: [Java, Node.js, Python]
version: 1.0.0
---

# Objetivo

Verificar que o código atende todos os thresholds de quality gates obrigatórios antes de abrir PR ou promover build, garantindo que nenhuma mudança entre no pipeline sem cumprir os critérios mínimos de qualidade.

# Quando usar

- Antes de abrir pull request para merge
- Antes de promover build para próximo ambiente
- Ao validar readiness após ciclo de correções
- Ao revisar PR que falhou no quality gate
- Em auditoria de qualidade do projeto

# Instruções

1. Verifique **cobertura de testes unitários**: ≥ 90% (JaCoCo, Istanbul, coverage.py)
2. Valide **Fortify/SAST**: zero vulnerabilidades críticas (C), altas (H) e médias (M)
3. Confirme **SonarQube** aprovado:
   - Quality Gate: passed
   - Bugs: 0 novos
   - Code smells: sem novos críticos
4. Verifique **complexidade ciclomática**: ≤ 10 por método
5. Confirme **duplicação de código**: ≤ 3%
6. Valide que **todos os testes passam**: unitários + integração + contrato
7. Verifique **lint/checkstyle** sem violações blocking
8. Confirme que **nenhum teste está desabilitado** (@Disabled, .skip) sem justificativa
9. Valide pre-merge checklist:
   - [ ] Branch atualizada com main
   - [ ] Conflitos resolvidos
   - [ ] CI pipeline verde
   - [ ] Code review aprovado (mínimo 1 aprovação)
10. Registre evidencias no PR description

# Checklist de verificação

- [ ] Cobertura de testes ≥ 90%
- [ ] Fortify: 0 críticas, 0 altas, 0 médias
- [ ] SonarQube: Quality Gate passed
- [ ] Complexidade ciclomática ≤ 10
- [ ] Duplicação ≤ 3%
- [ ] Todos os testes passando
- [ ] Lint/checkstyle sem violações
- [ ] Nenhum teste desabilitado sem justificativa
- [ ] Branch atualizada com main
- [ ] Code review aprovado

# Exemplos

## Bom: quality gate report com todos os thresholds
```markdown
## Quality Gate Report — payment-service PR #234

| Métrica | Threshold | Atual | Status |
|---------|-----------|-------|--------|
| Cobertura | ≥ 90% | 93.2% | ✅ |
| Fortify C/H/M | 0 | 0/0/0 | ✅ |
| SonarQube | Passed | Passed | ✅ |
| Complexidade | ≤ 10 | max 7 | ✅ |
| Duplicação | ≤ 3% | 1.8% | ✅ |
| Testes | All pass | 142/142 | ✅ |
| Lint | 0 errors | 0 | ✅ |

**Resultado: APPROVED ✔️**
```

## Ruim: PR sem métricas e com testes desabilitados
```
PR description: "Fix bug"
Cobertura: não verificada
3 testes @Disabled "TODO: fix later"
```

# Escalation

- Cobertura < 90% → [BLOCKING] não aprovar, devolver para dev
- Fortify com findings médios+ → [BLOCKING] não aprovar, escalar para security
- Testes desabilitados sem justificativa → [BLOCKING] exigir habilitaou ou justificativa formal

# Referências

- `.github/instructions/quality-gates.md`
- `.github/instructions/testing-strategy.md`
- `.github/instructions/testing.instructions.md`
