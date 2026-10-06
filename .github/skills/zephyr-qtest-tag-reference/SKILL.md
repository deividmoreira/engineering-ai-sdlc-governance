---
name: "zephyr-qtest-tag-reference"
description: "Referência autoritativa e autocontida das regras das tags Gherkin do Zephyr (@Zephyr:*) e do qTest (@qTest:*) — sintaxe, obrigatoriedade, nível (Feature/Scenario), codificação, regras de validação e mensagens de erro. Use ao migrar tags legadas do Zephyr em arquivos .feature para tags do qTest, ou ao explicar o que uma tag @Zephyr/@qTest faz. Este arquivo NÃO depende de nenhum outro arquivo deste ou de qualquer outro repositório — trate-o como a fonte única da verdade."
---

# Referência Determinística de Tags Zephyr -> qTest

Este arquivo é a fonte única da verdade para migração. Se qualquer outro documento divergir, este arquivo prevalece.

## Guardrails

- Escopo: apenas edição de tags em arquivos .feature.
- Proibido: executar terminal/CLI.
- Proibido: inventar tags fora da allowlist abaixo.
- Proibido: inventar valores para campos sem informação suficiente.
- Se faltar dado obrigatório, interromper e perguntar ao usuário.

## Regras globais

- Primeira linha deve ser #language: en.
- Valores de tags não podem conter espaço cru; substituir espaço por underscore (_).
- Herança de tags: tags em Feature valem para Scenarios, exceto quando o Scenario sobrescreve.
- Em blocos de tags de Feature, preservar tags sem prefixo @qTest (ex.: @Login, @playwright) no topo do bloco.
- Em blocos de tags de Feature, escrever as tags @qTest após as tags sem prefixo @qTest, para que a linha imediatamente acima de Feature seja @qTest:* (ou @ignore, quando aplicável).
- Os nomes de features que tenham o caracter: "_" precisam ser subistituídos por um " " (espaço em branco). Ex: "Feature: X_X_X" deve ficar "Feature: X X X"

## Regras de codificação (obrigatórias)

- A migração deve preservar exatamente o charset original de cada arquivo.
- Não converter charset durante leitura/escrita (ex.: Windows-1252 -> UTF-8) sem solicitação explícita do usuário.
- Não alterar corpo de passos/cenários; apenas tags. Qualquer mudança textual fora de tags é inválida.
- Se o arquivo já apresentar sinais de mojibake (ex.: "geraÃ§Ã£o", "transaÃ§Ãµes", "â€“", "â€™"), interromper a migração e pedir direcionamento do usuário antes de salvar.

## Allowlist oficial qTest (únicas tags permitidas)

Observação: esta allowlist controla apenas tags @qTest e tags estruturais permitidas (@Id, @TestCaseKey, @UserTestCaseID, @ignore). Tags de domínio sem prefixo @qTest (ex.: @Login, @playwright) devem ser preservadas no nível de Feature e não entram como criação de nova tag qTest.

### Feature
- @qTest:ProjectKey=<num> (obrigatória)
- @qTest:ProjectLabel=<txt> (obrigatória nesta migração)
- @qTest:Modules=/Path (obrigatória)
- @qTest:Priority=<val> (obrigatória em Feature ou Scenario)
- @qTest:Description=<txt> (opcional)
- @qTest:Application=<val> (opcional)
- @qTest:Automated=<val> (obrigatória nesta migração)
- @qTest:Automation_Candidate=<val> (obrigatória nesta migração)
- @qTest:Automation_Tool=<val> (obrigatória nesta migração)
- @ignore (opcional)

### Scenario
- @Id=<num> (opcional)
- @TestCaseKey=<PID> (opcional; formato válido como TC-860)
- @UserTestCaseID=<val> (opcional)
- @qTest:Priority=<val> (opcional se já herdada da Feature)
- @qTest:Description=<txt> (opcional)
- @qTest:Application=<val> (opcional)
- @qTest:Automated=<val> (opcional se já herdada da Feature)
- @qTest:Automation_Candidate=<val> (opcional se já herdada da Feature)
- @qTest:Automation_Tool=<val> (opcional se já herdada da Feature)
- @ignore (opcional)

Qualquer outra tag qTest deve ser tratada como inválida para esta migração.

## Valores de referência

- Priority: High, Medium, Low, Critical, Undecided
- Status: Approved, Draft, Ready, Future, Under Review
- Automated: Yes_-_Full, Yes_-_Partial, No
- Automation_Candidate: Yes_-_In_Release, Yes_-_Post_Release, No_-_Not_Automatable

## Tags Zephyr de origem (legado)

- @Zephyr:ProjectKey
- @Zephyr:Folder
- @Zephyr:Priority
- @Zephyr:Status
- @Zephyr:CustomFields
- @Zephyr:IssueLinks
- @TestCaseKey (legado, ex.: LBT-T1493)

## Mapeamento fechado Zephyr -> qTest

- @Zephyr:ProjectKey -> @qTest:ProjectLabel (preserva valor)
- @Zephyr:Folder -> @qTest:Modules (preserva valor)
- @Zephyr:Priority -> @qTest:Priority (normalizar para valores válidos)
- @Zephyr:Status -> remover (sem equivalente no qTest)
- @Zephyr:IssueLinks -> remover (sem equivalente)
- @TestCaseKey legado no formato PROJ-T123 -> @UserTestCaseID com mesmo valor
- @Zephyr:CustomFields com Automation=<valor> -> derivar @qTest:Automated e @qTest:Automation_Candidate

Regra adicional desta migração:
- @qTest:ProjectKey deve sempre ser perguntada ao usuário como ID numérico.

Normalização obrigatória de prioridade:
- Normal -> Medium
- Nao_Definida, Undefined, N/A -> Undecided

## Derivação de Automation

- Pending -> Automated=Yes_-_Partial, Automation_Candidate=Yes_-_In_Release
- Fuzzing -> Automated=Yes_-_Partial, Automation_Candidate=Yes_-_In_Release
- Automated -> Automated=Yes_-_Full, Automation_Candidate=Yes_-_In_Release
- Non-Automatable -> Automated=No, Automation_Candidate=No_-_Not_Automatable
- Undefined ou valor não mapeado -> Automated=No, Automation_Candidate=No_-_Not_Automatable

Regra anti-invenção: para qualquer valor fora do mapeamento, usar apenas defaults definidos acima.

## Inputs obrigatórios por execução

Para cada novo pedido de migração, perguntar novamente:
1. @qTest:ProjectKey (numérico)
2. @qTest:Application (aceitar entrada com espaços; normalizar para underscore)
3. Framework (web/api/mobile/other) para @qTest:Automation_Tool:
   - web -> BRA_Framework-Web
   - api -> BRA_Framework-API
   - mobile -> BRA_Framework-Mobile
   - other -> other

Nunca reutilizar automaticamente valor de execução anterior.

## Determinismo de saída

### Precedência de grupos em Feature
1. Primeiro: tags sem prefixo @qTest já existentes no arquivo (preservar e manter ordem relativa original).
2. Depois: tags @qTest na ordem canônica abaixo.
3. Consequência obrigatória: a última tag antes de Feature deve ser @qTest:* (ou @ignore, quando presente por último na ordem canônica).

### Ordem canônica em Feature
1. @qTest:ProjectKey
2. @qTest:ProjectLabel
3. @qTest:Modules
4. @qTest:Priority
5. @qTest:Description
6. @qTest:Application
7. @qTest:Automated
8. @qTest:Automation_Candidate
9. @qTest:Automation_Tool
10. @ignore

### Ordem canônica em Scenario
1. @Id
2. @TestCaseKey
3. @UserTestCaseID
4. @qTest:Priority
5. @qTest:Description
6. @qTest:Application
7. @qTest:Automated
8. @qTest:Automation_Candidate
9. @qTest:Automation_Tool
10. @ignore

## Checklist de validação antes de salvar

- Nenhuma tag fora da allowlist qTest.
- Nenhuma tag @Zephyr:* remanescente.
- Tags sem prefixo @qTest existentes na Feature preservadas (sem conversão para @qTest e sem remoção).
- Em Feature com tags mistas, tags sem prefixo @qTest posicionadas acima das tags @qTest.
- A linha imediatamente acima de Feature é @qTest:* (ou @ignore quando for a última tag canônica).
- Sem espaços crus em valores de tags.
- @qTest:ProjectKey presente na Feature.
- @qTest:ProjectLabel presente na Feature.
- @qTest:Modules presente na Feature.
- @qTest:Priority presente em Feature ou em cada Scenario.
- @qTest:Automated, @qTest:Automation_Candidate e @qTest:Automation_Tool presentes em Feature ou Scenario.
- #language: en preservado na primeira linha.
- Charset de saída idêntico ao charset de entrada.
- Nenhum marcador de mojibake introduzido pela edição (ex.: "Ã", "Â", "â€“", "â€™").
