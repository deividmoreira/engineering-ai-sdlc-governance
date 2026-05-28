---
name: release-readiness
description: Verificar prontidão de mudança para publicação segura.
category: release-ops
appliesTo: [Java, Node.js, Python]
version: 1.0.0
---

# Objetivo

Verificar que todos os critérios de qualidade, segurança e operação estão satisfeitos antes de promover uma mudança para produção, fornecendo uma decisão go/no-go baseada em evidências.

# Quando usar

- Antes de promover build para homologação final ou produção
- Ao preparar release candidate para validação
- Ao executar cerimônia de go/no-go com stakeholders
- Após hotfix que precisa de validação acelerada
- Ao verificar readiness de release agendada

# Instruções

1. Verifique **testes**: todos os testes unitários, integração e contrato passando no CI
2. Confirme **cobertura de testes**: ≥ 90% conforme quality gate
3. Valide **Fortify/SAST**: zero vulnerabilidades críticas, altas e médias
4. Verifique **especificação OpenAPI** atualizada (se API foi alterada)
5. Confirme **changelog** atualizado com descrição das mudanças
6. Valide presença de **runbook** para o serviço (como operar, diagnosticar, reiniciar)
7. Confirme **plano de rollback** documentado e testado
8. Verifique que **monitoração e alertas** estão configurados para as mudanças
9. Confirme que **dependências** estão atualizadas e sem CVEs críticas
10. Aplique critérios de **go/no-go**:
    - **GO**: todos os checks acima aprovados
    - **NO-GO**: qualquer check BLOCKING falhou → não promover

# Checklist de verificação

- [ ] Testes passando (unit + integração + contrato)
- [ ] Cobertura ≥ 90%
- [ ] Fortify: 0 críticas, 0 altas, 0 médias
- [ ] OpenAPI atualizada (se API alterada)
- [ ] Changelog atualizado
- [ ] Runbook presente e atualizado
- [ ] Plano de rollback documentado
- [ ] Monitoração e alertas configurados
- [ ] Sem CVEs críticas em dependências
- [ ] Aprovações de code review obtidas

# Exemplos

## Bom: release readiness com evidências
```markdown
## Release Readiness — payment-service v2.5.0

| Critério | Status | Evidência |
|----------|--------|-----------|
| Testes | ✅ GO | CI pipeline #1234 — 142 passed, 0 failed |
| Coverage | ✅ GO | 93.2% (JaCoCo report) |
| Fortify | ✅ GO | 0 C/H/M (scan #567) |
| OpenAPI | ✅ GO | Spec atualizada, validada |
| Changelog | ✅ GO | v2.5.0 documentada |
| Runbook | ✅ GO | docs/runbook.md rev. 15/03 |
| Rollback | ✅ GO | Rollback via feature flag FF-PAY-LIMIT |
| Monitoração | ✅ GO | Alertas Grafana configurados |

**Decisão: GO ✔️**
```

## Ruim: release sem validação
```
Vamos subir para produção, já testamos em dev.
```

# Escalation

- Cobertura abaixo de 90% → NO-GO, devolver para time de dev
- Fortify com findings médios+ → NO-GO, escalar para security champion
- Sem plano de rollback → NO-GO, não promover sem plano documentado
- Hotfix urgente → release manager pode aprovar com waiver documentado

# Referências

- `.github/instructions/quality-gates.md`
- `.github/instructions/testing-strategy.md`
- `ci-hooks/release-readiness-check.sh`
