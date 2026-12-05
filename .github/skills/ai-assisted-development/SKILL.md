---
name: ai-assisted-development
description: Guia de desenvolvimento assistido por IA — prompts seguros, revisão obrigatória e prevenção de complacência.
category: build
appliesTo: [Java, Node.js, Python, React, Angular, Flutter, Multi-stack]
version: 1.0.0
---

# Objetivo

Garantir que o desenvolvimento assistido por IA seja feito de forma segura, auditável e sem complacência — o desenvolvedor compreende e assume responsabilidade por todo código aceito, independente da origem.

# Quando usar

- Ao usar GitHub Copilot, Copilot Chat ou Copilot Agents para gerar código
- Ao revisar um PR que contém código AI-assistido
- Ao onboarding de novo desenvolvedor que usará IA no time
- Ao detectar aceitação de código AI sem revisão adequada (anti-padrão)
- Ao avaliar se determinado contexto é seguro para uso de IA

# Instruções

## 1. Verificar o contexto antes de usar IA

Antes de abrir o Copilot inline ou o Chat, verificar:

1. **Não há arquivo sensível aberto** — fechar arquivos `.env`, `*-secrets.*`, arquivos com PANs, logs de produção
2. **Verificar nível de criticidade do contexto** (ver `.github/instructions/ai-usage-policy.md`):
   - L1 (padrão): livre uso com revisão normal
   - L2 (sensível): auth, infra, lógica financeira — usar checklist L2
   - L3 (crítico): PCI DSS in-scope — apenas assistência explicativa, não geração
3. **Confirmar que a ferramenta é aprovada** — verificar catálogo em `governance/ai-governance.md`

## 2. Estruturar prompts seguros

```
❌ Prompt inseguro:
"Esse é meu código de produção com PANs [cola código real]. Corrija o bug."

✅ Prompt seguro:
"Tenho uma função de tokenização com o seguinte comportamento esperado [descreve sem dados reais].
 Há um bug na condição de retorno. A stack é Java 17 + Spring Boot 3.x."
```

**Template de prompt seguro**:
```
Contexto: [tecnologia + versão, ex: "Java 17 / Spring Boot 3.2"]
Objetivo: [o que quer que o código faça]
Restrições: [padrões a seguir, ex: "usar padrões de .github/instructions/springboot.instructions.md"]
Dados: [usar apenas dados mockados/sintéticos]
```

## 3. Revisar código gerado antes de aceitar

Para **cada** trecho de código aceito do AI:

1. **Leitura ativa** — ler linha a linha, não apenas "parece certo visualmente"
2. **Executar mentalmente** — verificar o fluxo: entradas → processamento → saída
3. **Checar dependências** — AI pode adicionar imports de bibliotecas custosas ou não aprovadas
4. **Checar hardcodes** — verificar se há:
   - Secrets / tokens hardcoded
   - Cores hex em vez de design tokens (para frontend)
   - URLs de ambiente hardcoded
   - Valores mágicos sem constante nomeada
5. **Checar segurança superficial** — SQL concatenado, entrada sem validação, logging de dados sensíveis
6. **Rodar os testes** — não apenas rodar, mas verificar se os testes são significativos

## 4. Escrever ou validar os testes

IA tende a gerar testes que:
- Verificam o output do próprio código AI (circular)
- Testam happy path apenas
- Fazem mock de tudo, não testando lógica real

Verificar:
- [ ] Testes cobrem casos de borda e cenários de erro
- [ ] Mocks estão no lugar certo (não mockando a lógica sendo testada)
- [ ] Assertions são significativas (não apenas `assertNotNull`)
- [ ] Cobertura ≥ 90% da lógica nova

## 5. Verificar anti-padrões comuns por stack

### Java
- AI gera `@SuppressWarnings("unchecked")` — investigar antes de aceitar
- AI gera `// TODO` ou `// FIXME` — não deixar em código commitado
- AI pode omitir tratamento de exceções checked em código Spring

### TypeScript / React / Angular
- AI tende a adicionar `any` em tipos — nunca aceitar `any`
- AI gera `style={{ color: '#FF6600' }}` em vez de token — hook captura isso
- AI pode adicionar dependências desnecessárias ao `useEffect`

### Python
- AI gera SQL raw com f-strings — violação de GR-SEC (injection) — usar ORM sempre
- AI pode omitir validação Pydantic em endpoints FastAPI
- AI gera `except Exception: pass` — nunca aceitar

### Flutter / Dart
- AI gera `Color(0xFFFF6600)` em vez de token — hook de design-token captura
- AI gera `setState` em arquitetura Riverpod — inconsistência arquitetural
- AI pode omitir `const` em widgets estáticos — perda de performance

# Checklist de verificação

**Antes de usar IA:**
- [ ] Contexto não contém dados PCI/PII/secrets
- [ ] Ferramenta é do catálogo aprovado
- [ ] Nível de criticidade identificado (L1/L2/L3)

**Ao aceitar código AI:**
- [ ] Li cada linha e entendo o que faz
- [ ] Não há imports de bibliotecas não aprovadas
- [ ] Não há hardcodes (secrets, hex colors, URLs)
- [ ] Sem anti-padrões de segurança (SQL injection, log de PII)
- [ ] Se L2: checklist L2 de `.github/instructions/ai-usage-policy.md` completo

**Testes:**
- [ ] Rodei e passei os testes
- [ ] Testes cobrem lógica nova, não apenas aceitam o output AI
- [ ] Cobertura ≥ 90% na lógica modificada

**No MR:**
- [ ] Descrição menciona uso de AI e nível de revisão
- [ ] Se L2: 2 revisores humanos seniors assinalados

# Exemplos

## Bom: prompt seguro com contexto estruturado

```
Contexto: Java 17, Spring Boot 3.2, JPA/Hibernate
Objetivo: Implementar soft delete em entidade Payment com auditoria de `deleted_at`
Restrições: Usar anotações JPA padrão, sem biblioteca extra
Dados: Entidade tem campos id (UUID), amount (BigDecimal), status (Enum), createdAt (Instant)

"Como implementar soft delete nessa entidade seguindo o padrão acima?"
```

## Ruim: aceitar testes gerados por AI sem revisão

```java
// AI gerou este teste — parece razoável mas não testa nada real:
@Test
void shouldCreatePayment() {
    PaymentService service = mock(PaymentService.class);
    when(service.create(any())).thenReturn(new Payment()); // mock retorna mock
    Payment result = service.create(new PaymentDTO());     // chama o mock
    assertNotNull(result);                                  // mock nunca é null
    // Cobertura: 0 da lógica real
}
```

## Bom: revisar e corrigir teste AI para ter valor real

```java
@Test
void shouldCreatePaymentWithCorrectStatus() {
    // Usa implementação real, não mock
    PaymentDTO dto = new PaymentDTO(new BigDecimal("100.00"), Currency.BRL);
    Payment result = paymentService.create(dto); // serviço real
    
    assertThat(result.getStatus()).isEqualTo(PaymentStatus.PENDING);
    assertThat(result.getAmount()).isEqualByComparingTo(dto.getAmount());
    assertThat(result.getId()).isNotNull();
}
```

# Escalation

- Código AI em domínio L3 (PCI in-scope): bloquear MR, escalar para DevSecOps
- AI tool fora do catálogo detectada no time: reportar para Engineering Enablement
- Developer aceitando código sem revisão sistematicamente: coaching pelo tech lead
- Vazamento de dados via prompt confirmado ou suspeito: acionar Security Incident Response

# Referências

- `governance/ai-governance.md` — política completa de IA
- `.github/instructions/ai-usage-policy.md` — regras técnicas por stack
- `.github/instructions/guardrails.md` — GR-AI-01 a GR-AI-04
- `.github/instructions/secure-coding.md` — práticas de codificação segura
- `governance/metrics-framework.md` — métricas de AI usage
- ThoughtWorks Radar Vol.33: "Complacency with AI-generated code"
- DORA AI Capabilities Model 2025: "Clear + communicated AI stance"
