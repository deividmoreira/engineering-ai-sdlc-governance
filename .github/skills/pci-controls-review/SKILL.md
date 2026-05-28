---
name: pci-controls-review
description: Aplicar controles mínimos de PCI para dados regulados.
category: security
appliesTo: [Java, Node.js, Python]
version: 1.0.0
---

# Objetivo

Aplicar controles mínimos de PCI-DSS v4 quando a funcionalidade toca dados de cartão, pagamento ou dados regulados, garantindo minimização de escopo, criptografia adequada e rastreabilidade de acesso.

# Quando usar

- Ao desenvolver funcionalidade que manipula dados de cartão (PAN, CVV, validade)
- Ao integrar com gateway de pagamento ou processador
- Ao implementar tokenização ou detokenização
- Ao revisar armazenamento ou transmissão de dados sensíveis PCI
- Ao avaliar se nova funcionalidade entra no escopo PCI

# Instruções

1. Avalie se a funcionalidade está no **escopo PCI** — se toca PAN, CVV, trilha ou dados de autenticação de cartão, está no escopo
2. Aplique **minimização de dados**: não armazene o que não precisa. CVV NUNCA deve ser armazenado após autorização
3. Implemente **tokenização**: substitua PAN por token irreversível o mais cedo possível no fluxo
4. Garanta **criptografia**:
   - Em trânsito: TLS 1.2+ obrigatório (TLS 1.3 recomendado)
   - Em repouso: AES-256 para dados PCI armazenados
   - Chaves de criptografia: rotacionadas periodicamente, armazenadas em vault
5. Implemente **controle de acesso** rigoroso:
   - Principle of Least Privilege — apenas serviços que precisam acessam dados PCI
   - Segmentação de rede entre componentes PCI e não-PCI
6. Configure **audit trail** completo: registre quem acessou, quando, o quê (sem logar o dado em si)
7. Valide que **logs não contêm** PAN, CVV ou dados de autenticação (referência cruzada com logging-sensitive-data-check)
8. Confirme **masking** de PAN em interfaces e relatórios: exibir apenas últimos 4 dígitos
9. Verifique que **testes não usam** dados reais de cartão — apenas dados sintéticos
10. Documente **escopo PCI** da mudança e controles aplicados

# Checklist de verificação

- [ ] Escopo PCI avaliado e documentado
- [ ] CVV não armazenado após autorização
- [ ] PAN tokenizado o mais cedo possível
- [ ] TLS 1.2+ em todas as comunicações
- [ ] AES-256 para dados PCI em repouso
- [ ] Chaves de criptografia em vault com rotação
- [ ] Acesso restrito por least privilege
- [ ] Audit trail configurado
- [ ] Logs livres de PAN/CVV (masking aplicado)
- [ ] Testes usam dados sintéticos (nunca dados reais)

# Exemplos

## Bom: fluxo de pagamento com tokenização e minimização
```java
// PAN tokenizado imediatamente após recebimento
String token = tokenService.tokenize(request.getCardNumber());

// Apenas o token é persistido
Payment payment = Payment.builder()
    .cardToken(token)
    .last4Digits(request.getCardNumber().substring(request.getCardNumber().length() - 4))
    .amount(request.getAmount())
    .build();

paymentRepository.save(payment);

// Log sem dados sensíveis
log.info("Pagamento criado: id={}, token={}, last4={}",
    payment.getId(), token, payment.getLast4Digits());
```

## Ruim: PAN armazenado em texto plano
```java
Payment payment = new Payment();
payment.setCardNumber(request.getCardNumber()); // PAN em texto plano!
payment.setCvv(request.getCvv()); // CVV armazenado!
paymentRepository.save(payment);
log.info("Cartão: {}", request.getCardNumber()); // PAN no log!
```

# Escalation

- PAN armazenado sem criptografia → incidente PCI, ação imediata, notificar CISO
- CVV armazenado após autorização → violação PCI-DSS, escalar para security e compliance
- Dados reais de cartão em ambiente de teste → limpar imediatamente, escalar para DPO
- Dúvida sobre escopo PCI → escalar para time de segurança/compliance

# Referências

- `.github/instructions/pci-data-handling.instructions.md`
- `.github/instructions/secure-coding.md`
- `.github/instructions/guardrails.md`
