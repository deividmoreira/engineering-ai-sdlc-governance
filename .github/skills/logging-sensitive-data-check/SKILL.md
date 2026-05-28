---
name: logging-sensitive-data-check
description: Prevenir vazamento de dados sensíveis em logs e mensagens de erro.
category: security
appliesTo: [Java, Node.js, Python]
version: 1.0.0
---

# Objetivo

Prevenir vazamento de dados sensíveis (PCI, PII, credenciais) em logs, mensagens de erro, tracing e respostas de API, garantindo conformidade com PCI-DSS, LGPD e políticas internas de segurança.

# Quando usar

- Ao revisar código que adiciona ou modifica logging
- Ao revisar tratamento de exceções e mensagens de erro
- Ao configurar tracing distribuído
- Ao revisar output de APIs que retornam dados de usuário
- Em auditoria de conformidade PCI/LGPD

# Instruções

1. Identifique **campos sensíveis** que NUNCA devem aparecer em logs:
   - **PCI**: PAN (número do cartão), CVV, data de validade, trilha magnética
   - **PII**: CPF, RG, data de nascimento, endereço completo
   - **Credenciais**: password, token, API key, secret, certificate private key
   - **Headers**: Authorization, Cookie, Set-Cookie
   - **Sessão**: sessionId, refresh token
2. Verifique que logs usam **masking** para campos sensíveis quando necessário:
   - PAN: `****-****-****-1234` (mostrar apenas últimos 4 dígitos)
   - CPF: `***.***.***-12`
   - Email: `u***@domain.com`
3. Aplique **regex de detecção** em code review:
   - `\b\d{13,19}\b` → possível PAN
   - `\b\d{3}\.\d{3}\.\d{3}-\d{2}\b` → CPF
   - `(password|senha|secret|token|api[_-]?key)\s*[:=]` → credencial
   - `[Aa]uthorization\s*[:=]` → header de autorização
4. Verifique que **exceções não exposes** stack traces com dados sensíveis ao cliente
5. Confirme que **logs de request/response** filtram body com dados sensíveis
6. Valide que **toString()** de entidades não inclui campos sensíveis
7. Verifique configuração de **log level** em produção (INFO, não DEBUG)
8. Confirme que ferramentas de tracing (Jaeger, Zipkin) não propagam dados sensíveis em spans

# Checklist de verificação

- [ ] Nenhum PAN, CVV ou trilha em logs
- [ ] CPF e dados PII mascarados
- [ ] Passwords, tokens e keys ausentes de logs
- [ ] Header Authorization não logado
- [ ] toString() de entidades não expõe dados sensíveis
- [ ] Stack traces não vazam para resposta do cliente
- [ ] Request/response logging filtra body sensível
- [ ] Log level em produção = INFO (não DEBUG)
- [ ] Tracing não propaga dados sensíveis
- [ ] Regex de detecção aplicada no review

# Exemplos

## Bom: logging sem dados sensíveis
```java
log.info("Pagamento processado: orderId={}, status={}, last4={}",
    order.getId(), order.getStatus(), maskPan(order.getCardNumber()));

private String maskPan(String pan) {
    if (pan == null || pan.length() < 4) return "****";
    return "****-****-****-" + pan.substring(pan.length() - 4);
}
```

## Ruim: logging com dados sensíveis expostos
```java
log.info("Pagamento: card={}, cvv={}, cpf={}",
    order.getCardNumber(), order.getCvv(), customer.getCpf());

log.debug("Request headers: {}", request.getHeaders()); // inclui Authorization
```

# Escalation

- PAN ou CVV detectado em logs de produção → incidente de segurança PCI, ação imediata
- Credenciais em logs → rotação imediata do secret, notificar security
- Dados PII em tracing → limpar spans e corrigir propagação

# Referências

- `.github/instructions/guardrails.md` (GR-SEC-03, GR-OPS-07)
- `.github/instructions/observability.md` — seções Splunk, Dynatrace e Correlação (formato de logs padronizado)
- `.github/skills/structured-logging-.github/instructions/` — skill complementar de validação de formato e campos
- `.github/instructions/pci-data-handling.instructions.md`
- `.github/instructions/secure-coding.md`
