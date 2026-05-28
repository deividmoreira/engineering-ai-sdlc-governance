---
name: rollback-checklist
description: Estruturar checklist de rollback para mudanças com risco operacional.
category: release-ops
appliesTo: [Java, Node.js, Python]
version: 1.0.0
---

# Objetivo

Estruturar checklist de rollback detalhado e acionável para mudanças com risco operacional, garantindo que a reversão possa ser executada de forma segura, rápida e com o mínimo de impacto em caso de falha.

# Quando usar

- Antes de releases que alteram schema de banco de dados
- Antes de deploy de mudança crítica em serviço de pagamentos/core
- Ao modificar configurações de infraestrutura (DNS, load balancer, firewall)
- Ao realizar migração de dados em produção
- Ao deploy de nova versão de dependência crítica

# Instruções

1. Defina **critérios de decisão** para acionar rollback:
   - Error rate > 5% por 2 minutos consecutivos
   - Latência p99 > 2x baseline por 3 minutos
   - Regressão funcional confirmada em fluxo crítico
   - Perda de dados detectada
2. Documente passos de rollback por **tipo de mudança**:
   - **Aplicação**: redeploy versão anterior, feature flag off, traffic shift
   - **Banco de dados**: script de rollback DDL/DML, backup restore point
   - **Configuração**: revert ConfigMap/Secret, restart pods
   - **Infraestrutura**: revert Terraform/manifests, DNS rollback
3. Para cada passo, defina: ação, comando/procedimento, responsável, tempo estimado
4. Valide que scripts de rollback de banco são **idempotentes** e testados
5. Confirme que **backup** ou **snapshot** foi criado antes do deploy
6. Defina **ordem de rollback**: aplicação primeiro, banco depois (nunca o inverso)
7. Prepare **template de comunicação** para stakeholders durante rollback
8. Teste o rollback em ambiente de homologação antes de produção
9. Atribua **donos** para cada etapa do rollback
10. Defina **critérios de sucesso** do rollback (como confirmar que voltou ao normal)

# Checklist de verificação

- [ ] Critérios de decisão para rollback definidos (error rate, latência, regressão)
- [ ] Passos de rollback documentados por tipo (app, banco, config, infra)
- [ ] Cada passo tem responsável atribuído
- [ ] Scripts de rollback de banco testados e idempotentes
- [ ] Backup/snapshot criado antes do deploy
- [ ] Ordem de rollback definida (app → banco)
- [ ] Template de comunicação preparado
- [ ] Rollback testado em homologação
- [ ] Critérios de sucesso do rollback definidos
- [ ] Tempo estimado total de rollback documentado

# Exemplos

## Bom: checklist de rollback com passos detalhados
```markdown
## Rollback Plan — payment-service v2.5.0

### Critérios de rollback:
- Error rate > 5% por 2 min
- Latência p99 > 1000ms por 3 min
- Transação duplicada detectada

### Passos:
| # | Ação | Comando | Dono | Tempo |
|---|-------|---------|------|-------|
| 1 | Desabilitar feature flag | `ff disable FF-PAY-LIMIT` | @maria | 30s |
| 2 | Rollback aplicação | `oc rollback dc/payment-service` | @joao | 2min |
| 3 | Verificar health check | `curl /health/ready` | @joao | 30s |
| 4 | Rollback migração DB | `flyway undo` | @ana | 3min |
| 5 | Validar métricas normais | Dashboard Grafana | @maria | 5min |

**Tempo total estimado**: 11 minutos
```

## Ruim: plano vago sem passos
```
Se der problema, fazemos rollback.
```

# Escalation

- Rollback não resolve o problema → escalar para SEV1 e acionar incident triage
- Rollback de banco falhou → acionar DBA e restaurar backup
- Rollback impacta integrações com parceiros → notificar parceiros e gestão de API

# Referências

- `.github/instructions/quality-gates.md`
- `.github/instructions/observability.md`
- `.github/instructions/openshift.instructions.md`
