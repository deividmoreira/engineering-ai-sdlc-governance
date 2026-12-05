---
name: secure-coding-java
description: Reforçar práticas de codificação segura em Java.
category: build
appliesTo: [Java, Spring Boot, Quarkus]
version: 1.0.0
---

# Objetivo

Reforçar práticas de codificação segura em Java alinhadas com OWASP Top 10 e políticas Fortify.

# Quando usar

- Durante implementação, revisão de código e refatoração de componentes Java
- Ao tratar dados de entrada do usuário
- Ao implementar autenticação, autorização ou criptografia
- Ao revisar findings Fortify

# Instruções

1. Valide todas as entradas do usuário no boundary (controller/resource)
2. Use queries parametrizadas — nunca concatenar strings em SQL
3. Sanitize output para prevenir XSS (encoding HTML, JSON)
4. Verifique auth/authz explícitos em toda operação
5. Use `SecureRandom` ao invés de `java.util.Random` para fins de segurança
6. Nunca logar dados sensíveis (PII, PCI, tokens, senhas)
7. Trate exceções sem expor stack trace ao consumidor
8. Use try-with-resources para fechar streams/connections
9. Evite desserialização de dados não confiáveis
10. Verifique dependências contra CVEs

# Checklist de verificação

- [ ] Input validation em todo boundary (Bean Validation `@Valid`)
- [ ] Queries parametrizadas (PreparedStatement, JPA named params)
- [ ] Output encoding para contexto (HTML, JSON, URL)
- [ ] Auth/authz explícitos em toda operação
- [ ] `SecureRandom` para randomização de segurança
- [ ] Nenhum dado sensível em logs (PII, PCI, tokens)
- [ ] Stack trace não exposto na resposta HTTP
- [ ] try-with-resources para I/O
- [ ] Sem desserialização de dados não confiáveis
- [ ] Sem secrets hardcoded
- [ ] Dependências verificadas contra CVEs
- [ ] Criptografia: AES-256, bcrypt para senhas, TLS 1.2+

# Exemplos

## Bom: query parametrizada
```java
String sql = "SELECT * FROM users WHERE email = ?";
PreparedStatement stmt = conn.prepareStatement(sql);
stmt.setString(1, email);
```

## Ruim: SQL injection via concatenação
```java
String sql = "SELECT * FROM users WHERE email = '" + email + "'";
Statement stmt = conn.createStatement();
stmt.executeQuery(sql);  // Vulnerável a SQL injection!
```

## Bom: logging seguro
```java
log.info("Pagamento processado para pedido={}", orderId);
```

## Ruim: logging de dados sensíveis
```java
log.info("Pagamento com cartão={} valor={}", cardNumber, amount);  // PCI violation!
```

# Escalation

- SQL injection detectada: [BLOCKING] — corrigir imediatamente
- Dados sensíveis em log: [BLOCKING] — violar GR-SEC-03
- Secret hardcoded: [BLOCKING] — violar GR-SEC-01
- Desserialização insegura: [BLOCKING] — escalar para security agent

# Referências

- `.github/instructions/secure-coding.md` — OWASP Top 10 completo
- `.github/instructions/guardrails.md` — GR-SEC-01 a GR-SEC-05
- `.github/instructions/fortify.instructions.md` — remediação Fortify
- `.github/instructions/java.instructions.md` — padrões Java
