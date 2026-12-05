---
name: threat-model-lite
description: Realizar análise leve de ameaças para orientar decisões seguras.
category: design
appliesTo: [Java, Node.js, Python]
version: 1.0.0
---

# Objetivo

Realizar análise simplificada de ameaças usando STRIDE para identificar riscos de segurança em novas funcionalidades ou mudanças arquiteturais, orientando mitigações proporcionais ao risco e evitando exposição de vulnerabilidades em produção.

# Quando usar

- Ao projetar funcionalidade que envolve autenticação ou autorização
- Ao integrar com serviço externo ou API de terceiros
- Ao manipular dados sensíveis (PCI, PII, credenciais)
- Ao expor novo endpoint público ou alterar superfície de ataque
- Ao introduzir novo fluxo de dados entre sistemas ou zonas de confiança

# Instruções

1. Desenhe o **fluxo de dados** da funcionalidade identificando: atores, serviços, datastores e comunicação entre eles
2. Identifique **trust boundaries** (fronteiras de confiança): internet → API Gateway → serviço → banco de dados
3. Para cada componente e fluxo, aplique **STRIDE** simplificado:
   - **S**poofing (Falsificação): o ator pode se passar por outro? → Mitigação: autenticação forte (OAuth2/OIDC, mTLS)
   - **T**ampering (Adulteração): dados podem ser alterados em trânsito ou em repouso? → Mitigação: TLS, assinatura, integridade
   - **R**epudiation (Repúdio): ações podem ser negadas? → Mitigação: audit log, timestamp, correlationId
   - **I**nformation Disclosure (Divulgação): dados sensíveis podem vazar? → Mitigação: encryption, masking, access control
   - **D**enial of Service (Negação de Serviço): serviço pode ser sobrecarregado? → Mitigação: rate limiting, throttling, bulkhead
   - **E**levation of Privilege (Elevação de Privilégio): usuário pode acessar recurso não autorizado? → Mitigação: RBAC, principle of least privilege
4. Classifique cada ameaça por **risco** (probabilidade × impacto): Alto, Médio, Baixo
5. Defina **mitigação** para cada ameaça de risco Alto e Médio
6. Documente ameaças aceitas (risco Baixo) com justificativa
7. Identifique se dados PCI/PII estão no fluxo — se sim, referencie controles PCI obrigatórios
8. Valide se mitigações estão implementadas ou planejadas no backlog
9. Determine se a análise é suficiente ou se um threat model completo é necessário
10. Registre resultado em documento ou ADR vinculado à funcionalidade

# Checklist de verificação

- [ ] Fluxo de dados desenhado com todos os componentes
- [ ] Trust boundaries identificadas
- [ ] STRIDE aplicado em cada componente/fluxo
- [ ] Ameaças classificadas por risco (Alto/Médio/Baixo)
- [ ] Mitigações definidas para riscos Alto e Médio
- [ ] Dados sensíveis (PCI/PII) identificados e protegidos
- [ ] Autenticação e autorização validadas em cada trust boundary
- [ ] Audit log cobre ações críticas (não repúdio)
- [ ] Rate limiting em endpoints públicos
- [ ] Resultado documentado e vinculado ao ticket

# Exemplos

## Bom: análise STRIDE de endpoint de pagamento
```markdown
## Threat Model Lite — POST /v1/payments

### Fluxo: Cliente → API Gateway → Payment Service → Payment Gateway (externo) → Database

### Trust Boundaries:
1. Internet → API Gateway (TLS, OAuth2)
2. API Gateway → Payment Service (mTLS, rede interna)
3. Payment Service → Payment Gateway (mTLS, API key rotacionada)

### Ameaças STRIDE:
| Categoria | Ameaça | Risco | Mitigação |
|-----------|--------|-------|-----------|
| Spoofing | Token forjado | Alto | Validação JWT (signature, exp, aud, iss) |
| Tampering | Valor alterado em trânsito | Alto | TLS + assinatura HMAC do payload |
| Repudiation | Transação negada | Alto | Audit log com timestamp e correlationId |
| Info Disclosure | PAN em logs | Alto | Masking de dados PCI, log sanitizado |
| DoS | Flood de requisições | Médio | Rate limiting 100 req/min por client |
| Elevation | Acesso a pagamento de outro usuário | Alto | Validação de ownership por userId |
```

## Ruim: análise superficial sem STRIDE e sem mitigações
```markdown
## Segurança
- Usar HTTPS
- Colocar autenticação
```

# Escalation

- Dados PCI/PII no fluxo sem controles implementados → escalar para time de segurança
- Ameaça de risco Alto sem mitigação viável → escalar para arquiteto e security champion
- Funcionalidade com superfície de ataque grande (>5 trust boundaries) → solicitar threat model completo

# Referências

- `.github/instructions/secure-coding.md`
- `.github/instructions/guardrails.md`
- `.github/instructions/pci-data-handling.instructions.md`
