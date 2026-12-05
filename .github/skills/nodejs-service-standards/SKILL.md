---
name: nodejs-service-standards
description: Aplicar padrões corporativos para serviços Node.js/TypeScript.
category: build
appliesTo: [Node.js, TypeScript]
version: 1.0.0
---

# Objetivo

Aplicar padrões corporativos para serviços Node.js/TypeScript garantindo tipagem segura, estrutura consistente e observabilidade.

# Quando usar

- Na implementação ou revisão de serviços Node.js/TypeScript
- Ao criar novos endpoints, services ou middlewares
- Ao configurar framework (Express, Fastify, NestJS)
- Ao revisar async patterns, error handling ou logging

# Instruções

1. Verifique que o projeto usa TypeScript com `strict: true`
2. Confirme arquitetura em camadas: Routes/Controllers → Services → Repositories
3. Valide input validation via Zod, Joi ou class-validator
4. Verifique error handling global via middleware
5. Confirme estrutura de erro padrão: `{code, message, details, traceId}`
6. Valide logging estruturado (Pino ou Winston) em JSON sem dados sensíveis
7. Verifique testes com Jest + Supertest, cobertura ≥ 90%
8. Confirme ESLint + Prettier configurados e lint no CI
9. Valide Helmet para headers de segurança
10. Verifique graceful shutdown (SIGTERM/SIGINT handling)

# Checklist de verificação

- [ ] TypeScript com `strict: true`
- [ ] Sem uso de `any` (usar `unknown` quando necessário)
- [ ] Input validation em todo endpoint
- [ ] Error handling global via middleware
- [ ] Estrutura de erro padrão (code, message, details, traceId)
- [ ] Logging JSON sem dados sensíveis
- [ ] Testes com cobertura ≥ 90%
- [ ] ESLint + Prettier configurados
- [ ] Helmet habilitado
- [ ] Graceful shutdown implementado
- [ ] Dependências auditadas (`npm audit`)
- [ ] Lock file commitado

# Exemplos

## Bom: service com tipagem e error handling
```typescript
export class PaymentService {
  async process(request: PaymentRequest): Promise<PaymentResponse> {
    const validated = paymentSchema.parse(request);
    const result = await this.repository.save(validated);
    return PaymentResponse.from(result);
  }
}
```

## Ruim: código sem tipagem e sem tratamento de erro
```javascript
// Sem TypeScript, sem validação, sem error handling
app.post('/payment', async (req, res) => {
  const result = await db.insert(req.body); // Input direto no banco!
  res.json(result);
});
```

# Escalation

- Projeto sem TypeScript: [BLOCKING] — migrar para TypeScript
- Sem error handling global: [BLOCKING]
- Uso de `any`: [SUGGESTION] — substituir por tipo adequado
- Sem testes: [BLOCKING]

# Referências

- `.github/instructions/nodejs.instructions.md`
- `.github/instructions/api-standards.md`
- `.github/instructions/testing-strategy.md`
- `.github/instructions/quality-gates.md`
