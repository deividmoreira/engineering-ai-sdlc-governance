---
name: secret-exposure-check
description: Verificar riscos de exposição de segredos em código e configuração.
category: security
appliesTo: [Java, Node.js, Python, SQL, PLSQL, Oracle]
version: 1.1.0
---

# Objetivo

Verificar e prevenir exposição de segredos (API keys, tokens, senhas, certificados, connection strings) em código-fonte, configurações, pipelines e histórico Git, garantindo que credenciais sejam gerenciadas via vault e nunca hardcoded.

# Quando usar

- Ao revisar código em pull request (especialmente arquivos de configuração)
- Ao configurar pipeline CI/CD com variáveis de ambiente
- Ao criar novo repositório (validar .gitignore)
- Ao integrar com serviço externo que requer credencial
- Em auditoria periódica de segurança
- Ao criar/alterar scripts em `scripts/BAN-XXXX/`, packages em `src/package_spec/` e `src/package_body/`, ou configuração Liquibase (`liquibase.properties`, `liquibase.sqlplus.conf`)

# Instruções

1. Busque **padrões de detecção** no código e configurações:
   - API keys: `[A-Za-z0-9]{32,}` em variáveis como `api_key`, `apiKey`, `API_KEY`
   - Tokens JWT/Bearer: `eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+`
   - Passwords: `(password|passwd|pwd|senha)\s*[:=]\s*["'][^"']+["']`
   - AWS keys: `AKIA[0-9A-Z]{16}`
   - Connection strings: `(jdbc|mongodb|redis|amqp)://[^\s]+`
   - Chaves privadas: `-----BEGIN (RSA |EC )?PRIVATE KEY-----`
   - Tokens genéricos: `(token|secret|key)\s*[:=]\s*["'][^"']{8,}["']`
   - **SQL/PL/SQL/Oracle**:
     - Login SQL*Plus/SQLcl embutido: `(sqlplus|sqlcl|sql)\s+[A-Za-z0-9_]+/[^@\s]+@` (ex.: `sqlplus BW3/senha@ORCL`)
     - `CONNECT`/`CONN` com senha: `\b(CONNECT|CONN)\s+[A-Za-z0-9_]+/[^@\s]+`
     - DDL de usuário/role: `IDENTIFIED BY\s+(?!VALUES)[^;\s]+` em `CREATE USER`, `ALTER USER`, `CREATE ROLE`
     - Wallet/keystore: `IDENTIFIED BY VALUES`, `ORACLE_WALLET_PASSWORD`, `WALLET_LOCATION.*PASSWORD`
     - Credencial em `DBMS_CREDENTIAL.CREATE_CREDENTIAL`, `UTL_HTTP.SET_AUTHENTICATION`, `DBMS_CLOUD.CREATE_CREDENTIAL` com literal
     - TNS/EZConnect com credencial: `[A-Za-z0-9_]+/[^@\s]+@//[^\s]+`
2. Verifique que `.gitignore` contém entradas obrigatórias:
   - `.env`, `.env.*`, `*.pem`, `*.key`, `*.p12`, `*.jks`
   - `application-local.yml`, `secrets/`, `credentials/`
   - `liquibase.properties` local, `*.ora` gerado, `tnsnames.ora`, `wallet/`, `cwallet.sso`, `ewallet.p12`, `*.log` de spool (`spool BAN-XXXX.log` pode conter credencial ecoada)
3. Confirme que segredos são gerenciados via **vault** (HashiCorp Vault, AWS Secrets Manager, K8s Secrets)
4. Valide que variáveis de ambiente no CI/CD estão marcadas como **masked/protected**
5. Verifique que **histórico Git** não contém segredos (se encontrado, rotacionar imediatamente)
6. Confirme que **testes não usam** credenciais reais — usar mocks ou credenciais de ambiente de teste
7. Valide presenca de **pre-commit hook** para detecção de segredos (gitleaks, detect-secrets)
8. Verifique que **Docker images** não embarcam secrets em layers
9. Confirme rotação periódica de credentials (política: a cada 90 dias)
10. Documente procedimento de rotação em caso de exposição
11. Para **SQL/PL/SQL/Oracle**, adicionalmente:
    - Scripts de `scripts/BAN-XXXX/` **não** contêm `CONNECT user/senha@db` — a conexão é responsabilidade do executor/CI; o script assume sessão já conectada e usa apenas `ALTER SESSION SET CURRENT_SCHEMA = BW3`
    - `liquibase.properties` e `liquibase.sqlplus.conf` usam placeholders/variáveis de ambiente (`${DB_PASSWORD}`), nunca senha literal
    - Packages não declaram constantes com senha, token ou chave — usar `DBMS_CREDENTIAL`, wallet ou tabela de configuração com valor protegido
    - `spool` não captura saída que ecoe credenciais; evitar `SET ECHO ON` em blocos que manipulem credenciais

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
- [ ] (SQL/PL/SQL) Nenhum `CONNECT`/`sqlplus user/senha@db` em scripts versionados
- [ ] (SQL/PL/SQL) Nenhum `IDENTIFIED BY <literal>` em `CREATE USER`/`ALTER USER`
- [ ] (SQL/PL/SQL) `liquibase.properties` sem senha literal (placeholder ou variável de ambiente)
- [ ] (SQL/PL/SQL) Sem constante PL/SQL contendo senha, token ou chave
- [ ] (SQL/PL/SQL) Sem credencial ou dado sensível em `DBMS_OUTPUT`, `RAISE_APPLICATION_ERROR` ou arquivo de spool
- [ ] (SQL/PL/SQL) `wallet/`, `*.ora` e `*.log` de spool ignorados pelo `.gitignore`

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

## Bom: script PL/SQL sem credencial (padrão bankworks-core)
```sql
-- scripts/BAN-XXXXX/00.setup.sql
-- Conexão é responsabilidade do executor/CI; o script assume sessão autenticada.
ALTER SESSION SET NLS_NUMERIC_CHARACTERS='.,';
ALTER SESSION SET CURRENT_SCHEMA = BW3;
spool BAN-XXXXX.log

@@BAN-XXXXX/01.dmls.sql

spool off
```

```properties
# liquibase/liquibase.properties
url=${DB_URL}
username=${DB_USERNAME}
password=${DB_PASSWORD}
```

## Ruim: credencial embutida em script Oracle
```sql
CONNECT BW3/Sup3rS3cr3t!@PRODDB

CREATE USER BW_APP IDENTIFIED BY "Sup3rS3cr3t!";

CREATE DATABASE LINK CERC_LINK
  CONNECT TO CERC_USER IDENTIFIED BY "C3rcP4ss"
  USING 'PRODDB';
```

```sql
-- src/package_body/BW_EXEMPLO.sql
c_api_key CONSTANT VARCHAR2(64) := 'sk-abc123def456ghi789';

BEGIN
  DBMS_OUTPUT.PUT_LINE('Conectando com senha: ' || c_api_key);
END;
```

# Escalation

- Secret encontrado em código commitado → rotacionar IMEDIATAMENTE, notificar security
- Secret em histórico Git público → incidente de segurança, rotacionar, reescrever histórico
- Secret em Docker image publicada → revogar, publicar nova imagem, notificar consumidores
- Credencial de banco em script versionado → rotacionar a senha do schema com o DBA, revisar `HVE_RELEASE`/logs de spool publicados e notificar security

# Referências

- `.github/instructions/guardrails.md` (GR-SEC-01)
- `ci-hooks/pre-pr-check.sh`
- `.github/instructions/secure-coding.md`
- `.github/instructions/plsql.instructions.md`
- `.github/skills/logging-sensitive-data-check/SKILL.md`
