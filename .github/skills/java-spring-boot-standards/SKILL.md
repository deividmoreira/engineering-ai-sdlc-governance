---
name: java-spring-boot-standards
description: Aplicar padrões corporativos para serviços Java Spring Boot.
category: build
appliesTo: [Java, Spring Boot]
version: 1.0.0
---

# Objetivo

Aplicar padrões corporativos para serviços Java Spring Boot 3.x, garantindo estrutura consistente, segurança e testabilidade.

# Quando usar

- Na implementação ou revisão de serviços Java Spring Boot
- Ao criar novos endpoints, services ou repositories
- Ao configurar spring security, actuator ou profiles
- Ao revisar exception handling ou logging

# Instruções

1. Verifique arquitetura em camadas: Controller → Service → Repository
2. Confirme que controllers não contêm lógica de negócio (apenas orquestração HTTP)
3. Valide DTOs separados para entrada/saída — nunca expor entidades JPA
4. Verifique exception handling via `@RestControllerAdvice` com erro padrão `{code, message, details, traceId}`
5. Confirme validação de input via Bean Validation (`@Valid`)
6. Valide Spring Security configurado: auth/authz explícitos, CORS restritivo
7. Verifique Actuator habilitado com health, metrics, prometheus
8. Confirme logging via SLF4J em formato JSON, sem dados sensíveis
9. Valide testes: `@WebMvcTest` para controllers, `@DataJpaTest` para repos, unitários puros para services
10. Verifique configuração externalizada via `@ConfigurationProperties`

# Checklist de verificação

- [ ] Arquitetura em camadas respeitada (Controller → Service → Repository)
- [ ] DTOs para entrada/saída (nunca entidade JPA na API)
- [ ] `@RestControllerAdvice` com estrutura de erro padrão
- [ ] Validação via `@Valid` + Bean Validation
- [ ] Spring Security configurado (auth/authz explícitos)
- [ ] Actuator + Micrometer para métricas Prometheus
- [ ] Health checks customizados para dependências críticas
- [ ] Logging SLF4J + JSON — sem dados sensíveis
- [ ] Testes com cobertura ≥ 90%
- [ ] Configurações externalizadas (nunca hardcoded)
- [ ] Graceful shutdown habilitado

# Exemplos

## Bom: controller com validação e exception handling
```java
@RestController
@RequestMapping("/v1/payments")
public class PaymentController {
    @PostMapping
    public ResponseEntity<PaymentResponse> create(@Valid @RequestBody PaymentRequest request) {
        var payment = paymentService.process(request);
        return ResponseEntity.status(HttpStatus.CREATED).body(payment);
    }
}
```

## Ruim: controller com lógica de negócio e entidade exposta
```java
@RestController
public class PaymentController {
    @PostMapping("/payment")
    public PaymentEntity create(@RequestBody PaymentEntity entity) {
        // Lógica de negócio no controller!
        if (entity.getAmount() > 1000) { entity.setStatus("REVIEW"); }
        return repo.save(entity);  // Entidade JPA exposta!
    }
}
```

# Escalation

- Entidade JPA exposta na API: [BLOCKING]
- Sem exception handling global: [BLOCKING]
- Sem Spring Security: escalar para security agent
- Sem Actuator: [SUGGESTION] — adicionar para observabilidade

# Referências

- `.github/instructions/springboot.instructions.md`
- `.github/instructions/java.instructions.md`
- `.github/instructions/api-standards.md`
- `.github/instructions/testing-strategy.md`
- `.github/instructions/quality-gates.md`
