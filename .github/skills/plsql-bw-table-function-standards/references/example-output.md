# Exemplo de saída completa — plsql-bw-table-function-standards

## Entrada simulada

```text
Nome do pacote: process_monitor_trans
Parâmetros:     InstNbr;dtRef;process
Query base:
  SELECT
      institution_number,
      file_number,
      process_name,
      record_date,
      processed_transactions
  FROM int_file_log_details
  WHERE institution_number = <instituicao>
    AND record_date = <data>
    AND process_name = <processo>
```

---

## PACKAGE SPECIFICATION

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

---

## PACKAGE BODY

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

---

## CHAMADA

```sql
SELECT *
FROM TABLE(BW3.<package>.fnc_process_monitor_trans(
    '00000000',
    '20250205',
    '000000'
));
```
