---
name: api-authz-review
description: Revisar mecanismos de autenticação e autorização em APIs.
category: security
appliesTo: [Java, Node.js, Python]
version: 1.0.0
---

# Objetivo

Revisar mecanismos de autenticação (AuthN) e autorização (AuthZ) em APIs, garantindo que todo endpoint tenha controle de acesso adequado, que tokens JWT sejam validados corretamente e que o princípio de menor privilégio seja aplicado.

# Quando usar

- Ao criar novos endpoints de API
- Ao revisar controles de acesso em pull request
- Ao expor endpoint público (justificativa necessária)
- Ao implementar ou modificar fluxo de autenticação
- Ao adicionar nova role ou permissão no sistema

# Instruções

1. Verifique que **todo endpoint** tem autenticação explícita — endpoints públicos devem ter justificativa documentada
2. Valide **JWT**: verifique validação de signature, expiration (`exp`), audience (`aud`), issuer (`iss`) e not-before (`nbf`)
3. Confirme que o token é validado em **toda requisição** (não cacheado sem revalidação)
4. Revise modelo de autorização:
   - **RBAC** (Role-Based): permissões por role (ADMIN, USER, VIEWER)
   - **ABAC** (Attribute-Based): permissões por atributo (departamento, região, ownership)
5. Verifique **scope/role matching** por endpoint:
   - GET (leitura) → role mínima suficiente
   - POST/PUT/DELETE (escrita) → role específica com permissão explícita
6. Confirme **ownership validation**: usuário só acessa recursos próprios (ex: GET /orders/{id} valida userId)
7. Verifique que erros de autenticação/autorização retornam **códigos corretos**:
   - 401 Unauthorized: token ausente ou inválido
   - 403 Forbidden: token válido mas sem permissão
8. Confirme que **respostas de erro não vazam informação** (não diferenciar "usuário não existe" de "senha incorreta")
9. Valide rate limiting em endpoints de autenticação (login, token refresh)
10. Verifique audit log para operações sensíveis (alteração de permissão, acesso a dados críticos)

# Checklist de verificação

- [ ] Todo endpoint tem autenticação explícita
- [ ] Endpoints públicos justificados e documentados
- [ ] JWT validado: signature, exp, aud, iss
- [ ] Modelo AuthZ definido (RBAC ou ABAC)
- [ ] Scope/role match por endpoint
- [ ] Ownership validation implementada
- [ ] 401 vs 403 corretamente aplicados
- [ ] Respostas de erro não vazam informação
- [ ] Rate limiting em endpoints de authn
- [ ] Audit log para operações sensíveis

# Exemplos

## Bom: endpoint com validação de role e ownership
```java
@GetMapping("/v1/orders/{orderId}")
@PreAuthorize("hasAnyRole('USER', 'ADMIN')")
public ResponseEntity<OrderResponse> getOrder(
        @PathVariable String orderId,
        @AuthenticationPrincipal JwtUser user) {
    Order order = orderService.findById(orderId);
    if (!order.getUserId().equals(user.getId()) && !user.hasRole("ADMIN")) {
        throw new ForbiddenException("Acesso negado ao recurso");
    }
    return ResponseEntity.ok(OrderMapper.toResponse(order));
}
```

## Ruim: endpoint sem autenticação e sem validação de ownership
```java
@GetMapping("/v1/orders/{orderId}")
public ResponseEntity<Order> getOrder(@PathVariable String orderId) {
    return ResponseEntity.ok(orderRepository.findById(orderId).get());
}
```

# Escalation

- Endpoint sensível sem autenticação → [BLOCKING] escalar para security champion
- Endpoint público sem justificativa → [BLOCKING] não aprovar PR
- Mudança em modelo de permissões → escalar para arquiteto e time de segurança

# Referências

- `.github/instructions/secure-coding.md` (A01 Broken Access Control, A07 Auth Failures)
- `.github/instructions/guardrails.md`
- `.github/instructions/api-standards.md`
