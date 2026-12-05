# ADR-0010: Padrão híbrido (draw.io + Mermaid + tabelas) para visões C4 de nível System

**Data**: 2026-10-21
**Status**: Aceito
**Contexto**: `fiserv-techdocs.agent.md` (seção "Visões C4 de nível System (C1/C2)"), aplicado inicialmente em `chargeback-api` (APM0002806)
**Decisores**: Usuário responsável pela task, com análise de `fiserv-plan`/`fiserv-techdocs`
**Relacionado**: Seção "Mapeamento de endpoints para análise de impacto" do mesmo agente (mesma lógica de tabela-como-fonte-canônica)

---

## Contexto e problema

Ao documentar o System de um domínio multi-repositório no Backstage (ex.: APM0002806 — 18 Components), surgiu a necessidade de visões C4 de nível 1 (contexto) e nível 2 (containers) fiéis a diagramas de referência já existentes (produzidos em draw.io por arquitetos). Três opções de renderização foram avaliadas:

1. **Apenas draw.io exportado como SVG estático** (`<img>` embutido na página): fiel ao layout original, mas o texto dentro do SVG não é indexado pela busca full-text do TechDocs (que processa o Markdown/HTML da página, não o conteúdo vetorial de uma imagem referenciada).
2. **Apenas Mermaid** (`C4Context`/`C4Container` ou `flowchart`): texto literal no Markdown, portanto sempre pesquisável, mas a sintaxe experimental `C4Context`/`C4Container` do Mermaid renderiza de forma inconsistente entre versões do addon do Backstage, e o layout automático de um `flowchart` com 20-30 elementos fica menos legível que um diagrama desenhado manualmente.
3. **PlantUML/Structurizr (C4-PlantUML)**: layout determinístico e sintaxe C4 nativa, mas exige um serviço de renderização (PlantUML server) no pipeline do TechDocs, que não está provisionado nos Systems corporativos atuais.

## Decisão

Adotar um **padrão híbrido de 3 camadas** para cada visão C1/C2:

1. **SVG do draw.io** como visão principal (fidelidade visual, fonte `.drawio` versionada ao lado).
2. **Mermaid `flowchart` simplificado** (nunca `C4Context`/`C4Container`) como fallback textual, sempre pesquisável pelo indexador do TechDocs.
3. **Tabela de elementos e tabela de relações em Markdown**, tratadas como a **fonte canônica**: o SVG e o Mermaid são derivados delas, nunca o contrário. Divergência entre as três camadas é um critério de qualidade que bloqueia a entrega.

Quando o ambiente de execução do agente tiver o draw.io desktop instalado, a exportação do `.drawio` para `.drawio.svg` é feita de forma automática via modo headless (`draw.io -x -f svg -o saida.svg entrada.drawio`), sem depender de um passo manual do usuário. Na ausência dessa ferramenta, o agente gera apenas o `.drawio` e declara no relatório final que o SVG depende de exportação manual.

## Alternativas consideradas

| Opção | Prós | Contras |
|---|---|---|
| Apenas draw.io + SVG | Fidelidade visual máxima | Conteúdo do diagrama fica fora da busca do Backstage |
| Apenas Mermaid (`C4Context`) | Sempre pesquisável, sintaxe C4 nativa | Renderização inconsistente entre versões do addon; experimental |
| Apenas Mermaid (`flowchart`) | Sempre pesquisável, estável | Layout automático menos legível que um diagrama desenhado para >15 elementos |
| PlantUML/C4-PlantUML | Layout determinístico, sintaxe C4 nativa | Exige serviço de renderização adicional no pipeline do TechDocs, não provisionado |
| **Híbrido (escolhida)**: draw.io + Mermaid + tabelas canônicas | Fidelidade visual **e** busca funcionando; tabelas garantem consistência e servem de matriz de impacto reaproveitável | Manutenção de 3 artefatos por visão; mitigado pela regra de sincronia como critério de qualidade obrigatório |

## Consequências

**Positivas**:
- A aba "Docs" do System no Backstage mostra o diagrama fiel ao original e, ao mesmo tempo, o conteúdo fica localizável pela busca.
- As tabelas, por serem a fonte canônica, também alimentam o mapa de impacto (`docs/system/impact-map.md`) sem duplicação de esforço.
- A exportação automática via draw.io headless elimina o passo manual sempre que a ferramenta estiver disponível no ambiente.

**Negativas / riscos**:
- Três artefatos por visão aumentam o esforço de manutenção; se a regra de sincronia não for seguida, SVG/Mermaid/tabela podem divergir silenciosamente ao longo do tempo.
- O SVG exportado pelo draw.io embute o XML original como metadado, o que aumenta o tamanho do arquivo (centenas de KB) — aceitável para documentação, mas não deve ser usado como padrão para imagens de UI de produto.
- Ambientes sem draw.io desktop/CLI equivalente exigem o passo manual de exportação, reintroduzindo uma dependência humana no fluxo.

## Referências

- `fiserv-techdocs.agent.md`, seção "Visões C4 de nível System (C1/C2) — padrão híbrido"
- Aplicação de referência: `chargeback-api/docs/system/` (APM0002806)
