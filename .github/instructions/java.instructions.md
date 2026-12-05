---
applyTo: "**/*.java"
---

# Java Instructions

Use estas instruções quando a mudança tocar código Java.

## Objetivo

Padronizar decisões e respostas do agente para código Java. Versões suportadas: Java 17 e Java 21 (21 recomendado).

## Diretrizes

### Linguagem e estilo
- Use Java 17+ features: records para DTOs imutáveis, sealed classes para hierarquias fechadas, pattern matching para instanceof
- Prefira `Optional<T>` ao invés de retornar `null` — nunca passe `Optional` como parâmetro
- Use `var` para variáveis locais quando o tipo é óbvio pelo contexto
- Naming: classes em PascalCase, métodos e variáveis em camelCase, constantes em UPPER_SNAKE_CASE
- Pacotes em lowercase sem underscores: `com.empresa.servico.dominio`

### Null safety
- Assuma que parâmetros de métodos públicos podem ser null — valide na entrada
- Use `@NonNull` / `@Nullable` para documentar contratos
- Prefira coleções vazias (`List.of()`, `Collections.emptyList()`) ao invés de `null`
- Use `Objects.requireNonNull()` em construtores para fail-fast

### Estrutura de código
- Máximo 300 linhas por classe, 30 linhas por método (diretriz)
- Complexidade ciclomática ≤ 10 por método (enforcement via SonarQube)
- Prefira composição sobre herança
- Evite classes utilitárias com métodos estáticos — prefira injeção de dependência

### Error handling
- Use exceções checked apenas para erros recuperáveis pelo chamador
- Crie exceções de domínio (ex: `PaymentNotFoundException`) ao invés de usar exceções genéricas
- Nunca capture `Exception` ou `Throwable` genericamente — seja específico
- Nunca engula exceções (catch vazio) — pelo menos logue em nível WARN

### Dependências
- Prefira bibliotecas corporativas aprovadas
- Uma biblioteca para cada propósito — não duplicar funcionalidade
- Verifique CVEs antes de adicionar nova dependência
- Use dependency management (BOM) para versões consistentes

### Logging
- Use SLF4J como facade — nunca `System.out.println()`
- **Formato JSON single-line** obrigatório em produção (compatível Splunk Universal Forwarder)
- Log estruturado com context (traceId, userId sem PII)
- Nunca logar dados sensíveis (PII, PCI, tokens, senhas)
- Níveis: ERROR (impacto ao usuário), WARN (anômalo recuperável), INFO (evento de negócio), DEBUG (detalhe técnico)
- **MDC obrigatório**: `traceId`, `spanId`, `service`, `environment`, `dt.trace_id` (Dynatrace OneAgent)
- Taxonomia de eventos: usar `event.category` (application|security|audit|performance) e `event.action` (ex: `payment.processed`)
- Sanitizar input antes de logar — prevenir Log Forging (CWE-117): remover `\n`, `\r`, caracteres de controle
- Tamanho máximo por evento: 10 KB (Splunk trunca eventos maiores)
- Referência completa: `.github/instructions/observability.md` seções Splunk e Dynatrace

### Performance
- Use streams para coleções, mas evite streams aninhados complexos
- Prefira `StringBuilder` para concatenação em loops
- Evite autoboxing desnecessário em hot paths
- Use lazy initialization para objetos pesados

## Standards aplicáveis
- `.github/instructions/secure-coding.md` — práticas de segurança
- `.github/instructions/testing-strategy.md` — estratégia de testes (JUnit 5 + Mockito)
- `.github/instructions/quality-gates.md` — metas de qualidade
- `.github/instructions/observability.md` — padrões de logging e métricas
