---
name: nfr-checker
description: Identificar requisitos não-funcionais mínimos para a mudança.
category: discovery
appliesTo: [Java, Node.js, Python]
version: 1.0.0
---

# Objetivo

Identificar e validar requisitos não-funcionais (NFRs) mínimos para cada funcionalidade ou serviço, garantindo que performance, disponibilidade, segurança e observabilidade sejam explicitados com metas numéricas antes do início do desenvolvimento.

# Quando usar

- Ao iniciar nova funcionalidade sem NFRs explícitos na história
- Ao criar novo serviço ou microsserviço
- Ao revisar histórias em refinamento para completude
- Ao avaliar impacto de mudança em serviço crítico (core banking, pagamentos)
- Ao definir SLOs/SLIs para um serviço

# Instruções

1. Consulte o catálogo de NFRs (`nfr-catalog.md`) para as categorias aplicáveis
2. Para cada categoria, defina **metas numéricas** concretas:
   - **Latência**: p50 < 200ms, p99 < 500ms (ajustar por criticidade)
   - **Disponibilidade**: 99.9% para serviços críticos, 99.5% para internos
   - **Throughput**: requisições/segundo esperadas em pico
   - **Escalabilidade**: horizontal (pods), limites de auto-scaling
   - **Segurança**: autenticação obrigatória, criptografia TLS, dados sensíveis mascarados
   - **Observabilidade**: logs estruturados, métricas RED, tracing distribuído
   - **Recuperação**: RTO < 15min, RPO < 5min para serviços críticos
3. Classifique a **criticidade do serviço**: crítico (core), importante (suporte), interno (backoffice)
4. Aplique NFRs obrigatórios por criticidade:
   - **Crítico**: todos os NFRs com metas rigorosas, SLO formal, runbook obrigatório
   - **Importante**: latência, disponibilidade e segurança obrigatórios
   - **Interno**: segurança e observabilidade mínima
5. Verifique se os NFRs estão registrados como critérios de aceitação ou em documento separado
6. Valide que testes de performance estão planejados para validar as metas
7. Confirme que monitoração e alertas estão mapeados para cada NFR
8. Sinalize NFRs ausentes ou com metas vagas ao PO/arquiteto

# Checklist de verificação

- [ ] Latência p99 definida com meta numérica
- [ ] Disponibilidade (%) definida conforme criticidade
- [ ] Throughput esperado documentado
- [ ] Requisitos de segurança explícitos (authn, authz, criptografia)
- [ ] Observabilidade planejada (logs, métricas, tracing)
- [ ] RTO e RPO definidos para serviços críticos
- [ ] Testes de performance planejados
- [ ] Monitoração e alertas mapeados
- [ ] NFRs registrados formalmente (AC ou documento)

# Exemplos

## Bom: NFRs com metas numéricas claras
```markdown
## NFRs — Serviço de Pagamentos (Crítico)

| Categoria | Meta | Métrica |
|-----------|------|---------|
| Latência | p50 < 150ms, p99 < 400ms | Prometheus histogram |
| Disponibilidade | 99.95% | Uptime mensal |
| Throughput | 500 req/s em pico | Load test K6 |
| Segurança | OAuth2 + mTLS | Checklist de segurança |
| Observabilidade | Logs JSON, métricas RED, tracing | Grafana + Jaeger |
| Recuperação | RTO < 10min, RPO < 1min | Teste de DR |
```

## Ruim: NFRs vagos ou ausentes
```markdown
- O sistema deve ser rápido
- Deve ter alta disponibilidade
- Segurança: sim
```

# Escalation

- Serviço crítico sem NFRs de disponibilidade → bloquear entrada em sprint
- Metas de latência impossíveis com arquitetura atual → escalar para arquiteto
- NFRs de segurança insuficientes para dados PCI → escalar para time de segurança

# Referências

- `.github/skills/nfr-checker/nfr-catalog.md`
- `.github/instructions/quality-gates.md`
- `.github/instructions/observability.md`
