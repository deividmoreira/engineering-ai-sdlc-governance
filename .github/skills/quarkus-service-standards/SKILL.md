---
name: quarkus-service-standards
description: Aplicar padrões corporativos para serviços Quarkus.
category: build
appliesTo: [Java, Quarkus]
version: 1.0.0
---

# Objetivo

Aplicar padrões corporativos para serviços Quarkus 3.x garantindo estrutura consistente, segurança e observabilidade.

# Quando usar

- Na implementação ou revisão de serviços Quarkus
- Ao criar endpoints, services ou configurações CDI
- Ao configurar health checks, métricas ou tracing
- Ao avaliar uso de reactive/imperative

# Instruções

1. Verifique arquitetura: Resource (JAX-RS) → Service (CDI) → Repository (Panache)
2. Confirme CDI scoping adequado: `@ApplicationScoped` preferível sobre `@Singleton`
3. Valide DTOs separados para API — nunca expor entidades Panache
4. Verifique SmallRye Health para health checks
5. Confirme SmallRye Metrics ou Micrometer para métricas Prometheus
6. Valide OpenTelemetry para distributed tracing
7. Verifique SmallRye JWT para autenticação + `@RolesAllowed`
8. Confirme logging JSON em produção sem dados sensíveis
9. Valide testes: `@QuarkusTest` para integração, puros para lógica
10. Verifique compatibilidade com native build quando aplicável

# Checklist de verificação

- [ ] Arquitetura em camadas respeitada (Resource → Service → Repository)
- [ ] CDI scoping adequado (`@ApplicationScoped`)
- [ ] DTOs para entrada/saída
- [ ] SmallRye Health configurado
- [ ] Métricas Prometheus expostas
- [ ] SmallRye JWT com `@RolesAllowed`
- [ ] Input validation via Bean Validation
- [ ] Logging JSON sem dados sensíveis
- [ ] Cobertura ≥ 90%
- [ ] Configurações externalizadas (profiles: %dev, %test, %prod)
- [ ] Native build compatível (se aplicável)

# Exemplos

## Bom: resource com validação e auth
```java
@Path("/v1/payments")
@ApplicationScoped
public class PaymentResource {
    @Inject PaymentService service;

    @POST
    @RolesAllowed("payment-write")
    public Response create(@Valid PaymentRequest request) {
        var result = service.process(request);
        return Response.status(Status.CREATED).entity(result).build();
    }
}
```

## Ruim: resource sem auth e com entidade exposta
```java
@Path("/payment")
public class PaymentResource {
    @POST
    public PaymentEntity create(PaymentEntity entity) {
        return PaymentEntity.persist(entity);  // Sem auth, entidade exposta
    }
}
```

# Escalation

- Sem autenticação em endpoints: escalar para security agent
- Sem health checks: [BLOCKING]
- Incompatibilidade com native build: [SUGGESTION] documentar via ADR

# Referências

- `.github/instructions/quarkus.instructions.md`
- `.github/instructions/java.instructions.md`
- `.github/instructions/api-standards.md`
- `.github/instructions/testing-strategy.md`
