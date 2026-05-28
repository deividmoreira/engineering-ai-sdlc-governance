---
name: aws-service-patterns
description: Padronizar uso de serviços AWS no contexto de aplicações da engenharia.
category: build
appliesTo: [Java, Node.js, Python]
version: 1.0.0
---

# Objetivo

Padronizar uso de serviços gerenciados AWS garantindo segurança, custos controlados e operabilidade.

# Quando usar

- Ao integrar aplicações a serviços gerenciados da AWS (S3, SQS, SNS, RDS, Lambda, DynamoDB)
- Ao provisionar novos recursos AWS
- Ao revisar configuração de serviços existentes
- Ao avaliar custos de infraestrutura

# Instruções

1. Identifique o serviço AWS sendo utilizado e o caso de uso específico
2. Verifique se o serviço segue os padrões de segurança: encryption at rest/in transit, IAM least privilege, VPC endpoints
3. Avalie custos estimados e compare com alternativas (Reserved, Savings Plans, On-Demand)
4. Verifique observabilidade: CloudWatch metrics, alarmes, logging habilitado
5. Confirme que tags obrigatórias estão presentes: `Environment`, `Service`, `Owner`, `CostCenter`
6. Valide resiliência: Multi-AZ, backups, DLQ para filas, retry policies
7. Verifique que credenciais usam IAM roles (não access keys hardcoded)
8. Documente decisão via ADR se for serviço novo no projeto

# Checklist de verificação

- [ ] IAM policy com least privilege (sem `*` em actions/resources)
- [ ] Encryption at rest habilitada (SSE-S3, SSE-KMS, RDS encryption)
- [ ] Encryption in transit habilitada (TLS 1.2+)
- [ ] VPC endpoints configurados para serviços acessados internamente
- [ ] Tags obrigatórias presentes (Environment, Service, Owner, CostCenter)
- [ ] CloudWatch alarmes configurados para métricas críticas
- [ ] Backups/retention configurados conforme política
- [ ] DLQ configurada para filas SQS e invocações Lambda async
- [ ] Custo estimado documentado e aprovado
- [ ] Credenciais via IAM role (nunca access key hardcoded)

# Exemplos

## Bom: SQS com DLQ e encryption
```yaml
Resources:
  PaymentQueue:
    Type: AWS::SQS::Queue
    Properties:
      QueueName: payment-processing
      KmsMasterKeyId: alias/sqs-key
      VisibilityTimeout: 300
      RedrivePolicy:
        deadLetterTargetArn: !GetAtt PaymentDLQ.Arn
        maxReceiveCount: 3
```

## Ruim: SQS sem DLQ e sem encryption
```yaml
Resources:
  PaymentQueue:
    Type: AWS::SQS::Queue
    Properties:
      QueueName: payment-processing
      # Sem encryption, sem DLQ, sem visibility timeout configurado
```

# Escalation

- Uso de serviço AWS novo (não utilizado antes no portfólio): escalar para Architecture
- Custo estimado > R$ 5.000/mês: escalar para Engineering Enablement
- Serviço que processa dados PCI/PII: escalar para DevSecOps

# Referências

- `.github/instructions/aws.instructions.md`
- `.github/instructions/secure-coding.md`
- `.github/instructions/guardrails.md` — GR-SEC-01 (secrets), GR-OPS-02 (observabilidade)
