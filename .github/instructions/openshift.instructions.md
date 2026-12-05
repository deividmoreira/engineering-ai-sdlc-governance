# OpenShift Instructions

Use estas instruções quando a mudança tocar deploy ou runtime em OpenShift.

## Objetivo

Padronizar decisões e respostas do agente para deploy e operação de serviços no OpenShift.

## Diretrizes

### Probes (health checks)
- **Liveness probe**: `/health/live` — verifica se o processo está vivo (sem checks de dependência)
- **Readiness probe**: `/health/ready` — verifica se o serviço está pronto para receber tráfego
- **Startup probe**: `/health/startup` — para aplicações com startup lento (Java, Quarkus native)
- Configurar `initialDelaySeconds`, `periodSeconds`, `failureThreshold` adequados por stack
- Nunca usar a mesma probe para liveness e readiness

### Resource limits
- Sempre definir `requests` e `limits` para CPU e memória
- Requests = consumo médio; limits = pico máximo tolerado
- Java: considerar heap + metaspace + threads (`-Xmx` alinhado com limits)
- Recomendação: limits.memory ≤ 2x requests.memory
- Evitar CPU limits muito restritivos (causa throttling)

### Configuração
- ConfigMap para configurações não-sensíveis (feature flags, URLs, timeouts)
- Secret para dados sensíveis (credenciais, tokens, certificados)
- Montar como variáveis de ambiente ou volumes — nunca hardcoded na imagem
- Usar external secrets operator quando integrado com vault

### Estratégia de deploy
- **Rolling update** como padrão: `maxSurge: 1`, `maxUnavailable: 0`
- **Blue-green** para mudanças críticas que exigem rollback instantâneo
- Graceful shutdown obrigatório: `terminationGracePeriodSeconds: 30`
- Pre-stop hook para draining de conexões quando necessário

### Segurança do container
- Executar como non-root (`runAsNonRoot: true`)
- Filesystem read-only quando possível (`readOnlyRootFilesystem: true`)
- Sem capabilities privilegiadas (`drop: ALL`)
- Network policies restritivas — allow only necessário

### Escalabilidade
- HPA (Horizontal Pod Autoscaler) configurado com métricas de CPU e/ou custom metrics
- Mínimo 2 réplicas em produção para alta disponibilidade
- PodDisruptionBudget configurado (`minAvailable: 1`)
- Anti-affinity para distribuir pods entre nodes

### Imagem Docker
- Imagens base corporativas aprovadas
- Multi-stage build para reduzir tamanho
- Sem ferramentas de debug em produção (curl, wget, shell quando possível)
- Tag com versão específica — nunca `latest`

### Observabilidade
- Expor métricas Prometheus via annotation ou ServiceMonitor
- Log para stdout/stderr em formato JSON
- Trace ID propagado via headers (OpenTelemetry)

## Standards aplicáveis
- `.github/instructions/observability.md` — padrões de observabilidade e health checks
- `.github/instructions/secure-coding.md` — segurança de containers
- `.github/instructions/guardrails.md` — GR-OPS-02 (observabilidade obrigatória)
