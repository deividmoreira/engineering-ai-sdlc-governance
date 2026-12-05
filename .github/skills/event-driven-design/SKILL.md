---
name: event-driven-design
description: Projetar integrações assíncronas baseadas em eventos.
category: design
appliesTo: [Java, Node.js, Python]
version: 1.0.0
---

# Objetivo

Projetar integrações assíncronas baseadas em eventos com padrões consistentes de nomenclatura, schema, tratamento de falhas e garantias de entrega, assegurando desacoplamento entre serviços e rastreabilidade de ponta a ponta.

# Quando usar

- Ao projetar comunicação assíncrona entre microsserviços
- Ao definir contratos de eventos (producers/consumers)
- Ao implementar padrões como Saga, CQRS ou Event Sourcing
- Ao configurar filas (SQS), tópicos (SNS) ou streams (Kinesis/Kafka)
- Ao revisar tratamento de falhas e dead-letter queues

# Instruções

1. Defina nomenclatura padronizada para eventos: `<domínio>.<entidade>.<ação>` (ex: `pagamento.ordem.criada`)
2. Adote formato CloudEvents para envelope do evento com campos obrigatórios: `id`, `source`, `type`, `time`, `specversion`, `data`
3. Registre schemas de eventos em schema registry centralizado para versionamento e validação
4. Garanta idempotência no consumidor usando `eventId` como chave de deduplicação
5. Configure Dead Letter Queue (DLQ) obrigatória para toda fila — com alarme para mensagens na DLQ
6. Defina garantia de entrega: prefira **at-least-once** com idempotência no consumer (mais simples e confiável)
7. Para transações distribuídas, implemente padrão Saga com compensação explícita em caso de falha
8. Configure retry com backoff exponencial e limite máximo de tentativas (ex: 3 retries, backoff 1s/2s/4s)
9. Inclua `correlationId` / `traceId` em todo evento para rastreabilidade distribuída
10. Documente fluxo de eventos em diagrama de sequência incluindo cenários de falha

# Checklist de verificação

- [ ] Nomenclatura de eventos segue padrão `<domínio>.<entidade>.<ação>`
- [ ] Envelope em formato CloudEvents (id, source, type, time, specversion, data)
- [ ] Schema registrado e versionado
- [ ] Consumidor é idempotente (deduplicação por eventId)
- [ ] DLQ configurada com alarme
- [ ] Retry com backoff exponencial e limite de tentativas
- [ ] correlationId/traceId propagado em todos os eventos
- [ ] Saga pattern com compensação documentada (se transação distribuída)
- [ ] Diagrama de fluxo de eventos incluindo cenário de falha
- [ ] Ordering garantido onde necessário (FIFO queue ou partition key)

# Exemplos

## Bom: evento em formato CloudEvents com schema versionado
```json
{
  "specversion": "1.0",
  "id": "evt-a1b2c3d4",
  "source": "pagamento-service",
  "type": "pagamento.ordem.criada",
  "time": "2025-03-15T10:30:00Z",
  "datacontenttype": "application/json",
  "correlationid": "trace-xyz-789",
  "data": {
    "orderId": "ORD-12345",
    "amount": 150.00,
    "currency": "BRL"
  }
}
```

## Ruim: evento sem envelope, sem id e sem rastreabilidade
```json
{
  "orderId": "ORD-12345",
  "amount": 150.00
}
```

# Escalation

- Transação distribuída envolvendo > 3 serviços → escalar para arquiteto
- Evento contém dados PCI/sensíveis → escalar para time de segurança
- Perda de mensagens ou DLQ com acúmulo → escalar como incidente operacional

# Referências

- `.github/instructions/aws.instructions.md` (SQS, SNS, Kinesis)
- `.github/instructions/observability.md`
- `.github/instructions/api-standards.md`
