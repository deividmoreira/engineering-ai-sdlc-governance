---
name: api-contract-review
description: Revisar contratos de API quanto a consistência e compatibilidade.
category: design
appliesTo: [Java, Node.js, Python]
version: 1.0.0
---

# Objetivo

Revisar contratos de API REST quanto a consistência, compatibilidade retroativa e aderência aos padrões corporativos, garantindo que mudanças não quebrem consumidores existentes e que novos endpoints sigam convenções estabelecidas.

# Quando usar

- Ao criar ou modificar endpoints de API REST
- Ao revisar especificação OpenAPI (swagger) em pull request
- Ao planejar nova versão de API com breaking changes
- Ao integrar com API de terceiros ou parceiros
- Ao adicionar campos, remover campos ou alterar tipos em contratos existentes

# Instruções

1. Valide que a especificação está em formato OpenAPI 3.0+ e é sintaticamente válida
2. Verifique nomenclatura de paths: plural, kebab-case, substantivos (ex: `/v1/payment-orders`)
3. Confirme versionamento via path prefix (`/v1`, `/v2`) — nunca via header ou query param
4. Valide estrutura padronizada de erro em todas as respostas 4xx/5xx:
   ```json
   { "code": "VALIDATION_ERROR", "message": "...", "details": [...], "traceId": "..." }
   ```
5. Verifique códigos HTTP corretos: 200 (OK), 201 (Created), 204 (No Content), 400, 401, 403, 404, 409, 422, 500
6. Analise compatibilidade retroativa — classifique mudanças como breaking ou non-breaking
7. Confirme que campos obrigatórios não foram adicionados em versão existente (breaking change)
8. Valide paginação em endpoints de listagem (`page`, `size`, `totalElements`)
9. Verifique presença de `operationId` único em cada operação
10. Confirme que schemas reutilizam `$ref` para componentes compartilhados

# Checklist de verificação

- [ ] Especificação OpenAPI 3.0+ válida
- [ ] Paths em plural, kebab-case, substantivos
- [ ] Versionamento via path prefix (`/v1`)
- [ ] Estrutura de erro padronizada (code, message, details, traceId)
- [ ] Códigos HTTP corretos para cada operação
- [ ] Sem breaking changes em versão existente
- [ ] Paginação em endpoints de listagem
- [ ] `operationId` único por operação
- [ ] Schemas com `$ref` para componentes reutilizáveis
- [ ] Exemplos (`example`) em request/response bodies

# Exemplos

## Bom: endpoint com contrato completo
```yaml
paths:
  /v1/payment-orders:
    post:
      operationId: createPaymentOrder
      summary: Criar ordem de pagamento
      requestBody:
        required: true
        content:
          application/json:
            schema:
              $ref: '#/components/schemas/CreatePaymentOrderRequest'
      responses:
        '201':
          description: Ordem criada
          content:
            application/json:
              schema:
                $ref: '#/components/schemas/PaymentOrderResponse'
        '400':
          $ref: '#/components/responses/BadRequest'
        '422':
          $ref: '#/components/responses/UnprocessableEntity'
```

## Ruim: endpoint sem versionamento, sem estrutura de erro e com verbo no path
```yaml
paths:
  /createPayment:
    post:
      responses:
        '200':
          description: OK
```

# Escalation

- Breaking change inevitável → escalar para tech lead e notificar consumidores
- Exposição de dados sensíveis em response → escalar para time de segurança
- Mudança em API pública/parceiros → escalar para arquiteto e gestão de API

# Referências

- `.github/instructions/api-standards.md`
- `.github/instructions/openapi.instructions.md`
- `.github/instructions/documentation-standards.md`
