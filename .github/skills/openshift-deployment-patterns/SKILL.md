---
name: openshift-deployment-patterns
description: Padronizar práticas de deploy e runtime em OpenShift.
category: build
appliesTo: [Java, Node.js, Python]
version: 1.0.0
---

# Objetivo

Padronizar práticas de deploy e runtime em OpenShift garantindo resiliência, segurança e operabilidade.

# Quando usar

- Ao definir manifests, health checks e rollout de aplicações
- Ao configurar recursos (CPU, memória), probes ou autoscaling
- Ao revisar configuração de deploy existente
- Ao planejar estratégia de deploy (rolling, blue-green)

# Instruções

1. Verifique probes configuradas: liveness (`/health/live`), readiness (`/health/ready`), startup (se aplicável)
2. Confirme resource requests e limits para CPU e memória
3. Valide que configurações usam ConfigMap (não-sensível) e Secret (sensível)
4. Verifique estratégia de deploy: rolling update com `maxSurge: 1`, `maxUnavailable: 0`
5. Confirme execução como non-root (`runAsNonRoot: true`)
6. Valide graceful shutdown: `terminationGracePeriodSeconds: 30`
7. Verifique mínimo 2 réplicas em produção com PodDisruptionBudget
8. Confirme HPA configurado com métricas adequadas
9. Valide network policies restritivas
10. Confirme que imagem usa tag versionada (nunca `latest`)

# Checklist de verificação

- [ ] Liveness probe configurada (`/health/live`)
- [ ] Readiness probe configurada (`/health/ready`)
- [ ] Resource requests e limits definidos
- [ ] ConfigMap para config não-sensível
- [ ] Secret para dados sensíveis
- [ ] Rolling update (`maxSurge: 1`, `maxUnavailable: 0`)
- [ ] Non-root execution (`runAsNonRoot: true`)
- [ ] Graceful shutdown configurado
- [ ] Mínimo 2 réplicas em produção
- [ ] PodDisruptionBudget configurado
- [ ] Imagem com tag versionada
- [ ] Log para stdout/stderr em JSON

# Exemplos

## Bom: deployment com probes e security context
```yaml
spec:
  replicas: 2
  strategy:
    type: RollingUpdate
    rollingUpdate:
      maxSurge: 1
      maxUnavailable: 0
  template:
    spec:
      terminationGracePeriodSeconds: 30
      securityContext:
        runAsNonRoot: true
      containers:
        - name: payment-service
          image: registry/payment-service:1.2.3
          resources:
            requests: { cpu: 250m, memory: 512Mi }
            limits: { cpu: 500m, memory: 1Gi }
          livenessProbe:
            httpGet: { path: /health/live, port: 8080 }
          readinessProbe:
            httpGet: { path: /health/ready, port: 8080 }
```

## Ruim: deployment sem probes e sem limits
```yaml
spec:
  replicas: 1
  template:
    spec:
      containers:
        - name: payment-service
          image: registry/payment-service:latest
```

# Escalation

- Sem probes: [BLOCKING]
- Sem resource limits: [BLOCKING]
- Rodando como root: [BLOCKING]
- Uma réplica em produção: [SUGGESTION]

# Referências

- `.github/instructions/openshift.instructions.md`
- `.github/instructions/observability.md`
- `.github/instructions/guardrails.md` — GR-OPS-02
