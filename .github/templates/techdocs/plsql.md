# Documentação PL/SQL

### Detecção específica para Oracle PL/SQL

A stack **Oracle PL/SQL** é detectada quando:
1. Existir a pasta `src/package_spec/` contendo arquivos `.sql`
2. Existir a pasta `src/package_body/` contendo arquivos `.sql`
3. Opcionalmente: existir `liquibase.properties`, `flyway.conf`, `changelog.xml`, ou `sql/` com scripts DDL/DML

**Hierarquia de pastas PL/SQL esperada:**

```
projeto-raiz/
├── src/
│   ├── package_spec/          ← Especificações (interfaces públicas)
│   │   ├── BW_PAYMENT_PROC.sql
│   │   ├── BW_CLIENT_SERVICE_MAINTENANCE.sql
│   │   └── ...
│   ├── package_body/          ← Corpos (implementações)
│   │   ├── BW_PAYMENT_PROC.sql
│   │   └── BW_CLIENT_SERVICE_MAINTENANCE.sql
│   ├── types/                 ← (opcional) TYPE specifications
│   ├── views/                 ← (opcional) Views
│   ├── triggers/              ← (opcional) Triggers
│   ├── functions/             ← (opcional) Standalone functions
│   ├── procedures/            ← (opcional) Standalone procedures
│   └── tables/                ← (opcional) DDL de tabelas
├── changelog/                 ← (opcional) Liquibase/Flyway changesets
├── docs/
├── catalog-info.yml
├── mkdocs.yml
└── README.md
```

Leia o manifesto (ou os arquivos `.sql` nas pastas `src/package_spec` e `src/package_body`) para extrair: **nome do projeto**, **schema(s) alvo**, **packages existentes**, **dependências entre packages**.

---

## PL/SQL — Regras de Análise e Documentação

### Como analisar `src/package_spec/`

Para cada arquivo `.sql` ou `.pks` em `src/package_spec/`:
1. Extrair o **nome do package** (`CREATE OR REPLACE PACKAGE {schema}.{nome}`)
2. Listar todas as **procedures públicas** com seus parâmetros (nome, tipo, IN/OUT/IN OUT, default)
3. Listar todas as **functions públicas** com seus parâmetros e tipo de retorno
4. Listar **types públicos** (`TYPE ... IS RECORD`, `TYPE ... IS TABLE OF`, `SUBTYPE`)
5. Listar **constantes públicas** (`c_` prefixadas por convenção)
6. Listar **exceções públicas** (`EXCEPTION` declarations)
7. Identificar **pragma** (`PRAGMA AUTONOMOUS_TRANSACTION`, `PRAGMA RESTRICT_REFERENCES`)
8. Identificar **grants/sinônimos** comentados ou em scripts auxiliares

### Como analisar `src/package_body/`

Para cada arquivo `.sql` ou `.pkb` em `src/package_body/`:
1. Confirmar que corresponde a um package spec existente
2. Identificar **procedures/functions privadas** (não declaradas na spec)
3. Mapear **dependências** — chamadas a outros packages (`pkg_x.procedure_y`)
4. Mapear **objetos de banco referenciados** — tabelas, views, sequences, DB links
5. Identificar **cursores** relevantes (especialmente bulk operations)
6. Identificar **tratamento de exceções** — blocos `EXCEPTION WHEN`
7. Identificar **logging/auditoria** — chamadas a packages de log
8. Identificar **DML principal** — INSERT, UPDATE, DELETE, MERGE em quais tabelas

### Convenções de nomenclatura PL/SQL a documentar

| Prefixo/Sufixo | Significado |
|----------------|-------------|
| `pkg_` | Package |
| `prc_` | Procedure (standalone) |
| `fnc_` | Function (standalone) |
| `trg_` | Trigger |
| `tp_` / `t_` | Type |
| `c_` | Constante |
| `v_` | Variável local |
| `p_` | Parâmetro |
| `g_` | Variável global (package-level) |
| `cur_` | Cursor |
| `e_` / `ex_` | Exceção |
| `.pks` | Package Spec file |
| `.pkb` | Package Body file |

Leia o manifesto para extrair: **nome do projeto**, **versão atual**, **dependências principais**.

### Inventário de Contexto PL/SQL (Obrigatório)

Quando o projeto contiver o arquivo `docs/context/plsql-package-inventory.md`:

1. **SEMPRE leia este arquivo PRIMEIRO** antes de documentar qualquer package
2. Use os metadados da planilha como fonte primária de contexto de negócio
3. NÃO peça ao usuário informações que já estão no inventário
4. Cruze o nome do package solicitado com a coluna "Package" do inventário
5. Se o package NÃO estiver no inventário, pergunte ao usuário antes de prosseguir

---

#### Mapeamento Inventário → Documentação

| Coluna do Inventário | Seção na Documentação |
|---------------------|----------------------|
| Categoria | ## Domínio de Negócio |
| Subcategoria | ### Subdomínio |
| Detalhamento | Parágrafo descritivo em "Propósito" |
| Job | ## Orquestração / Scheduling |
| Process Name | Identificador do processo batch |
| File_path | ## I/O — Entrada de Arquivos |
| File_move_path | ## I/O — Destino pós-processamento |
| File_mask | Padrão de arquivo esperado |
| file_rename_mask | Padrão de renomeação após carga |

### PL/SQL — Inventário de Packages (`docs/packages/README.md`)

**Criado obrigatoriamente quando a stack detectada é Oracle PL/SQL.**

````markdown
# Packages PL/SQL — Inventário

## Visão geral

Este projeto contém {N} packages Oracle PL/SQL organizados nas pastas:
- `src/package_spec/` — Especificações (interface pública de cada package)
- `src/package_body/` — Corpos (implementação de cada package)

## Schema(s) alvo

| Schema | Ambiente | Descrição |
|--------|----------|-----------|
| `{SCHEMA_NAME}` | Produção | Schema principal de negócio |

## Inventário de Packages

| # | Package | Arquivo Spec | Arquivo Body | Procedures | Functions | Descrição |
|---|---------|-------------|-------------|------------|-----------|-----------|
| 1 | `BW_PAYMENT_PROC` | `src/package_spec/pkg_payments.pks` | `src/package_body/pkg_payments.pkb` | 5 | 3 | Processamento de pagamentos |
| 2 | `BW_CLIENT_SERVICE_MAINTENANCE` | `src/package_spec/pkg_customers.pks` | `src/package_body/pkg_customers.pkb` | 4 | 2 | Gestão de clientes |

## Diagrama de dependências entre packages

```mermaid
graph LR
    BW_PAYMENT_PROC["BW_PAYMENT_PROC"] --> BW_CLIENT_SERVICE_MAINTENANCE["BW_CLIENT_SERVICE_MAINTENANCE"]
    BW_PAYMENT_PROC --> BW_LIB_MESSAGES["BW_LIB_MESSAGES"]
    BW_CLIENT_SERVICE_MAINTENANCE --> BW_ACCESS_UTILS["BW_ACCESS_UTILS"]
    BW_LIB_MESSAGES --> BW_ACCESS_UTILS
```

## Objetos de banco referenciados

| Tipo | Nome | Usado por |
|------|------|-----------|
| Table | `PAYMENTS` | PKG_PAYMENTS |
| Table | `CUSTOMERS` | PKG_CUSTOMERS, PKG_PAYMENTS |
| Sequence | `SEQ_PAYMENT_ID` | PKG_PAYMENTS |
| View | `VW_ACTIVE_CUSTOMERS` | PKG_CUSTOMERS |
| DB Link | `DBLINK_EXTERNAL@REMOTE` | PKG_PAYMENTS |

## Ordem de deploy

> ⚠️ A ordem de compilação é importante para evitar erros de dependência.

```bash
-- 1. Types (se houver)
@src/types/tp_payment_record.sql

-- 2. Package Specs (ordem alfabética ou por dependência)
@src/package_spec/BW_ACCESS_UTILS.sql
@src/package_spec/BW_LIB_MESSAGES.sql
@src/package_spec/BW_CLIENT_SERVICE_MAINTENANCE.sql
@src/package_spec/BW_PAYMENT_PROC.sql

-- 3. Package Bodies (mesma ordem das specs)
@src/package_body/BW_ACCESS_UTILS.sql
@src/package_body/BW_LIB_MESSAGES.sql
@src/package_body/BW_CLIENT_SERVICE_MAINTENANCE.sql
@src/package_body/BW_PAYMENT_PROC.sql

-- 4. Grants (se houver)
@src/grants/grants.sql

-- 5. Sinônimos (se houver)
@src/synonyms/synonyms.sql
```

## Detalhes por package

| Package | Doc detalhada |
|---------|---------------|
| BW_PAYMENT_PROC | [BW_PAYMENT_PROC.md](./BW_PAYMENT_PROC.md) |
| BW_CLIENT_SERVICE_MAINTENANCE | [BW_CLIENT_SERVICE_MAINTENANCE.md](./BW_CLIENT_SERVICE_MAINTENANCE.md) |

## Changelog

- `YYYY-MM-DD` — criação inicial do inventário
````

### PL/SQL — Documentação de Package Individual (`docs/packages/{package-name}.md`)

**Criado para cada package novo ou significativamente alterado.**

````markdown
# Package: {PKG_NAME}

## Informações gerais

| Atributo | Valor |
|----------|-------|
| **Schema** | `{SCHEMA}` |
| **Arquivo Spec** | `src/package_spec/{pkg_name}.sql` |
| **Arquivo Body** | `src/package_body/{pkg_name}.sql` |
| **Propósito** | {Descrição em 1-2 frases} |
| **Autor/Squad** | {squad} |
| **Última alteração** | `YYYY-MM-DD` |

## Propósito

{Descrição detalhada do que este package faz, qual domínio de negócio atende e em que fluxos é utilizado.}

## Interface Pública (Spec)

### Constantes

| Nome | Tipo | Valor | Descrição |
|------|------|-------|-----------|
| `c_status_active` | `VARCHAR2(10)` | `'ACTIVE'` | Status ativo |
| `c_max_retry` | `PLS_INTEGER` | `3` | Máximo de tentativas |

### Types

| Nome | Definição | Descrição |
|------|-----------|-----------|
| `t_payment_rec` | `RECORD (id NUMBER, amount NUMBER, status VARCHAR2(20))` | Registro de pagamento |
| `t_payment_tab` | `TABLE OF t_payment_rec INDEX BY PLS_INTEGER` | Coleção de pagamentos |

### Exceções

| Nome | Código (SQLCODE) | Descrição |
|------|------------------|-----------|
| `e_invalid_amount` | `-20001` | Valor inválido para processamento |
| `e_customer_not_found` | `-20002` | Cliente não encontrado |

### Procedures

#### `prc_process_payment`

| Parâmetro | Direção | Tipo | Default | Descrição |
|-----------|---------|------|---------|-----------|
| `p_customer_id` | IN | `NUMBER` | — | ID do cliente |
| `p_amount` | IN | `NUMBER` | — | Valor do pagamento |
| `p_currency` | IN | `VARCHAR2` | `'BRL'` | Moeda |
| `p_payment_id` | OUT | `NUMBER` | — | ID do pagamento gerado |
| `p_status` | OUT | `VARCHAR2` | — | Status resultante |

**Descrição**: Processa um pagamento para o cliente informado. Valida valor, verifica saldo e registra a transação.

**Exceções possíveis**: `e_invalid_amount`, `e_customer_not_found`

**Exemplo de chamada**:
```sql
DECLARE
    v_payment_id NUMBER;
    v_status     VARCHAR2(20);
BEGIN
    pkg_payments.prc_process_payment(
        p_customer_id => 12345,
        p_amount      => 100.50,
        p_currency    => 'BRL',
        p_payment_id  => v_payment_id,
        p_status      => v_status
    );
    DBMS_OUTPUT.PUT_LINE('Payment ID: ' || v_payment_id || ' Status: ' || v_status);
END;
/
```

#### `prc_reverse_payment`

| Parâmetro | Direção | Tipo | Default | Descrição |
|-----------|---------|------|---------|-----------|
| `p_payment_id` | IN | `NUMBER` | — | ID do pagamento a reverter |
| `p_reason` | IN | `VARCHAR2` | — | Motivo da reversão |
| `p_success` | OUT | `BOOLEAN` | — | Indica sucesso |

**Descrição**: Reverte um pagamento previamente processado.

### Functions

#### `fnc_validate_amount`

| Parâmetro | Direção | Tipo | Default | Descrição |
|-----------|---------|------|---------|-----------|
| `p_amount` | IN | `NUMBER` | — | Valor a validar |
| `p_currency` | IN | `VARCHAR2` | `'BRL'` | Moeda |
| **RETURN** | — | `BOOLEAN` | — | TRUE se válido |

**Descrição**: Valida se o valor está dentro dos limites permitidos para a moeda informada.

**Determinística**: Não
**Pipelined**: Não

## Implementação (Body) — Visão geral

### Procedures/Functions privadas

| Nome | Tipo | Descrição |
|------|------|-----------|
| `validate_customer_exists` | Procedure | Verifica existência do cliente |
| `log_transaction` | Procedure | Registra log de auditoria |
| `calculate_fee` | Function | Calcula taxa sobre o valor |

### Dependências de outros packages

| Package chamado | Procedure/Function utilizada | Contexto |
|----------------|------------------------------|----------|
| `PKG_CUSTOMERS` | `fnc_get_customer` | Buscar dados do cliente |
| `PKG_AUDIT` | `prc_log_event` | Registrar evento de auditoria |
| `PKG_UTILS` | `fnc_format_currency` | Formatar valores monetários |

### Objetos de banco acessados

| Tipo | Nome | Operação | Contexto |
|------|------|----------|----------|
| Table | `PAYMENTS` | INSERT, UPDATE, SELECT | Tabela principal de pagamentos |
| Table | `PAYMENT_HISTORY` | INSERT | Histórico de alterações |
| Sequence | `SEQ_PAYMENT_ID` | NEXTVAL | Geração de ID |
| View | `VW_CUSTOMER_BALANCE` | SELECT | Consulta de saldo |

### Tratamento de exceções

| Exceção | Ação | Contexto |
|---------|------|----------|
| `NO_DATA_FOUND` | Raise `e_customer_not_found` | Quando cliente não existe |
| `OTHERS` | Log + RAISE | Qualquer erro não previsto |

## Diagrama de fluxo

```mermaid
sequenceDiagram
    participant Caller
    participant PKG_PAYMENTS
    participant PKG_CUSTOMERS
    participant PKG_AUDIT
    participant DB as "Tables"

    Caller->>PKG_PAYMENTS: prc_process_payment(...)
    PKG_PAYMENTS->>PKG_PAYMENTS: fnc_validate_amount(p_amount)
    PKG_PAYMENTS->>PKG_CUSTOMERS: fnc_get_customer(p_customer_id)
    PKG_CUSTOMERS-->>PKG_PAYMENTS: customer_record
    PKG_PAYMENTS->>DB: INSERT INTO PAYMENTS
    PKG_PAYMENTS->>PKG_AUDIT: prc_log_event('PAYMENT_CREATED')
    PKG_PAYMENTS-->>Caller: p_payment_id, p_status
```

## Grants e sinônimos

| Tipo | Grantee / Owner | Privilege | Objeto |
|------|----------------|-----------|--------|
| GRANT | `APP_USER` | EXECUTE | `PKG_PAYMENTS` |
| SYNONYM | `APP_USER.PKG_PAYMENTS` | — | `{SCHEMA}.PKG_PAYMENTS` |

## Runbook

### Problema: Package inválido após deploy
**Causa provável**: Dependência não compilada na ordem correta
**Diagnose**:
```sql
SELECT object_name, object_type, status
FROM user_objects
WHERE object_name = 'PKG_PAYMENTS'
  AND object_type IN ('PACKAGE', 'PACKAGE BODY');

-- Ver erros de compilação
SELECT line, position, text
FROM user_errors
WHERE name = 'PKG_PAYMENTS'
ORDER BY sequence;
```
**Remediação**:
```sql
ALTER PACKAGE pkg_payments COMPILE;
ALTER PACKAGE pkg_payments COMPILE BODY;

-- Se persistir, recompilar dependências
@src/package_spec/pkg_utils.sql
@src/package_body/pkg_utils.sql
@src/package_spec/pkg_payments.sql
@src/package_body/pkg_payments.sql
```

### Problema: ORA-04068 — Estado do package descartado
**Causa provável**: Recompilação do package enquanto sessões ativas o utilizavam
**Diagnose**: Verificar se houve deploy recente; identificar sessões que receberam o erro
**Remediação**: As sessões afetadas precisam reconectar. Agendar deploys em janela de baixo uso.

### Problema: Deadlock ou lock em tabelas
**Causa provável**: Transações concorrentes no mesmo registro
**Diagnose**:
```sql
SELECT s.sid, s.serial#, s.username, l.object_id, o.object_name
FROM v$session s
JOIN v$lock l ON s.sid = l.sid
JOIN dba_objects o ON l.object_id = o.object_id
WHERE l.type = 'TX';
```
**Remediação**: Identificar e resolver a contenção; considerar serialização ou timeout.

## Changelog

- `YYYY-MM-DD` — [versão] — criação / alteração
````
