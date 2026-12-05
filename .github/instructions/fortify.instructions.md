# Fortify Instructions

Use estas instruções quando a mudança tocar findings Fortify, remediação de vulnerabilidades ou configuração de scans de segurança.

## Objetivo

Padronizar decisões e respostas do agente para interpretação e remediação de findings Fortify (SAST e SCA).

## Diretrizes

### Meta obrigatória
- Zero findings de severidade crítica, alta e média em código promovido a produção
- Gate bloqueante no pipeline CI/CD
- Referência: `.github/instructions/quality-gates.md` e `.github/instructions/guardrails.md` (GR-SEC-02)

### SLAs de remediação
| Severidade | SLA | Ação |
|------------|-----|------|
| Crítica | 24 horas | Corrigir imediatamente — parar outras atividades |
| Alta | 72 horas | Priorizar no sprint corrente |
| Média | 1 semana | Planejar no sprint corrente |
| Baixa | Próximo sprint | Incluir no backlog |
| Informacional | Backlog | Avaliar relevância |

### Interpretação de findings SAST

#### Categorias comuns e remediação

| Categoria | Exemplo | Remediação |
|-----------|---------|------------|
| SQL Injection | Concatenação de string em query | Usar PreparedStatement / parameterized query |
| Cross-Site Scripting (XSS) | Input do usuário renderizado sem encoding | Sanitizar output, usar encoding contextual |
| Path Manipulation | Input do usuário em caminhos de arquivo | Validar e normalizar path, usar allowlist |
| Log Forging | Input do usuário direto em log | Sanitizar antes de logar, remover newlines |
| Null Dereference | Acesso sem null check | Adicionar null check ou usar Optional |
| Resource Leak | Stream/Connection não fechado | Usar try-with-resources ou finally |
| Hardcoded Password | Credencial em código | Mover para vault/secrets manager |
| Weak Cryptography | MD5, SHA1 para criptografia | Usar SHA-256+ para hashing, AES-256 para encrypt |
| Privacy Violation | Dados sensíveis em log ou erro | Mascarar dados, usar referências (IDs) |
| Insecure Randomness | `java.util.Random` para security | Usar `SecureRandom` |

### Interpretação de findings SCA (dependências)

#### Critérios de avaliação
- CVE com CVSS ≥ 9.0: severidade crítica — patch imediato
- CVE com CVSS 7.0-8.9: severidade alta — patch em 72h
- CVE com CVSS 4.0-6.9: severidade média — patch em 1 semana
- Avaliar exploitability: a vulnerabilidade é alcançável no contexto do projeto?

#### Estratégia de remediação
1. Atualizar para versão corrigida (preferido)
2. Se não há versão corrigida: avaliar workaround documentado
3. Se não há workaround: avaliar substituição da dependência
4. Em último caso: documentar exceção via `governance/exception-process.md`

### Falsos positivos

#### Quando é falso positivo
- O finding aponta para código que nunca recebe input externo
- O framework já aplica a proteção mencionada (ex: Spring já faz encoding)
- O código apontado é gerado automaticamente e não é modificável

#### Processo de supressão
1. Documentar justificativa técnica em issue do tracker
2. Referenciar o finding ID e a regra Fortify
3. Submeter para aprovação de DevSecOps
4. Supressão válida por 90 dias — reavaliação obrigatória
5. Registrar no audit trail do projeto

### Anti-patterns
- ❌ Suprimir findings sem análise ("marcar todos como falso positivo")
- ❌ Ignorar findings de SCA por serem "de terceiros"
- ❌ Corrigir o sintoma sem entender a causa raiz
- ❌ Adicionar `@SuppressWarnings` sem documentação
- ❌ Desabilitar regras Fortify no projeto sem aprovação

### Configuração de scan
- SAST: scan em toda PR e pipeline de release
- SCA: scan de dependências em toda PR
- Relatório publicado como artifact no CI para rastreabilidade
- Resultados integrados com SonarQube quando possível

## Standards aplicáveis
- `.github/instructions/secure-coding.md` — OWASP Top 10 e práticas de segurança
- `.github/instructions/quality-gates.md` — metas e SLAs Fortify
- `.github/instructions/guardrails.md` — GR-SEC-02 (zero vulns C/H/M)
- `governance/security-approval.md` — aprovações de segurança
- `governance/exception-process.md` — processo de exceção
- `.github/skills/fortify-remediation/SKILL.md` — skill de remediação
