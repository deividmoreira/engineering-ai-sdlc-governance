---
applies-to: "**/*.sql, **/*.pks, **/*.pkb, docs/context/plsql-package-inventory.md"
---

# PL/SQL Instructions

Use estas instruções quando a mudança tocar código PL/SQL.

## Objetivo

Padronizar decisões e respostas do agente para código PL/SQL. Versão suportada: Oracle Database 19c.

## Regras de Atualização do index.md
Ao documentar um novo package, o agent DEVE atualizar `docs/index.md` seguindo estas regras:

### Agrupamento por Categoria
1. Ler a coluna "Categoria" do inventário (`docs/context/plsql-package-inventory.md`)
2. Localizar a seção colapsável correspondente no `index.md`
3. Se a seção da Categoria NÃO existir, criar nova seção `??? note "Categoria (N packages)"`
4. Inserir a linha do package na tabela interna da seção correta
5. Atualizar o contador no título da seção: `"Bandeiras (98 packages)"`

### Regras de Status
| Condição | Status | Ícone |
|----------|--------|-------|
| Package documentado (arquivo .md existe) | Documentado | ✅ |
| Package ativo, sem doc | Pendente | ⏳ |
| Categoria = "Não utilizado / Inativo" | DEPRECATED | ⚠️ |

### Regras de Ordenação
- Categorias: ordem alfabética, exceto "Não utilizado / Inativo" que fica sempre no final
- Packages dentro de cada categoria: documentados primeiro, depois pendentes (ambos em ordem alfabética)

### Colapsamento
- Categorias com 1+ packages documentados: usar `???+ note` (aberto por padrão)
- Categorias sem nenhum package documentado: usar `??? note` (fechado por padrão)
- Categoria "Não utilizado / Inativo": usar `??? danger` (fechado, vermelho)

### Resumo (topo da página)
Atualizar a tabela de métricas no topo:
- Total de Packages: contar linhas únicas (por nome de package) no inventário
- Categorias: contar valores distintos na coluna Categoria
- Documentados: contar arquivos .md existentes em `docs/packages/`
- Pendentes: Total - Documentados - Deprecated
- Deprecated: contar packages com Categoria = "Não utilizado / Inativo"

## Contexto Obrigatório para gerar Documentação

Antes de gerar documentação para qualquer package PL/SQL deste projeto, o agent DEVE:

1. **Ler o inventário de contexto**: `docs/context/plsql-package-inventory.md`
2. **Identificar o package na planilha** pelo nome exato (coluna "Package")
3. **Extrair os metadados de negócio**: Categoria, Subcategoria, Detalhamento, Jobs associados, File Paths
4. **NÃO pesquisar em fontes externas** — todo o contexto necessário está no inventário

## Regras de Documentação no fiserv-techdocs

### Packages Ativos
- Usar Categoria/Subcategoria como seção "Domínio de Negócio" na doc
- Incluir Jobs associados (coluna Job) na seção "Scheduling/Orquestração"
- Incluir File_path e File_mask na seção "I/O — Arquivos"
- Procedure é o ponto de entrada — documentar como "Entry Point"

### Packages Inativos (Categoria = "Não utilizado / Inativo")
- Marcar como `⚠️ DEPRECATED` no topo da documentação
- Não gerar documentação detalhada de procedures
- Registrar apenas: nome, status, última referência conhecida

### Packages Core / Lib
- Documentar como "Biblioteca Compartilhada"
- Listar os packages que dependem dele (cross-reference no inventário)

## Estrutura de Saída Esperada no fiserv-techdocs

Para cada package documentado, gerar:
docs/packages/{package-name-lowercase}.md

docs/packages/{package-name-lowercase}.md

## Diretrizes

### Linguagem e estilo
- Escreva código compatível com Oracle 19c
- Prefira encapsular regras de negócio em `PACKAGE` / `PACKAGE BODY`
- Use `PROCEDURE` para rotinas operacionais e `FUNCTION` apenas quando houver retorno claro e sem efeitos colaterais relevantes
- Naming:
  - parâmetros: prefixo `p_`
  - variáveis locais: prefixo `v_`
  - cursores: prefixo `c_`
  - records/tab types: prefixos `r_`, `t_` ou nomes equivalentes consistentes
  - exceções: prefixo `err_`
- Use nomes descritivos e consistentes com o domínio funcional
- Mantenha palavras-chave SQL/PLSQL em maiúsculas
- Padronize indentação e alinhamento de blocos `BEGIN/END`, `LOOP`, `IF`, `EXCEPTION`
- Comentários devem ser objetivos, úteis e preferencialmente em português quando seguirem o padrão já adotado no sistema

### Tipagem
- Prefira tipos ancorados com `%TYPE` e `%ROWTYPE` para reduzir acoplamento com mudanças de schema
- Use `RECORD` e `TABLE` types quando necessário para processamento em lote
- Evite declarar tamanhos arbitrários quando o tipo puder ser derivado da tabela
- Use `NUMBER`, `VARCHAR2`, `DATE`, `TIMESTAMP` de forma explícita e coerente com o modelo de dados

### Null safety e contratos
- Valide parâmetros de entrada no início da rotina, principalmente em interfaces públicas
- Não assuma que parâmetros `IN` sempre virão preenchidos
- Defina comportamento explícito para valores `NULL`
- Evite propagar `NULL` sem necessidade quando um valor default fizer sentido de negócio
- Documente premissas importantes sobre parâmetros e retornos

### Estrutura de código
- Separe claramente:
  - declaração de variáveis
  - inicialização
  - processamento principal
  - tratamento de exceções
- Prefira rotinas menores e coesas
- Evite blocos muito extensos dentro de uma única procedure
- Extraia trechos repetidos para procedures internas ou rotinas do package
- Mantenha a responsabilidade de cada procedure clara: carga, transformação, controle, log, atualização ou fechamento

### Cursores e processamento em lote
- Prefira `BULK COLLECT` com `LIMIT` para grandes volumes
- Use `FORALL` para operações de `INSERT`, `UPDATE` e `DELETE` em lote quando aplicável
- Evite loops linha a linha (`row-by-row`) quando houver alternativa set-based ou batch
- Sempre avalie se uma única instrução SQL resolve melhor do que um cursor com processamento procedural
- Ao usar `BULK COLLECT`, processe em blocos e encerre o loop com `EXIT WHEN collection.COUNT = 0`
- Defina `LIMIT` coerente com volume, memória disponível e complexidade do processamento
- Evite carregar volumes muito grandes em memória de uma só vez
- Limpe coleções quando necessário para reduzir consumo de PGA
- Ao usar `FORALL`, trate exceções em lote com `SAVE EXCEPTIONS` quando o cenário exigir processamento parcial
- Não use `COMMIT` dentro de loops, exceto quando houver requisito técnico e funcional claramente justificado
- Garanta que a estratégia de commit seja consistente com reprocessamento, idempotência e controle transacional

### Performance
- Prefira processamento set-based sempre que possível; SQL bem escrito costuma performar melhor que lógica procedural linha a linha
- Use `BULK COLLECT` apenas quando houver ganho real; para volumes pequenos ou lógica simples, complexidade extra pode não compensar
- Combine `BULK COLLECT ... LIMIT` com `FORALL` para reduzir trocas de contexto entre PL/SQL e SQL
- Evite `SELECT *`; selecione apenas as colunas necessárias
- Evite consultas repetidas dentro de loops quando os dados puderem ser obtidos antes, em lote ou por junção
- Reduza chamadas redundantes a funções, procedures e acessos a tabelas dentro de laços
- Avalie o impacto de `COMMIT` e `ROLLBACK`; transações excessivamente fragmentadas degradam performance e dificultam recuperação
- Em cargas altas, prefira atualizar status/logs em pontos de controle bem definidos, e não a cada registro processado
- Use coleções tipadas adequadamente e com estrutura compatível com o volume esperado
- Em processamento massivo, monitore consumo de memória ao definir o `LIMIT` do `BULK COLLECT`; valores muito altos podem piorar a performance
- Evite construir blocos dinâmicos desnecessariamente; prefira SQL estático quando possível
- Use SQL dinâmico apenas quando houver real necessidade de flexibilidade estrutural
- Evite conversões implícitas de tipos em filtros, joins e comparações, pois podem impedir uso eficiente de índices
- Garanta que filtros e joins usem colunas corretamente tipadas e compatíveis
- Ao processar em threads ou jobs paralelos, cuide para não introduzir contenção em tabelas de controle, logs ou atualização de status
- Considere impacto de concorrência, bloqueios e disputa por recursos ao paralelizar rotinas
- Reaproveite dados já carregados em memória quando fizer sentido, evitando novo acesso ao banco sem necessidade
- Para rotinas críticas, valide plano de execução, cardinalidade, uso de índices e estatísticas antes de concluir que o gargalo está no PL/SQL
- Instrumente rotinas longas com logs objetivos de início, fim, volumes processados e pontos de falha, sem exagerar no nível de detalhe
- Evite `DBMS_OUTPUT` como mecanismo principal de diagnóstico em rotinas batch, concorrentes ou agendadas
- Em `FORALL`, use `SAVE EXCEPTIONS` com critério; ele ajuda na resiliência, mas adiciona custo e exige tratamento consistente
- Quando houver grande volume de exceções por linha, reavalie a estratégia de carga, validação prévia e saneamento de dados
- Se a rotina percorrer grandes volumes com cursor, evite lógica complexa demais dentro do loop; mova validações e transformações que puderem ser feitas em SQL
- Sempre diferencie otimização real de micro-otimização; priorize os maiores gargalos: acesso a dados, estratégia de lote, commit, concorrência e desenho SQL

### Transações e consistência
- Faça `COMMIT` e `ROLLBACK` de forma explícita e criteriosa
- Evite `COMMIT` em procedures utilitárias reutilizáveis, salvo quando a responsabilidade transacional da rotina for explicitamente essa
- Preserve consistência entre tabelas de negócio, controle e log
- Em rotinas batch, defina claramente a unidade transacional
- Considere comportamento em reprocessamento e execução parcial

### Tratamento de exceções
- Sempre trate exceções de forma compatível com a criticidade da rotina
- Evite `WHEN OTHERS THEN NULL`
- Quando usar `WHEN OTHERS`, registre contexto suficiente e relance a exceção quando necessário
- Prefira exceções nomeadas para cenários de negócio conhecidos
- Diferencie erro técnico de erro funcional
- Garanta que logs de erro contenham informações úteis para diagnóstico, como etapa, parâmetros principais e mensagem original
- Preserve `SQLERRM` e, quando necessário, `DBMS_UTILITY.FORMAT_ERROR_BACKTRACE`

### Logging, rastreabilidade e observabilidade
- Mantenha padrão consistente de logs em rotinas batch e integrações
- Registre eventos relevantes: início, fim, quantidades processadas, falhas e status final
- Evite excesso de log em loops de alto volume
- Quando aplicável, utilize identificadores de processo, thread, instituição, data de processamento e arquivo para rastreabilidade
- Mensagens de log devem ser claras, objetivas e acionáveis

### Concorrência e jobs
- Em rotinas com paralelismo, deixe clara a estratégia de particionamento por thread/job
- Evite mistura de responsabilidades entre processo pai e processos filhos
- Garanta isolamento adequado de contexto por thread, incluindo identificadores de processo, arquivo e faixas de dados
- Proteja atualizações em tabelas de controle para evitar condição de corrida
- Sempre considere idempotência e reprocessamento em rotinas agendadas

### Manutenibilidade
- Escreva código pensando em suporte e evolução
- Evite regras de negócio implícitas ou escondidas em trechos muito específicos
- Prefira constantes nomeadas a literais mágicos
- Documente decisões não óbvias, principalmente exceções ao padrão
- Preserve consistência com convenções já estabelecidas no sistema, salvo quando houver oportunidade clara de melhoria estrutural

## Skills relacionadas

- **plsql-performance** — Para análise aprofundada de performance com base no plano de execução (EXPLAIN PLAN / DBMS_XPLAN), use a skill `/plsql-performance`. Ela conduz o diagnóstico estruturado de gargalos, recomendações de índices, bulk operations e entrega a versão otimizada do código.

## O que evitar
- `SELECT *` sem necessidade
- `WHEN OTHERS THEN NULL`
- `COMMIT` dentro de loops sem justificativa
- cursores aninhados sem necessidade clara
- SQL dinâmico sem necessidade real
- lógica de negócio crítica espalhada em triggers quando ela puder ficar em packages
- funções com efeitos colaterais relevantes sendo chamadas em SQL
- duplicação de regras de validação em múltiplos pontos do fluxo

## Preferências de resposta do agente
- Ao sugerir mudanças, explique de forma objetiva o motivo técnico
- Quando houver trade-off, explicite a decisão adotada
- Em refatorações, preserve comportamento funcional existente, salvo pedido em contrário
- Se identificar risco de performance, concorrência ou consistência transacional, destaque isso explicitamente
- Se houver mais de uma opção válida, priorize a mais simples, legível e segura para Oracle 19c
