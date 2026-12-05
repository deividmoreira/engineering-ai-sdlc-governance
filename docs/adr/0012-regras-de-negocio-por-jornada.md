# ADR-0012: Regras de negócio por jornada, em duas camadas

**Data**: 2026-11-10
**Status**: Aceito
**Contexto**: onefiserv-flow-framework (agentes Fiserv SDLC) + piloto APM0002806 (Chargeback)
**Decisores**: fiserv-plan (avaliação automatizada), liderança de engenharia (feedback informal após demo do TechDocs do APM)
**Spike relacionado**: nenhum — evolução direta da ADR-0011

---

## Contexto e problema

A ADR-0011 criou a base de conhecimento de contexto de engenharia por APM, com regras de negócio (`RN-NNN`) registradas em `docs/context/domains/<dominio>.md`, no nível de **capacidade** (ex.: "o serviço expõe um endpoint por bandeira/etapa"). Após apresentar o TechDocs do APM0002806 à liderança, o feedback foi positivo, mas pediu granularidade maior: a regra de negócio precisa aparecer **por jornada** (como a liderança pensa o processo), com o nível de detalhe de condição → resultado, extraído diretamente do código — não apenas a existência do endpoint.

O formato atual tem duas limitações para esse objetivo: (1) `journeys.md` descreve apenas a sequência de Components, sem as regras aplicadas em cada etapa; (2) `domains/` registra a regra no nível de capacidade, e o próprio conteúdo hoje admite que "regras específicas por bandeira/etapa não foram extraídas" (`chargeback-docs-apm/docs/context/domains/core-chargeback-actions.md`).

**Drivers de decisão**:
- Atender ao pedido da liderança sem perder o uso já existente do contexto por agentes de código (`[C][I][X][O]`, hierarquia de verdade, RAG)
- Produzir uma regra ao mesmo tempo legível por quem não lê código (liderança) e auditável por quem lê (engenharia/`fiserv-context-auditor`)
- Não quebrar APMs que já usam o formato da ADR-0011

---

## Opções consideradas

### Opção 1 — Detalhar `domains/` no lugar, sem mudar a estrutura de jornadas

Manter as regras em `domains/`, apenas aumentando o nível de detalhe de cada `RN-NNN` (condição, resultado, `arquivo:linha`).

**Prós**: menor mudança estrutural; nenhum arquivo novo.
**Contras**: a liderança lê por jornada, não por domínio técnico; uma jornada que atravessa vários domínios (ex.: disputa Visa, que toca `chargeback-api`, `brand-integration-api` e `chargeback-document-api`) continuaria fragmentada em arquivos distintos sem um fio condutor.

### Opção 2 — Página por jornada + catálogo único, com `domains/` como índice

Cada jornada ganha uma página própria (`docs/context/journeys/JRN-NNN-slug.md`) com os cartões de regra descobertos nela. Um catálogo único (`business-rules.md`) indexa todas as regras por jornada, tipo, criticidade e bandeira. `domains/` deixa de definir regras e passa a ser um índice que aponta para a jornada onde cada regra foi definida.

**Prós**: atende à leitura por jornada (pedido da liderança) sem perder a visão transversal (catálogo, para engenharia/RAG); cada regra tem uma única definição, preservando a unicidade de ID já exigida pela ADR-0011.
**Contras**: mais um tipo de arquivo (`journeys/`) e mais disciplina de manutenção (garantir que o catálogo nunca diverge da jornada).

### Opção 3 — Só o catálogo único, sem página por jornada

Um único `business-rules.md` com todas as regras, agrupadas por jornada dentro do mesmo arquivo.

**Prós**: menos arquivos.
**Contras**: um catálogo com centenas de regras (18 Components) se torna ilegível em um único documento; pior para chunking RAG (um H2 por regra em um arquivo gigante ainda funciona tecnicamente, mas a leitura humana por jornada fica pior que a Opção 2).

---

## Decisão

**Opção escolhida**: Opção 2 — página por jornada + catálogo único, com `domains/` reduzido a índice.

### Justificativa

Atende exatamente ao que a liderança pediu (ler por jornada) sem abrir mão da visão transversal que a engenharia e um RAG futuro precisam (catálogo por tipo/criticidade/bandeira). Preserva a unicidade de ID da ADR-0011 ao definir, de forma explícita, que toda regra tem **uma única definição**, na jornada primária.

Decisões complementares tomadas junto com a escolha acima:

1. **Regra tem uma única definição**: o cartão `## RN-NNN` só existe na página da jornada primária; o catálogo e `domains/` sempre referenciam por link. Isso evita divergência de conteúdo entre duas cópias da mesma regra.
2. **Teste automatizado não eleva confiança**: um teste unitário/integração não é uma fonte independente do código — ele exercita o mesmo código que já foi lido. Por isso, a presença de teste é registrada como "Evidência de teste" no cartão, mas não transforma `[I]` em `[C]`. Confiança `[C]` continua exigindo uma segunda fonte independente (JIRA, confirmação do owner, ou observação em execução).
3. **Retrocompatibilidade por construção**: todas as checagens novas do validador (`scripts/validate-engineering-context.sh`) e a nova verificação do auditor (V10) só se aplicam quando `docs/context/journeys/` existe no repositório. Um APM que ainda usa só `domains/` (formato da ADR-0011) continua válido, sem necessidade de migração forçada.
4. **Skill nova, em vez de ampliar `engineering-context`**: a skill `engineering-context` permanece como a referência de convenções compartilhadas (confiança, proveniência, UAT, frontmatter). A skill nova `business-rules-extraction` concentra especificamente a taxonomia de regra, as heurísticas de busca por stack e o formato do cartão — evita que `engineering-context` vire ao mesmo tempo um manual de convenções genéricas e um manual de extração de regras, dois públicos de leitura diferentes.
5. **Segurança reforçada**: a skill nova proíbe explicitamente copiar valor literal de teste, fixture, properties ou retorno de UAT no cartão de regra — descrever a condição, nunca o dado. Isso é verificado pela mesma checagem V8 (segurança) já existente em `engineering-context`, agora também aplicada a `journeys/` e `business-rules.md`.

### Condições de revisão

Esta decisão deve ser revisada se:
- O piloto no APM0002806 (todas as jornadas) revelar que a separação catálogo/jornada gera divergência de conteúdo apesar da checagem determinística (C2)
- Um segundo APM piloto mostrar que a granularidade de jornada não generaliza (ex.: aplicações sem fluxo ponta a ponta observável, como bibliotecas compartilhadas)

---

## Consequências

### Positivas
- A liderança passa a ler o TechDocs do APM por jornada, com a regra de negócio explícita em linguagem acessível
- A engenharia mantém a rastreabilidade `arquivo:linha` necessária para confiar na documentação ao alterar código
- APMs já levantados no formato da ADR-0011 continuam válidos sem migração obrigatória

### Negativas / Limitações
- Mais um tipo de artefato (`journeys/`) aumenta a superfície de manutenção do framework e do levantamento
- O piloto cobrindo todas as jornadas de um APM com 18 Components é um esforço considerável, executado em lotes

### Riscos
- Divergência entre o catálogo e a jornada (regra referenciada mas não definida, ou definida duas vezes) → mitigado pelas checagens determinísticas C1–C5 no validador, executadas antes de qualquer auditoria por modelo
- Regra alucinada (rastreabilidade técnica inexistente) → mitigado pela checagem C1 (campo obrigatório) e pela V10 do auditor, que reabre a fonte de cada regra amostrada

---

## Implementação

**Passos de implementação** (ver `docs/plans/feature__techdocs-apm-context_regras-de-negocio-por-jornada-plan_v1.md`):
1. Skill `business-rules-extraction` e esta ADR
2. Templates (`journeys/`, `business-rules.md`, `domains/` como índice) e atualização do contrato de `engineering-context`
3. `fiserv-context-discovery` (Fase 4 reescrita, parâmetros `Foco`/`Jornadas`)
4. `fiserv-context-auditor` (verificação V10)
5. `fiserv-techdocs` (seção "Regras de negócio" e publicação de jornadas/catálogo)
6. Validador determinístico (checagens C1–C5) e teste de regressão
7. Distribuição (manifesto do CLI) e documentação do framework
8. Piloto no APM0002806 (Chargeback), cobrindo todas as jornadas, em lotes com auditoria por lote

**Responsável**: time de Engineering Enablement (framework) + application owner do Chargeback para o piloto

---

## Referências

- `docs/adr/0011-apm-engineering-context.md` — decisão original
- `docs/plans/feature__techdocs-apm-context_regras-de-negocio-por-jornada-plan_v1.md`
- `.github/skills/business-rules-extraction/SKILL.md`
- `.github/skills/engineering-context/SKILL.md`
- `.github/agents/fiserv-context-discovery.agent.md`
- `.github/agents/fiserv-context-auditor.agent.md`
- `.github/agents/fiserv-techdocs.agent.md`
