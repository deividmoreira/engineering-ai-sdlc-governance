---
name: logging-sensitive-data-check
description: Prevenir vazamento de dados sensíveis em logs e mensagens de erro.
category: security
appliesTo: [Java, Node.js, Python, SQL, PLSQL, Oracle]
version: 1.1.0
---

# Objetivo

Prevenir vazamento de dados sensíveis (PCI, PII, credenciais) em logs, mensagens de erro, tracing e respostas de API, garantindo conformidade com PCI-DSS, LGPD e políticas internas de segurança.

# Quando usar

- Ao revisar código que adiciona ou modifica logging
- Ao revisar tratamento de exceções e mensagens de erro
- Ao configurar tracing distribuído
- Ao revisar output de APIs que retornam dados de usuário
- Em auditoria de conformidade PCI/LGPD
- Ao criar ou alterar packages, procedures e functions PL/SQL que registram mensagens (`BW_LIB_MESSAGES`, tabelas `*_LOG`)
- Ao criar scripts de mudança em `scripts/BAN-XXXX/` que usam `spool`, `PROMPT` ou `DBMS_OUTPUT`

# Instruções

1. Identifique **campos sensíveis** que NUNCA devem aparecer em logs:
   - **PCI**: PAN (número do cartão), CVV, data de validade, trilha magnética
   - **PII**: CPF, RG, data de nascimento, endereço completo
   - **Credenciais**: password, token, API key, secret, certificate private key
   - **Headers**: Authorization, Cookie, Set-Cookie
   - **Sessão**: sessionId, refresh token
2. Verifique que logs usam **masking** para campos sensíveis quando necessário:
   - PAN: `****-****-****-1234` (mostrar apenas últimos 4 dígitos)
   - CPF: `***.***.***-12`
   - Email: `u***@domain.com`
   - Em PL/SQL, use os helpers corporativos: `BW3_MASK_CARD_NO.DISGUISE_CARD_NO(p_cardno)` para PAN e `BW_MASK_EXPIRY_DATE` para validade — nunca implemente máscara ad-hoc
3. Aplique **regex de detecção** em code review:
   - `\b\d{13,19}\b` → possível PAN
   - `\b\d{3}\.\d{3}\.\d{3}-\d{2}\b` → CPF
   - `(password|senha|secret|token|api[_-]?key)\s*[:=]` → credencial
   - `[Aa]uthorization\s*[:=]` → header de autorização
   - `DBMS_OUTPUT\.PUT_LINE|PROMPT .*(card|cartao|cpf|pan|cvv)` → saída de script com dado sensível
   - `strAddText\s*=>` → texto livre em `BWS_MsgLog`, revisar conteúdo concatenado
4. Verifique que **exceções não expõem** stack traces com dados sensíveis ao cliente
5. Confirme que **logs de request/response** filtram body com dados sensíveis
6. Valide que **toString()** de entidades (ou o record/`%ROWTYPE` concatenado em log PL/SQL) não inclui campos sensíveis
7. Verifique configuração de **log level** em produção (INFO, não DEBUG; em PL/SQL não usar `PRC_MSG_TYP_DEBUG` em código promovido)
8. Confirme que ferramentas de tracing (Jaeger, Zipkin) não propagam dados sensíveis em spans

## Específico para SQL, PL/SQL e Oracle

9. **Mensagens de log corporativas**: `Bw_Lib_Messages.BWS_MsgLog` / `errorLog` devem receber apenas identificadores técnicos (institution, processno, station, record id). Se precisar de contexto adicional em `strAddText`, mascare o PAN com `BW3_MASK_CARD_NO.DISGUISE_CARD_NO` antes de concatenar.
10. **Exceções Oracle**: `SQLERRM` e `DBMS_UTILITY.FORMAT_ERROR_BACKTRACE` podem carregar valores de bind (ex.: `ORA-00001` com PAN na constraint). Nunca repasse a mensagem crua para `raise_application_error` de API pública nem para tabela de log sem mascaramento.
11. **SQL dinâmico**: use bind variables (`USING`) em vez de concatenar literais. Literais com PAN/CPF ficam persistidos em `V$SQL`, `V$SQLAREA`, AWR e ASH — fora do escopo de retenção PCI.
12. **Trace e diagnóstico**: `ALTER SESSION SET SQL_TRACE=TRUE`, evento 10046 nível 4/12 e `DBMS_MONITOR` gravam bind values em arquivos de trace do servidor. Não habilitar em produção sobre tabelas com dado de portador; se necessário, exigir aprovação de segurança e expurgo do trace.
13. **Scripts de mudança (`scripts/BAN-XXXX/`)**: o `spool <BAN-ID>.log` gera arquivo em disco. Não fazer `SELECT` de colunas sensíveis (`CARD_NUMBER`, `SEC_CARD_NUMBER`, CVV, CPF) em scripts de validação; selecionar apenas contagens, chaves ou colunas mascaradas. Nunca commitar `.log` de execução no repositório.
14. **Tabelas de log e auditoria** (`*_LOG`, `INT_*_LOG`, triggers de auditoria): não armazenar payload/XML completo com dado de portador. Se o payload for necessário, persistir versão mascarada ou tokenizada (Voltage/`SEC_CARD_NUMBER`).
15. **Views, relatórios e extratos**: expor PAN sempre via `BW3_MASK_CARD_NO.DISGUISE_CARD_NO` (ou `SEC_CARD_NUMBER` quando Voltage estiver ligado), como no padrão já usado em `BW_EXTRATO_EDI_*` e `FSV_API_EXTRATO_PAGTO`.
16. **Credenciais em SQL**: nenhum `IDENTIFIED BY`, senha de DBLink, wallet password ou string de conexão em script versionado ou em log. Usar variável de substituição do SQL*Plus / secret manager.
17. **Exception silenciosa**: `when others then null` esconde falha e impede auditoria — é anti-pattern; sempre logar via `bw_lib_messages.errorLog(pkg_name || '<rotina>')`.

# Checklist de verificação

- [ ] Nenhum PAN, CVV ou trilha em logs
- [ ] CPF e dados PII mascarados
- [ ] Passwords, tokens e keys ausentes de logs
- [ ] Header Authorization não logado
- [ ] toString() de entidades não expõe dados sensíveis
- [ ] Stack traces não vazam para resposta do cliente
- [ ] Request/response logging filtra body sensível
- [ ] Log level em produção = INFO (não DEBUG)
- [ ] Tracing não propaga dados sensíveis
- [ ] Regex de detecção aplicada no review

## SQL / PL/SQL / Oracle

- [ ] PAN exposto apenas via `BW3_MASK_CARD_NO.DISGUISE_CARD_NO` ou `SEC_CARD_NUMBER`
- [ ] `strAddText` de `BWS_MsgLog` sem PAN, CVV, CPF ou senha
- [ ] `SQLERRM` / `FORMAT_ERROR_BACKTRACE` não repassado cru para cliente ou tabela de log
- [ ] SQL dinâmico usa bind variables (sem literais sensíveis em `V$SQL`/AWR)
- [ ] `DBMS_OUTPUT` / `PROMPT` sem dados de portador
- [ ] Script `spool` não seleciona colunas sensíveis; `.log` não versionado
- [ ] Tabelas `*_LOG` e triggers de auditoria não persistem payload sensível em claro
- [ ] Sem senha, wallet ou string de conexão em script versionado
- [ ] Sem `when others then null` (exceção silenciosa)
- [ ] SQL trace / evento 10046 não habilitado em produção sobre dado de portador

# Exemplos

## Bom: logging sem dados sensíveis
```java
log.info("Pagamento processado: orderId={}, status={}, last4={}",
    order.getId(), order.getStatus(), maskPan(order.getCardNumber()));

private String maskPan(String pan) {
    if (pan == null || pan.length() < 4) return "****";
    return "****-****-****-" + pan.substring(pan.length() - 4);
}
```

## Ruim: logging com dados sensíveis expostos
```java
log.info("Pagamento: card={}, cvv={}, cpf={}",
    order.getCardNumber(), order.getCvv(), customer.getCpf());

log.debug("Request headers: {}", request.getHeaders()); // inclui Authorization
```

## Bom: PL/SQL com log técnico e PAN mascarado
```sql
exception
  when err_invalid_card then
    bw_lib_messages.FillMsgParams(p_processno, p_institution_number);
    bw_lib_messages.BWS_MsgLog('91431002', bw_const2.PRC_MSG_TYP_FATAL,
                               pkg_name || 'process_payment',
                               strAddText => 'card=' || bw3_mask_card_no.disguise_card_no(rec_paym.card_number));
  when others then
    bw_lib_messages.errorLog(pkg_name || 'process_payment');
    raise;
end process_payment;
```

## Bom: SQL dinâmico com bind (não persiste PAN em V$SQL)
```sql
execute immediate 'select payment_bank_client
                     from int_lockin
                    where institution_number = :1
                      and card_number        = :2'
  into  rec_paym.payment_bank_client
  using bw_lib_incl.gstrInstitutionNumber, rec_paym.card_number;
```

## Ruim: PL/SQL vazando dados sensíveis
```sql
-- PAN e CVV em claro na saída do script (fica no spool .log)
dbms_output.put_line('Cartao: ' || rec.card_number || ' cvv: ' || rec.cvv);

-- literal concatenado: PAN persiste em V$SQL, V$SQLAREA e AWR
execute immediate 'select 1 from int_lockin where card_number = ''' || rec.card_number || '''';

-- erro cru do Oracle repassado ao chamador (pode conter valor de bind)
exception
  when others then
    raise_application_error(-20100, sqlerrm || ' cartao=' || rec.card_number);
```

## Ruim: script de validação em `scripts/BAN-XXXX/` com spool
```sql
spool BAN-XXXXX.log
-- grava PAN e CPF em arquivo texto no servidor
select card_number, cpf, amount from int_transaction where record_date = trunc(sysdate);
spool off
```
Correção: selecionar `bw3_mask_card_no.disguise_card_no(card_number)` e contagens agregadas.

# Escalation

- PAN ou CVV detectado em logs de produção → incidente de segurança PCI, ação imediata
- Credenciais em logs → rotação imediata do secret, notificar security
- Dados PII em tracing → limpar spans e corrigir propagação
- PAN em tabela de log Oracle, arquivo de spool ou trace no servidor → incidente PCI; expurgar o dado e acionar DBA + security

# Referências

- `.github/instructions/guardrails.md` (GR-SEC-03, GR-OPS-07)
- `.github/instructions/observability.md` — seções Splunk, Dynatrace e Correlação (formato de logs padronizado)
- `.github/skills/structured-logging-standards/SKILL.md` — skill complementar de validação de formato e campos (inclui exemplos PL/SQL)
- `.github/instructions/pci-data-handling.instructions.md`
- `.github/instructions/plsql.instructions.md`
- `.github/instructions/secure-coding.md`
- `src/package_spec/BW3_MASK_CARD_NO.sql` — helper corporativo de mascaramento de PAN
- `src/function/bw_mask_expiry_date.sql` — helper corporativo de mascaramento de validade
