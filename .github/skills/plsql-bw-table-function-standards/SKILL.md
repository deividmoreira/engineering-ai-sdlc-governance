---
name: plsql-bw-table-function-standards
description: 'Gerar table functions em PL/SQL com retorno PIPELINED para Oracle BankWorks. Use ao criar nova table function, transformar query SQL em function PIPELINED, padronizar cursores/types/tabelas internas em packages Oracle PL/SQL, ou gerar código aderente ao padrão corporativo BankWorks.'
argument-hint: 'Informe nome, parâmetros e query base para gerar a table function.'
---

# Gerador de Table Functions PL/SQL — Padrão BankWorks

## Quando usar

- Ao criar uma nova table function em PL/SQL, utilizando package specification e body, com retorno do tipo `PIPELINED`
- Ao padronizar nomes de cursores, types, tabelas internas e funções
- Ao gerar código para packages Oracle PL/SQL no padrão BankWorks

## Modo de interação obrigatório

Conduza o processo em etapas. Faça **uma pergunta por vez** e aguarde a resposta antes de avançar.

---

## Etapa 1 — Nome do pacote

Pergunte exatamente:

```text
1-Qual será o nome do pacote?
```

Armazene a resposta como `<nome-do-pacote>`. Normalize o nome:

- Letras minúsculas
- Substituir espaços e hífens por `_`
- Remover caracteres inválidos para identificadores Oracle
- Não adicionar prefixos além dos definidos nesta skill

---

## Etapa 2 — Parâmetros de entrada

Após receber o nome, pergunte exatamente:

```text
2- Quais são os parâmetros de entrada?  Usar o delimitador ";"
```

Regras:

- Todos os parâmetros da function devem ser `VARCHAR2`
- Parâmetros da function: prefixo `p_<parametro>`
- Parâmetros do cursor: prefixo `p<abreviacao-parametro>` (abreviação curta, sem `p_`, sem `_` e `-`)

---

## Etapa 3 — Query base

Após receber os parâmetros, pergunte exatamente:

```text
3-Qual será a query base? Segue o exemplo de uma query base: select posting_date, audit_trail from sys_posting_date where institution_number = <instituicao> and station_number = <station number>;
```

A query será usada como corpo do cursor.

---

## Validações antes de gerar

- Query começa com `SELECT` ou `WITH`
- Possui colunas explícitas (não usa `SELECT *`)
- Expressões, funções, `CASE` e cálculos possuem aliases claros
- Parâmetros informados são usados de forma coerente na query
- Sem `;` final dentro da definição do cursor
- Quantidade de colunas da query corresponde ao retorno da function

Se a query usar `SELECT *`, solicite reenvio com colunas explícitas.
Se coluna calculada não possuir alias, solicite ajuste.

---

## Regras de nomenclatura

| Objeto | Padrão | Exemplo |
|--------|--------|---------|
| Function | `fnc_<nome-do-pacote>` | `fnc_process_monitor_trans` |
| Tipo PIPELINED | `t_tab_<nome-do-pacote>` | `t_tab_process_monitor_trans` |
| Cursor | `cQueryBase_<nome-do-pacote>` | `cQueryBase_process_monitor_trans` |
| Type do cursor | `t_rec_<nome-do-pacote>` | `t_rec_process_monitor_trans` |
| Tabela interna | `tab_<nome-do-pacote>` | `tab_process_monitor_trans` |

Type interno obrigatório após o cursor:

```sql
TYPE t_rec_<nome-do-pacote> IS TABLE OF cQueryBase_<nome-do-pacote>%ROWTYPE INDEX BY BINARY_INTEGER;
tab_<nome-do-pacote> t_rec_<nome-do-pacote>;
```

---

## Estrutura obrigatória da saída

A resposta final deve conter **três seções** sem omissão, contendo package specification, package body e exemplo de chamada:

### PACKAGE SPECIFICATION

```sql
CREATE OR REPLACE PACKAGE "BW_<nome-do-pacote>" AS
--------------------------------------------------------------------
--   Copyright (c) 2022-2023 Fiserv, Inc. or its affiliates.,
--   Copyright (c) 1998-2022 RS2 Software p.l.c.,
--   
--   All rights reserved
--   
--   This file is a confidential property of Fiserv or its affiliates.
--   No part thereof may be copied, reproduced, printed
--   or transmitted by any means without express written permission
--   of a legal representative of Fiserv or its affiliates.
--   
--   Todos os direitos reservados
--   
--   Este arquivo e uma propriedade confidencial da Fiserv ou seus afiliados.
--   Nenhuma parte do mesmo pode ser copiado, reproduzido, impresso
--   ou transmitido por qualquer meio sem autorizacao expressa e por escrito 
--   de um representante legal da Fiserv ou seus afiliados.
--
--   Name
--   BW_BATCH_LOAD
--
--   Release R22.0.0.0
--   Version B1.001
--   Date    Aug 21 2022
--
--   Source Control
--   RELEASE/HOTFIX  AUTHOR              DESCRIPTION
--   R23.1.2.0       Douglas Simplicio   Implementacao Inicial.
--
--------------------------------------------------------------------
    FUNCTION fnc_<nome-do-pacote> (
        p_<parametro_1>  VARCHAR2,
        p_<parametro_2>  VARCHAR2,
        p_<parametro_n>  VARCHAR2
    )
    RETURN t_tab_<nome-do-pacote> PIPELINED;

END BW_<nome-do-pacote>;
```

### PACKAGE BODY

```sql
CREATE OR REPLACE PACKAGE BODY "BW_<nome-do-pacote>" AS
--------------------------------------------------------------------
--   Copyright (c) 2022-2023 Fiserv, Inc. or its affiliates.,
--   Copyright (c) 1998-2022 RS2 Software p.l.c.,
--   
--   All rights reserved
--   
--   This file is a confidential property of Fiserv or its affiliates.
--   No part thereof may be copied, reproduced, printed
--   or transmitted by any means without express written permission
--   of a legal representative of Fiserv or its affiliates.
--   
--   Todos os direitos reservados
--   
--   Este arquivo e uma propriedade confidencial da Fiserv ou seus afiliados.
--   Nenhuma parte do mesmo pode ser copiado, reproduzido, impresso
--   ou transmitido por qualquer meio sem autorizacao expressa e por escrito 
--   de um representante legal da Fiserv ou seus afiliados.
--
--   Name
--   BW_BATCH_LOAD
--
--   Release R22.0.0.0
--   Version B1.001
--   Date    Aug 21 2022
--
--   Source Control
--   VERSION  RELEASE/HOTFIX  AUTHOR              DESCRIPTION
--    B1.001       R22.0.0.0  Fernando Gasparini  Implementação do código aberto.
--
--------------------------------------------------------------------
FUNCTION fnc_<nome-do-pacote> (
    p_<parametro_1>  VARCHAR2,
    p_<parametro_2>  VARCHAR2,
    p_<parametro_n>  VARCHAR2
)
RETURN t_tab_<nome-do-pacote> PIPELINED
IS
    PRAGMA AUTONOMOUS_TRANSACTION;

    CURSOR cQueryBase_<nome-do-pacote> (
        p<abrev_1>  VARCHAR2,
        p<abrev_2>  VARCHAR2,
        p<abrev_n>  VARCHAR2
    )
    IS
        <query_base>;

    TYPE t_rec_<nome-do-pacote> IS TABLE OF cQueryBase_<nome-do-pacote>%ROWTYPE INDEX BY BINARY_INTEGER;
    tab_<nome-do-pacote> t_rec_<nome-do-pacote>;

    -- Declaracao de variaveis
    v_StationNumber     VARCHAR2(3)  := '911';
    v_init_return       NUMBER       := 0;
    gInitialDateConfig  VARCHAR2(3)  := '';
    v_limit             VARCHAR2(30) := '';
    v_instNbr           VARCHAR2(50);

BEGIN

    bw_prc_res.initGlobalVars (
        p_<parametro_instituicao>,
        v_StationNumber,
        '999999',
        v_init_return
    );

    IF bw_lib_config.get_config_setting(
           'SecureData',
           'Enabled',
           p_<parametro_instituicao>,
           NULL,
           gInitialDateConfig
       ) <> bw_lib_config.c_PROCESS_COMPLETED
    THEN
        gInitialDateConfig := NULL;
    END IF;

    v_instNbr := p_<parametro_instituicao>;

    OPEN cQueryBase_<nome-do-pacote>(
        p_<parametro_1>,
        p_<parametro_2>,
        p_<parametro_n>
    );

    FETCH cQueryBase_<nome-do-pacote>
    BULK COLLECT INTO tab_<nome-do-pacote>
    LIMIT 1000;

    CLOSE cQueryBase_<nome-do-pacote>;

    FOR i IN 1 .. tab_<nome-do-pacote>.COUNT
    LOOP
        -- Regra institution number (somente se query retornar INSTITUTION_NUMBER)
        IF (p_<parametro_instituicao> = '00000000')
           OR (p_<parametro_instituicao> = tab_<nome-do-pacote>(i).INSTITUTION_NUMBER)
        THEN
            PIPE ROW(tab_<nome-do-pacote>(i));
        END IF;
    END LOOP;

    RETURN;
END;

END BW_<nome-do-pacote>;
```

> Se a query **não** retornar a coluna `INSTITUTION_NUMBER`, usar apenas `PIPE ROW(tab_<nome-do-pacote>(i));` sem o `IF`.

### CHAMADA

```sql
SELECT *
FROM TABLE(BW3.BW_<nome-do-pacote>.fnc_<nome-do-pacote>(
    '<valor_1>',
    '<valor_2>',
    '<valor_n>'
));
```

Usar `BW3.BW_<nome-do-pacote>` como placeholder se não informados. Valores devem ser strings ilustrativas seguras.

---

## Regra especial — Institution Number

Quando existir parâmetro relacionado a institution number (`InstNbr`, `institution_number`, `institution`, `instituicao`), usar esse parâmetro em `bw_prc_res.initGlobalVars(...)` e `bw_lib_config.get_config_setting(...)`.

Aplicar filtro de institution no loop somente se a query base retornar a coluna `INSTITUTION_NUMBER`.

---

## Substituição de placeholders na query

Converter placeholders da query base pelos parâmetros equivalentes do cursor:

| Placeholder | Parâmetro do cursor |
|-------------|---------------------|
| `<instituicao>` | `pInst` |
| `<data>` | `pData` |
| `<processo>` | `pProcess` |
| outros | derivar do nome do parâmetro |

---

## Checklist de verificação

Antes de responder com o código final, confirme:

- [ ] Function segue `fnc_<nome-do-pacote>`
- [ ] Retorno segue `t_tab_<nome-do-pacote>`
- [ ] Todos os parâmetros da function são `VARCHAR2`
- [ ] Cursor segue `cQueryBase_<nome-do-pacote>`
- [ ] Parâmetros do cursor seguem `p<abreviacao-parametro>`
- [ ] Type interno segue `t_rec_<nome-do-pacote>`
- [ ] Tabela interna segue `tab_<nome-do-pacote>`
- [ ] Query base inserida no cursor sem `;` final
- [ ] Placeholders substituídos por parâmetros do cursor
- [ ] Saída PIPELINED com mesma quantidade de colunas da query base
- [ ] Saída contém seções `SPEC`, `BODY` e `CHAMADA`
- [ ] Chamada usa `TABLE(...)`
- [ ] `SELECT *` não usado dentro do cursor

---

## Exemplo completo

**Entrada:**

```text
Nome: process_monitor_trans
Parâmetros: InstNbr;dtRef;process
Query:
  SELECT institution_number, file_number, process_name, record_date, processed_transactions
  FROM int_file_log_details
  WHERE institution_number = <instituicao>
    AND record_date = <data>
    AND process_name = <processo>
```

Consulte [./references/example-output.md](./references/example-output.md) para a saída completa esperada.

---

## Continuidade

Após entregar a table function, pergunte:

```text
Deseja criar uma nova table function?
```

Se afirmativo, reinicie o fluxo desde a Etapa 1.

---

## Restrições

- Sempre que esse fluxo for acionado, o código gerado deve seguir rigorosamente as diretrizes e padrões definidos nesta skill, conforme as 3 etapas e regras de nomenclatura estabelecidas. Qualquer desvio, omissão ou alteração fora do escopo definido deve ser evitado.
- Não gerar o cabecalho, com os parâmetros do liquibase no output.
- Não gerar código fora do padrão definido nesta skill
- Não alterar a query de negócio além da substituição de placeholders
- Não criar parâmetros com tipos diferentes de `VARCHAR2`
- Não omitir `SPEC`, `BODY` ou `CHAMADA`
- Não adicionar colunas extras ao retorno
- Não usar nomes genéricos como `cursor1`, `tab1`, `type1`
- Não gerar código se a query base não possuir colunas explícitas
