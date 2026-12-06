# Visões C4 do System

## Visões C4 de nível System (C1/C2) — padrão híbrido

Quando o repositório **define** uma entidade `kind: System` no `catalog-info.yml` (ou seja, é o dono do System, não apenas um Component que referencia um `system:` existente), documente também as visões C4 **C1 (contexto)** e **C2 (containers)** desse System, além da documentação de Component já coberta nas seções anteriores.

### Estrutura obrigatória — 3 camadas por visão

Cada visão (`docs/system/c1-system-context.md`, `docs/system/c2-containers.md`) contém, nesta ordem:

1. **Visão principal — SVG do draw.io** (`![C1 ...](assets/c1-system-context.drawio.svg)`), fiel ao layout de referência quando houver um diagrama/imagem fornecido pelo usuário. A fonte editável (`assets/*.drawio`) é sempre versionada junto do SVG.
2. **Visão textual — Mermaid simplificado**, em bloco ` ```mermaid flowchart TB ` com `classDef` para diferenciar pessoa, sistema/component interno e sistema externo (e, no C2, container de banco de dados). **Nunca** use a sintaxe `C4Context`/`C4Container` do Mermaid — é experimental e renderiza de forma inconsistente entre versões do addon; prefira `flowchart` com `classDef` e, no C2, `subgraph` por camada quando houver mais de ~15 elementos.
3. **Tabela de elementos** (nome, tipo, APM quando aplicável, descrição) e **tabela de relações** (origem, destino, descrição/mecanismo). Estas tabelas são a **fonte canônica**: o SVG e o Mermaid são derivados delas, nunca o contrário.

### Regra de sincronia (critério de qualidade obrigatório)

- Todo elemento da tabela aparece no SVG e no Mermaid, e vice-versa — nenhuma das três camadas pode omitir um elemento que as outras duas têm.
- O Mermaid pode agrupar/simplificar relações (ex.: várias chamadas REST entre os mesmos dois nós viram uma única aresta), mas não pode omitir um elemento inteiro.
- Se uma relação ou elemento não puder ser confirmado lendo o código (ex.: integração só documentada em diagrama fornecido pelo usuário, sem Feign client/controller correspondente), marque explicitamente como "mecanismo não confirmado via código" na tabela e, se possível, com estilo tracejado no SVG/Mermaid — nunca apresente como fato confirmado algo que veio só de uma imagem de referência.

### Geração do SVG

1. **Prefira os `.drawio` originais**, se o usuário já tiver a fonte do diagrama de referência.
2. **Na ausência de original**: gere o XML `mxGraphModel` (programaticamente, com um script auxiliar se necessário) representando os elementos e relações das tabelas canônicas.
3. **Exportação para SVG**: se o ambiente tiver o draw.io desktop instalado (`/Applications/draw.io.app` no macOS, ou equivalente), use o modo headless (`draw.io -x -f svg -o saida.drawio.svg entrada.drawio`) para gerar o SVG automaticamente — não é necessário passo manual do usuário quando essa ferramenta está disponível. **Valide o resultado** exportando também um PNG de preview (`-f png`) e inspecionando visualmente antes de declarar a etapa concluída.
4. Se não houver draw.io desktop nem CLI equivalente disponível no ambiente, gere apenas o `.drawio` e informe no relatório final que o `.drawio.svg` ainda precisa ser exportado manualmente (abrir no VS Code com a extensão Draw.io Integration, ou em app.diagrams.net, e "File > Export as > SVG").

### Convenções

- Namespace `external` para `kind: System` de sistemas de terceiros/outros domínios — nunca reutilize o namespace `default` para eles, para não colidir com entidades que outro time já tenha registrado com o mesmo nome lógico.
- `labels.apm: APM-TBD` quando o APM do sistema externo não for conhecido — nunca invente um código de APM.
- **GR-SEC-01 nas três camadas**: nenhuma das três (SVG, Mermaid, tabelas) pode conter hostname, IP, nome de schema real, string de conexão ou credencial. Use apenas nomes lógicos de sistema/serviço.
- `owner` de System externo recém-criado: se o time dono real for desconhecido, use um owner temporário (ex.: o grupo do próprio domínio que está documentando) e declare explicitamente na `description` que é um owner provisório — nunca deixe `owner` vazio nem aponte para um grupo inexistente, pois isso quebra a referência no catálogo.

### Sistemas internos sem Resource/Component dedicado

Quando o diagrama de referência mostrar uma integração para a qual não existe (ainda) `Resource`/`Component`/`dependsOn`/`consumesApis` no catálogo, **não invente** essas entidades no `catalog-info.yml` apenas para fechar o grafo visual. Registre a relação apenas nas tabelas de elementos/relações do C1/C2, com a limitação explícita de que não foi confirmada via código.

---

## Critérios de qualidade adicionais (Visões C4 de System)

- [ ] As 3 camadas (SVG, Mermaid, tabelas) existem para C1 e C2 e estão sincronizadas (mesmos elementos)
- [ ] Mermaid usa `flowchart`/`classDef`, nunca `C4Context`/`C4Container`
- [ ] C2 agrupa por camada (`subgraph`) quando há mais de ~15 elementos
- [ ] Toda relação não confirmada via código está marcada como tal nas 3 camadas
- [ ] Nenhum host, IP, schema real ou credencial em nenhuma das 3 camadas
- [ ] Sistemas externos usam `namespace: external`; APM desconhecido usa `APM-TBD`
- [ ] Nenhuma entidade `Resource`/`Component`/`dependsOn` foi inventada só para fechar o grafo visual
- [ ] Relatório final indica se o `.drawio.svg` foi exportado automaticamente ou ainda depende de exportação manual
