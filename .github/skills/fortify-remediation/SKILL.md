---
name: fortify-remediation
description: Guiar remediação de findings Fortify (SAST e SCA) de forma eficiente e rastreável.
category: security
appliesTo: [Java, Node.js, Python, SQL, PLSQL, Oracle]
version: 1.1.0
---

# Objetivo

Guiar a remediação de findings Fortify garantindo correções eficazes, documentadas e dentro dos SLAs corporativos.

# Quando usar

- Ao receber relatório Fortify com findings de severidade crítica, alta ou média
- Ao avaliar se um finding é falso positivo
- Ao priorizar remediação de múltiplos findings
- Ao documentar supressões de falsos positivos
- Ao remediar findings em objetos Oracle PL/SQL (`src/package_spec/`, `src/package_body/`, `src/function/`, `src/procedure/`) ou em scripts de mudança (`scripts/BAN-XXXX/`)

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
11. Para SQL/PL-SQL/Oracle: siga também as regras da seção "Remediação em SQL / PL-SQL / Oracle" abaixo

# Remediação em SQL / PL-SQL / Oracle

## Categorias Fortify mais frequentes em PL/SQL

| Categoria | Causa típica | Remediação |
|-----------|--------------|------------|
| SQL Injection: Dynamic SQL | `EXECUTE IMMEDIATE` / `DBMS_SQL` com concatenação de variável | Bind variables (`USING`) para valores; `DBMS_ASSERT` para identificadores |
| Access Control: Database | Package com direitos de definer expondo dados além do necessário | `AUTHID CURRENT_USER` quando aplicável + grants mínimos |
| Password Management: Hardcoded Password | Senha/connect string em script ou package | Mover para wallet/vault; nunca versionar credencial |
| Privacy Violation | PAN, CVV, CPF ou token em `DBMS_OUTPUT`, tabela de log ou `RAISE_APPLICATION_ERROR` | Mascarar (ex.: BIN + 4 últimos) ou logar apenas o ID da transação |
| Poor Error Handling | `WHEN OTHERS THEN NULL` ou retorno de `SQLERRM` ao chamador externo | Tratar exceção específica, logar internamente, devolver mensagem genérica |
| Log Forging | Input externo gravado em tabela de log sem sanitização | Remover quebras de linha e caracteres de controle antes de gravar |
| Weak Cryptography | `DBMS_CRYPTO` com DES/3DES/MD5 | AES-256 (`ENCRYPT_AES256`) e SHA-256+ (`HASH_SH256`) |
| Insecure Randomness | `DBMS_RANDOM` para token/senha | `DBMS_CRYPTO.RANDOMBYTES` |
| Privilege Escalation | `GRANT ... TO PUBLIC`, `GRANT ANY ...`, uso de `WITH GRANT OPTION` | Conceder privilégio mínimo a role nomeada |

## Regras específicas

- Bind variable resolve **valores**; nunca resolve nome de tabela, coluna ou schema — para identificadores use `DBMS_ASSERT.SQL_OBJECT_NAME` / `ENQUOTE_NAME` ou uma allowlist explícita
- Correção em package exige alterar **spec e body** quando a assinatura muda, e recompilar dependentes (`FSV_UTIL.recompila_invalidos` via `liquibase/recompile/recompile.xml`)
- Findings em `scripts/BAN-XXXX/` são corrigidos no próprio script antes da promoção; se já executado em produção, criar novo script de correção (`scripts/BAN-YYYY/`) — não reescrever histórico
- Toda correção em objeto de `src/` deve registrar o BAN no header de Source Control do arquivo
- SCA em PL/SQL: avaliar packages de terceiros e utilitários Oracle deprecados (`UTL_FILE`, `UTL_HTTP`, `DBMS_SQL`) quanto a grants e exposição de rede (ACLs)

## Exemplo: SQL Injection em dynamic SQL

```sql
-- Antes (vulnerável)
EXECUTE IMMEDIATE 'SELECT card_id FROM bw3.card WHERE pan = ''' || p_pan || '''';

-- Depois (corrigido)
EXECUTE IMMEDIATE 'SELECT card_id FROM bw3.card WHERE pan = :1'
  INTO l_card_id
  USING p_pan;
```

## Exemplo: identificador dinâmico validado

```sql
-- Antes (vulnerável)
EXECUTE IMMEDIATE 'SELECT COUNT(*) FROM ' || p_table_name INTO l_total;

-- Depois (corrigido)
EXECUTE IMMEDIATE 'SELECT COUNT(*) FROM ' || DBMS_ASSERT.SQL_OBJECT_NAME(p_table_name)
  INTO l_total;
```

## Exemplo: exception handling e dado sensível em log

```sql
-- Antes (vulnerável: engole erro e loga PAN)
EXCEPTION
  WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE('Erro no cartao ' || p_pan || ': ' || SQLERRM);

-- Depois (corrigido)
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    RAISE_APPLICATION_ERROR(-20001, 'Cartao nao encontrado');
  WHEN OTHERS THEN
    bw_log.error(p_transaction_id, SQLCODE, SQLERRM);
    RAISE;
```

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

## Adicional para SQL / PL/SQL / Oracle

- [ ] Identificadores dinâmicos validados com `DBMS_ASSERT` ou allowlist
- [ ] Sem `WHEN OTHERS THEN NULL` e sem `SQLERRM` exposto ao chamador externo
- [ ] Sem credencial ou connect string hardcoded em package ou script
- [ ] Grants revisados (sem `PUBLIC`, sem `ANY`, privilégio mínimo)
- [ ] Spec e body atualizados e objetos dependentes recompilados sem inválidos
- [ ] Header de Source Control do arquivo em `src/` atualizado com o BAN da correção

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
- `.github/instructions/plsql.instructions.md` — padrões Oracle PL/SQL
- `.github/instructions/pci-data-handling.instructions.md` — tratamento de dados regulados
- `.github/instructions/quality-gates.md` — SLAs e metas Fortify
- `.github/instructions/guardrails.md` — GR-SEC-02
- `governance/exception-process.md` — processo de exceção
