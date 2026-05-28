---
name: fortify-remediation
description: Guiar remediação de findings Fortify (SAST e SCA) de forma eficiente e rastreável.
category: security
appliesTo: [Java, Node.js, Python]
version: 1.0.0
---

# Objetivo

Guiar a remediação de findings Fortify garantindo correções eficazes, documentadas e dentro dos SLAs corporativos.

# Quando usar

- Ao receber relatório Fortify com findings de severidade crítica, alta ou média
- Ao avaliar se um finding é falso positivo
- Ao priorizar remediação de múltiplos findings
- Ao documentar supressões de falsos positivos

# Instruções

1. Classifique cada finding por severidade e categoria (SAST vs SCA)
2. Priorize pela severidade: crítica primeiro, depois alta, depois média
3. Para cada finding, identifique a causa raiz (não apenas o sintoma)
4. Aplique a correção seguindo as práticas de `.github/instructions/secure-coding.md`
5. Adicione testes que validem a correção (teste de regressão)
6. Para falsos positivos: documente justificativa técnica
7. Submeta supressões de falso positivo para aprovação DevSecOps
8. Execute novo scan para confirmar que o finding foi resolvido
9. Atualize tracking (issue no tracker com link para finding e correção)
10. Para SCA: avalie atualização vs workaround vs substituição da dependência

# Checklist de verificação

- [ ] Todos os findings C/H/M identificados e priorizados
- [ ] Causa raiz identificada para cada finding
- [ ] Correção aplicada (não apenas supressão)
- [ ] Teste de regressão adicionado para cada correção
- [ ] Falsos positivos documentados com justificativa
- [ ] Supressões aprovadas por DevSecOps
- [ ] Novo scan executado confirmando resolução
- [ ] SLA respeitado (crítica=24h, alta=72h, média=1 semana)
- [ ] Issue de tracking atualizada

# Exemplos

## Bom: remediação de SQL Injection
```java
// Antes (vulnerável)
String sql = "SELECT * FROM users WHERE id = " + userId;

// Depois (corrigido)
String sql = "SELECT * FROM users WHERE id = ?";
PreparedStatement stmt = conn.prepareStatement(sql);
stmt.setLong(1, userId);
```

## Ruim: supressão sem justificativa
```java
// Suprimido sem análise — NÃO FAZER!
@SuppressWarnings("fortify:sql_injection")
public List<User> findByName(String name) { ... }
```

# Escalation

- Finding crítico não corrigido em 24h: escalar para Engineering Manager + DevSecOps
- Mais de 10 findings C/H/M simultâneos: escalar para Engineering Enablement
- Dependência sem versão corrigida disponível: escalar para Architecture
- Desacordo sobre falso positivo: DevSecOps tem decisão final

# Referências

- `.github/instructions/fortify.instructions.md` — guia completo de interpretação
- `.github/instructions/secure-coding.md` — OWASP Top 10 e práticas
- `.github/instructions/quality-gates.md` — SLAs e metas Fortify
- `.github/instructions/guardrails.md` — GR-SEC-02
- `governance/exception-process.md` — processo de exceção
