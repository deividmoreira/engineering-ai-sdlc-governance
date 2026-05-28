---
name: dependency-risk-review
description: Analisar riscos em dependências e bibliotecas externas.
category: security
appliesTo: [Java, Node.js, Python]
version: 1.0.0
---

# Objetivo

Analisar riscos em dependências e bibliotecas externas quanto a vulnerabilidades conhecidas (CVEs), licenciamento e manutenção ativa, garantindo que o projeto não incorpore riscos de segurança, legais ou operacionais.

# Quando usar

- Ao adicionar nova dependência ao projeto
- Ao atualizar versão de dependência existente
- Ao receber alerta de CVE em dependência do projeto
- Ao revisar PR que altera pom.xml, package.json, requirements.txt ou equivalente
- Em auditoria periódica de dependências (mensal)

# Instruções

1. Verifique **CVEs conhecidas** na dependência usando CVSS score:
   - **Crítico (CVSS 9.0-10.0)**: atualizar em 24h
   - **Alto (CVSS 7.0-8.9)**: atualizar em 72h
   - **Médio (CVSS 4.0-6.9)**: atualizar em 1 semana
   - **Baixo (CVSS 0.1-3.9)**: atualizar no próximo ciclo
2. Valide **licença** da dependência:
   - **Permitidas**: Apache 2.0, MIT, BSD — uso livre
   - **Requer revisão**: GPL, LGPL, AGPL — pode exigir open-source do projeto
   - **Proibidas**: licenças proprietárias sem contrato — escalar para jurídico
3. Avalie **saúde do projeto**:
   - Último commit > 12 meses + CVEs abertas = **biblioteca abandonada** → buscar alternativa
   - < 100 stars + mantenedor único = **risco de continuidade**
4. Verifique se a dependência é **transitiva** (indireta) — CVEs em transitivas também devem ser tratadas
5. Confirme que a dependência não duplica funcionalidade já presente no projeto ou framework
6. Valide compatibilidade com a versão do runtime (Java 17/21, Node 20, Python 3.11+)
7. Verifique se Fortify/SCA reporta a dependência como vulnerável
8. Registre justificativa para dependências novas no PR description

# Checklist de verificação

- [ ] CVEs verificadas (CVSS score avaliado)
- [ ] SLA de atualização respeitado (crítico=24h, alto=72h, médio=1sem)
- [ ] Licença compatvel (Apache 2.0, MIT, BSD)
- [ ] Projeto ativo (último commit < 12 meses)
- [ ] Sem duplicação de funcionalidade
- [ ] Compatível com versão do runtime
- [ ] Fortify/SCA limpo para a dependência
- [ ] Justificativa registrada no PR
- [ ] Dependências transitivas verificadas

# Exemplos

## Bom: dependência avaliada com justificativa
```markdown
## Nova dependência: resilience4j-spring-boot3 v2.1.0

- **Justificativa**: Implementar circuit breaker e retry em chamadas externas.
  Spring Boot não oferece isso nativamente.
- **CVEs**: 0 conhecidas (verificado NVD + Snyk)
- **Licença**: Apache 2.0 ✅
- **Saúde**: 5.2k stars, último commit há 2 semanas, 45 contribuidores
- **Alternativa avaliada**: Hystrix (deprecated, não recomendado)
```

## Ruim: dependência adicionada sem avaliação
```xml
<!-- Adicionado para resolver um problema -->
<dependency>
    <groupId>com.unknown</groupId>
    <artifactId>magic-utils</artifactId>
    <version>0.0.3-beta</version>
</dependency>
```

# Escalation

- CVE crítica em dependência em produção → patch imediato (24h), notificar security
- Licença GPL/AGPL → escalar para jurídico antes de adotar
- Biblioteca abandonada em serviço crítico → planejar migração, escalar para arquiteto

# Referências

- `.github/instructions/quality-gates.md` (gates Fortify)
- `.github/instructions/secure-coding.md`
- `.github/instructions/guardrails.md`
