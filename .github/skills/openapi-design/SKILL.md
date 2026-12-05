---
name: openapi-design
description: Projetar APIs seguindo contract-first com OpenAPI 3.0+.
category: design
appliesTo: [Java, Node.js, Python]
version: 1.0.0
---

# Objetivo

Guiar o design de APIs REST seguindo a abordagem contract-first com OpenAPI 3.0+, garantindo consistência, compatibilidade e documentação completa.

# Quando usar

- Ao projetar uma nova API REST
- Ao adicionar endpoints a uma API existente
- Ao revisar spec OpenAPI para completude
- Ao avaliar backward compatibility de mudanças

# Instruções

1. Defina a spec OpenAPI antes de implementar (contract-first quando possível)
2. Verifique info obrigatório: title, version, description
3. Valide naming conventions: endpoints em kebab-case, recursos no plural
4. Confirme versionamento por path prefix (/v1/, /v2/)
5. Valide estrutura de erro padrão com `ErrorResponse` schema
6. Verifique paginação com parâmetros `page` e `size` (max 100)
7. Confirme security scheme declarado (Bearer JWT)
8. Valide que todo endpoint tem operationId único
9. Verifique exemplos para endpoints críticos
10. Valide backward compatibility com versão anterior (se existente)

# Checklist de verificação

- [ ] Spec OpenAPI 3.0+ válida (YAML ou JSON)
- [ ] info.title, info.version, info.description preenchidos
- [ ] Endpoints em kebab-case, recursos no plural
- [ ] Versionamento por path (/v1/)
- [ ] ErrorResponse schema definido em components
- [ ] Paginação com page/size e max 100
- [ ] Security scheme declarado
- [ ] operationId único por endpoint
- [ ] Schemas com `required` explícito
- [ ] Exemplos para endpoints críticos
- [ ] Respostas comuns (401, 403, 500) em components/responses

# Exemplos

## Bom: endpoint bem documentado
```yaml
paths:
  /v1/payments:
    post:
      summary: Criar novo pagamento
      operationId: createPayment
      security:
        - bearerAuth: []
      requestBody:
        required: true
        content:
          application/json:
            schema:
              $ref: '#/components/schemas/PaymentRequest'
      responses:
        '201':
          description: Pagamento criado
          content:
            application/json:
              schema:
                $ref: '#/components/schemas/PaymentResponse'
        '400':
          $ref: '#/components/responses/BadRequest'
        '401':
          $ref: '#/components/responses/Unauthorized'
```

## Ruim: endpoint sem documentação
```yaml
paths:
  /payment:  # Singular, sem versão
    post:
      responses:
        '200':  # Deveria ser 201 para POST
          description: ok
```

# Escalation

- API sem spec OpenAPI: [BLOCKING] — violar GR-OPS-01
- Breaking change sem nova major version: [BLOCKING]
- Sem security scheme: escalar para security agent
- Spec incompleta (endpoints sem operationId): [SUGGESTION]

# Referências

- `.github/instructions/api-standards.md` — padrões completos de API
- `.github/instructions/guardrails.md` — GR-OPS-01
- `.github/instructions/openapi.instructions.md`
- `.github/skills/api-contract-review/SKILL.md`
