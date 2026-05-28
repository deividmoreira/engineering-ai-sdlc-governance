# Secure Coding

## Meta obrigatória

- **Zero vulnerabilidades Fortify de severidade crítica, alta e média** em código promovido a produção
- Referência: `.github/instructions/quality-gates.md` e `.github/instructions/guardrails.md` (GR-SEC-02)

## SLAs de remediação

| Severidade | SLA | Responsável |
|------------|-----|-------------|
| Crítica | 24 horas | Dev owner + DevSecOps |
| Alta | 72 horas | Dev owner |
| Média | 1 semana (5 dias úteis) | Dev owner |
| Baixa | Próximo sprint | Dev owner |
| Informacional | Backlog | Dev owner |

## Mapeamento OWASP Top 10 (2021)

### A01:2021 — Broken Access Control

- Todo endpoint deve ter autenticação e autorização declaradas explicitamente
- Princípio do menor privilégio em roles e permissions
- Validar autorizações no backend — nunca confiar apenas no frontend
- Endpoints públicos devem ser marcados intencionalmente e documentados

### A02:2021 — Cryptographic Failures

- TLS 1.2+ obrigatório para toda comunicação
- Dados sensíveis em repouso criptografados (AES-256)
- Nunca armazenar senhas em texto — usar bcrypt, scrypt ou Argon2
- Certificados gerenciados via vault, nunca em repositório

### A03:2021 — Injection

- Validar e sanitizar todas as entradas do usuário
- Usar queries parametrizadas — nunca concatenar strings em SQL
- Prevenir OS command injection — evitar `Runtime.exec()`, `child_process.exec()`
- Prevenir LDAP injection, XPath injection e template injection

### A04:2021 — Insecure Design

- Modelar ameaças antes de implementar (skill `threat-model-lite`)
- Separar dados por nível de sensibilidade
- Aplicar defense in depth — não depender de uma única camada de proteção

### A05:2021 — Security Misconfiguration

- Não expor stack traces, versões de framework ou headers internos ao consumidor
- Desabilitar features e endpoints de debug em produção
- Configurar headers de segurança (CORS, Content-Security-Policy, X-Frame-Options)

### A06:2021 — Vulnerable and Outdated Components

- Revisar dependências contra CVEs com regularidade (Fortify SCA)
- Atualizar dependências com vulnerabilidades conhecidas dentro do SLA
- Não usar dependências abandonadas (sem commit há > 12 meses + CVEs abertas)
- Preferir dependências corporativas aprovadas

### A07:2021 — Identification and Authentication Failures

- Implementar rate limiting em endpoints de autenticação
- Tokens JWT com expiração curta (≤ 1 hora para access token)
- Refresh tokens com rotação e revogação
- Multi-factor authentication para operações sensíveis

### A08:2021 — Software and Data Integrity Failures

- Verificar integridade de dependências (checksum, lock files)
- Pipeline CI/CD com stages de verificação de integridade
- Desserialização segura — validar tipos e schemas antes de deserializar

### A09:2021 — Security Logging and Monitoring Failures

- Logar eventos de segurança: login, falha de autenticação, acesso negado, mudanças de permissão
- Logs nunca devem conter dados sensíveis (PII, PCI, tokens, senhas)
- Correlação de logs com trace ID para investigação de incidentes
- Alertas para padrões anômalos (múltiplas falhas de auth, acesso fora do horário)

### A10:2021 — Server-Side Request Forgery (SSRF)

- Validar e sanitizar URLs recebidas do usuário
- Usar allowlists para destinos de requisições server-side
- Bloquear acesso a metadata services (169.254.169.254) e rede interna

## Práticas obrigatórias

- Validar entradas e outputs em boundaries do sistema (API, messaging, arquivo)
- Tratar autenticação e autorização explicitamente em toda operação
- Não expor stack traces, versões ou detalhes internos ao consumidor
- Aplicar princípio do menor privilégio em acessos, roles e permissões
- Nunca commitar secrets (senhas, tokens, chaves) — usar vault/secret manager
- Revisar dependências e CVEs antes de cada release

## Criptografia e secrets

- Algoritmos aprovados: AES-256 (simétrico), RSA-2048+ ou ECDSA (assimétrico)
- Hashing de senhas: bcrypt (cost ≥ 12), scrypt ou Argon2
- TLS: versão mínima 1.2, preferência por 1.3
- Rotação de secrets: a cada 90 dias ou após incidente
- Armazenamento de secrets: HashiCorp Vault, AWS Secrets Manager ou equivalente corporativo
- Nunca logar secrets, mesmo em nível DEBUG

## Supressões de findings Fortify

- Falsos positivos devem ser documentados com justificativa técnica
- Aprovação obrigatória de DevSecOps para toda supressão
- Supressões revisadas a cada 90 dias
- Formato de documentação: issue no tracker com link para o finding e justificativa

## Referências

- `.github/instructions/quality-gates.md` — metas e SLAs
- `.github/instructions/guardrails.md` — guardrails de segurança (GR-SEC-01 a GR-SEC-05)
- `.github/skills/security/` — skills de revisão de segurança
- `.github/skills/fortify-remediation/SKILL.md` — remediação de findings Fortify
- `.github/instructions/fortify.instructions.md` — instruções para interpretação de findings
