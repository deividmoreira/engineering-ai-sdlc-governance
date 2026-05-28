# AWS Instructions

Use estas instruções quando a mudança tocar infraestrutura ou serviços AWS.

## Objetivo

Padronizar decisões e respostas do agente para uso de serviços gerenciados AWS.

## Diretrizes

### IAM — Identity and Access Management
- Princípio do menor privilégio — policies com permissões mínimas necessárias
- Nunca usar `*` em actions ou resources sem justificativa documentada
- Roles específicos por serviço (não compartilhar roles entre aplicações)
- Service-linked roles quando disponível
- MFA obrigatório para acesso ao console
- Access keys rotacionadas a cada 90 dias

### S3
- Buckets com encryption at rest habilitada (SSE-S3 ou SSE-KMS)
- Block public access habilitado por padrão
- Versioning habilitado para buckets críticos
- Lifecycle policies para limpeza de objetos antigos
- Logging de acesso habilitado para buckets sensíveis

### RDS / Aurora
- Encryption at rest e in transit habilitados
- Multi-AZ para produção (alta disponibilidade)
- Automated backups com retenção mínima de 7 dias
- Parameter groups customizados (não usar default)
- Credentials gerenciadas via Secrets Manager — nunca hardcoded
- Performance Insights habilitado para troubleshooting

### SQS / SNS
- Dead-letter queue (DLQ) obrigatória para toda fila
- `maxReceiveCount` configurado (recomendado: 3-5 retries antes de DLQ)
- Encryption habilitada (SSE-SQS ou SSE-KMS)
- Visibility timeout alinhado com tempo de processamento
- Métricas de age of oldest message monitoradas

### Lambda
- Timeout configurado explicitamente (nunca usar default de 3s sem avaliar)
- Memory sizing baseado em profiling (não chutar valores)
- Dead-letter queue para invocações assíncronas
- Variáveis de ambiente para configuração — secrets via Secrets Manager
- Reserved concurrency para funções críticas

### Custos
- Sempre estimar custo antes de provisionar (AWS Pricing Calculator)
- Tags obrigatórias: `Environment`, `Service`, `Owner`, `CostCenter`
- Usar Reserved Instances ou Savings Plans para workloads previsíveis
- Alertas de custo configurados via AWS Budgets
- Limpar recursos não utilizados (snapshots, volumes, IPs elásticos)

### Networking
- VPC com subnets privadas para aplicações — subnets públicas apenas para ALB/NLB
- Security groups restritivos — allow only necessário
- VPC endpoints para serviços AWS (S3, SQS, etc.) — evitar tráfego pela internet
- Flow logs habilitados para VPCs críticas

### Observabilidade
- CloudWatch Logs para centralização de logs
- CloudWatch Metrics com alarmes para métricas críticas
- X-Ray ou OpenTelemetry para distributed tracing
- Dashboards por serviço com métricas RED

## Standards aplicáveis
- `.github/instructions/secure-coding.md` — criptografia e secrets
- `.github/instructions/observability.md` — padrões de observabilidade
- `.github/instructions/guardrails.md` — GR-SEC-01 (secrets), GR-OPS-02 (observabilidade)
