---
name: secret-exposure-check
description: Verificar riscos de exposição de segredos em código e configuração.
category: security
appliesTo: [Java, Node.js, Python]
version: 1.0.0
---

# Objetivo

Verificar e prevenir exposição de segredos (API keys, tokens, senhas, certificados, connection strings) em código-fonte, configurações, pipelines e histórico Git, garantindo que credenciais sejam gerenciadas via vault e nunca hardcoded.

# Quando usar

- Ao revisar código em pull request (especialmente arquivos de configuração)
- Ao configurar pipeline CI/CD com variáveis de ambiente
- Ao criar novo repositório (validar .gitignore)
- Ao integrar com serviço externo que requer credencial
- Em auditoria periódica de segurança

# Instruções

1. Busque **padrões de detecção** no código e configurações:
   - API keys: `[A-Za-z0-9]{32,}` em variáveis como `api_key`, `apiKey`, `API_KEY`
   - Tokens JWT/Bearer: `eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+`
   - Passwords: `(password|passwd|pwd|senha)\s*[:=]\s*["'][^"']+["']`
   - AWS keys: `AKIA[0-9A-Z]{16}`
   - Connection strings: `(jdbc|mongodb|redis|amqp)://[^\s]+`
   - Chaves privadas: `-----BEGIN (RSA |EC )?PRIVATE KEY-----`
   - Tokens genéricos: `(token|secret|key)\s*[:=]\s*["'][^"']{8,}["']`
2. Verifique que `.gitignore` contém entradas obrigatórias:
   - `.env`, `.env.*`, `*.pem`, `*.key`, `*.p12`, `*.jks`
   - `application-local.yml`, `secrets/`, `credentials/`
3. Confirme que segredos são gerenciados via **vault** (HashiCorp Vault, AWS Secrets Manager, K8s Secrets)
4. Valide que variáveis de ambiente no CI/CD estão marcadas como **masked/protected**
5. Verifique que **histórico Git** não contém segredos (se encontrado, rotacionar imediatamente)
6. Confirme que **testes não usam** credenciais reais — usar mocks ou credenciais de ambiente de teste
7. Valide presenca de **pre-commit hook** para detecção de segredos (gitleaks, detect-secrets)
8. Verifique que **Docker images** não embarcam secrets em layers
9. Confirme rotação periódica de credentials (política: a cada 90 dias)
10. Documente procedimento de rotação em caso de exposição

# Checklist de verificação

- [ ] Nenhum secret hardcoded no código
- [ ] .gitignore inclui .env, *.pem, *.key, *.jks
- [ ] Secrets gerenciados via vault
- [ ] Variáveis CI/CD masked/protected
- [ ] Histórico Git limpo (sem secrets)
- [ ] Testes não usam credenciais reais
- [ ] Pre-commit hook configurado (gitleaks)
- [ ] Docker images sem secrets em layers
- [ ] Rotação de credentials a cada 90 dias
- [ ] Procedimento de rotação em caso de exposição documentado

# Exemplos

## Bom: credencial via vault com rotação
```yaml
# application.yml
spring:
  datasource:
    url: ${DB_URL}
    username: ${DB_USERNAME}
    password: ${DB_PASSWORD}

# Secrets injetados via Kubernetes Secret montado do Vault
```

```java
// Uso seguro via injeção de ambiente
@Value("${payment.gateway.api-key}")
private String apiKey; // Valor vem de vault, nunca hardcoded
```

## Ruim: credencial hardcoded no código
```java
private static final String DB_PASSWORD = "Sup3rS3cr3t!";
private static final String API_KEY = "sk-abc123def456ghi789";

String jdbcUrl = "jdbc:postgresql://prod-db:5432/payments?password=Sup3rS3cr3t!";
```

# Escalation

- Secret encontrado em código commitado → rotacionar IMEDIATAMENTE, notificar security
- Secret em histórico Git público → incidente de segurança, rotacionar, reescrever histórico
- Secret em Docker image publicada → revogar, publicar nova imagem, notificar consumidores

# Referências

- `.github/instructions/guardrails.md` (GR-SEC-01)
- `ci-hooks/pre-pr-check.sh`
- `.github/instructions/secure-coding.md`
