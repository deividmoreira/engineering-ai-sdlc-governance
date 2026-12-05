# ADR-0011: Base de conhecimento de contexto de engenharia por APM

**Data**: 2026-11-07
**Status**: Aceito
**Contexto**: onefiserv-flow-framework (agentes Fiserv SDLC) + piloto APM0002806 (Chargeback)
**Decisores**: fiserv-architect (avaliação automatizada), VP de Engenharia (pendente — ver "Condições de revisão")
**Spike relacionado**: `requirements/engineering-context/levantamento-aplicacao.prompt.md`, `requirements/engineering-context/validacao-contexto.prompt.md`

---

## Contexto e problema

Agentes de código (fiserv-plan, fiserv-implementation) não têm hoje nenhuma fonte estruturada sobre o **comportamento de negócio** das aplicações legado que alteram — apenas o código em si. Isso leva a dois riscos: (1) alucinação de regras não observadas no código lido nesta sessão; (2) alteração insegura de integrações, cálculos financeiros ou tabelas compartilhadas cujo "outro lado" é desconhecido.

O requisito de origem (`levantamento-aplicacao.prompt.md` / `validacao-contexto.prompt.md`) já define um processo rigoroso de levantamento com proveniência obrigatória e auditoria independente, mas existe apenas como dois `*.prompt.md` avulsos — sem publicação no Backstage/TechDocs, sem gate de manutenção no fluxo SDLC e sem preparo para consumo por um RAG.

**Drivers de decisão**:
- Reduzir alucinação de agentes de código sobre comportamento de negócio não observável só pelo código
- Permitir que uma integração com "outro lado desconhecido" ou uma regra regulatória fique visível **antes** de ser alterada, não depois de um incidente
- Compartilhar contexto entre os ~18 repositórios de um mesmo APM (Chargeback) sem duplicar conteúdo
- Preparar o contexto gerado para consumo futuro por um RAG, sem implementá-lo ainda

---

## Opções consideradas

### Opção 1 — Duplicar o contexto em cada repositório (Component)

Cada um dos 18 repos do Chargeback manteria sua própria cópia de `docs/context/`.

**Prós**: zero acoplamento entre repos; cada time só mexe no próprio repo.
**Contras**: regras, glossário e integrações compartilhadas divergem rapidamente entre repos; 18x o esforço de manutenção; nenhuma visão consolidada do APM.

### Opção 2 — Repositório dedicado por APM, dono do `kind: System`

Um repositório novo por APM (ex.: `apm0002806-chargeback-context`) concentra `docs/context/` completo e o `kind: System` do Backstage. Cada Component mantém apenas um `AGENTS.md` curto com Áreas de risco e link para o contexto do APM.

**Prós**: fonte única de verdade para conteúdo compartilhado (regras, glossário, integrações, dados); `AGENTS.md` local continua rápido de ler por agentes de código; escala para outros APMs sem repetir o problema da Opção 1.
**Contras**: um repositório a mais para manter; exige mover o `kind: System` hoje hospedado em `chargeback-api/catalog-info.yml`.

### Opção 3 — Apenas comentários/wiki no Confluence

Manter o levantamento fora do git, direto em páginas Confluence.

**Prós**: nenhuma mudança de repositório.
**Contras**: contraria a própria hierarquia de verdade do requisito (Confluence é "contexto, provavelmente desatualizado"); sem versionamento por PR; impossível de auditar via `fiserv-context-auditor` em modo PR; não é chunkável para RAG.

---

## Decisão

**Opção escolhida**: Opção 2 — Repositório dedicado por APM, dono do `kind: System`, com `AGENTS.md` curto em cada Component.

### Justificativa

Evita duplicação do conteúdo compartilhado (driver 3), mantém o `AGENTS.md` de cada Component pequeno o suficiente para ser lido antes de qualquer tarefa (driver 1), e cria uma unidade de publicação única no Backstage por APM, que é o nível em que o requisito de negócio realmente existe.

Decisões complementares tomadas junto com a escolha acima:

1. **Convenção de confiança `[C] [I] [X] [O]` e hierarquia de verdade** (código/execução > JIRA > Confluence/SharePoint) — herdadas do requisito sem alteração de regra.
2. **Terminologia**: "APM ID" (identificador da aplicação de negócio, ex. `APM0002806`) vs. "APM (Dynatrace)" (ferramenta de observabilidade) — os dois termos nunca podem aparecer como apenas "APM" em texto ambíguo.
3. **Dois agentes novos** no framework: `fiserv-context-discovery` (levantamento, escopo `apm`/`component`) e `fiserv-context-auditor` (auditoria independente, modos `AUDITORIA`/`PR`), com **modelos diferentes** entre si para reduzir correlação de erro.
4. **Extensões ao padrão do requisito** (não exigidas pelos prompts originais, adicionadas por este ADR): `overview.md` ganha seção de fronteiras/capacidades de negócio; `journeys.md` e `decisions.md` são novos arquivos; todo item de `domains/`/`integrations/`/`glossary.md` ganha ID estável (`RN-`, `INT-`, `TERM-`); frontmatter YAML em todo arquivo de `docs/context/` para permitir chunking/retrieval futuro.
5. **Publicação é responsabilidade do `fiserv-techdocs`**, nunca dos agentes de contexto — eles não escrevem `mkdocs.yml`/navegação.
6. **Manutenção contínua**: `fiserv-dod` roda o auditor em modo `PR` como parte da Etapa 7 (TechDocs) existente — decisão deliberada de **não** criar uma 8ª etapa/critério no contrato JSON do DoD (`stageResults[]`/`criterionResults[]` são enumerados de forma exaustiva e têm consumidores externos ao framework); a verificação de contexto de engenharia é reportada como sub-resultado do critério `docs-techdocs` já existente.

### Condições de revisão

Esta decisão deve ser revisada se:
- O VP de Engenharia não aprovar os pré-requisitos de acesso abaixo (nesse caso, o piloto roda com cobertura parcial e o veredito tende a "Aprovado com ressalvas")
- Um segundo APM piloto (Fase 6) revelar que a convenção de ID estável ou o frontmatter não generalizam sem ajuste

### Pré-requisitos de acesso (a validar com o VP antes do piloto — Fase 1.2 do plano)

| Fonte | Acesso necessário | Status |
|---|---|---|
| JIRA | Leitura do(s) projeto(s)/filtro JQL do APM | Pendente de confirmação |
| Confluence | Leitura do(s) espaço(s)/páginas do APM | Pendente de confirmação |
| SharePoint | Leitura de pastas/export local | Pendente de confirmação |
| UAT (banco) | Usuário somente leitura de metadados + agregações (ver skill `engineering-context`, seção UAT) | Pendente de confirmação |
| Control-M | Export dos jobs do APM | Pendente de confirmação |
| APM (Dynatrace) | Export de chamadas de saída, ≥ 90 dias, cobrindo um ciclo de negócio | Pendente de confirmação |
| Application owner | Pessoa nomeada para a rodada de dúvidas (Fase 4, passo 5 do plano) | Pendente de confirmação |

Fonte inacessível não bloqueia o levantamento — vira lacuna registrada em `sources.md` (ver skill `engineering-context`).

---

## Consequências

### Positivas
- Agentes de código passam a ter "Áreas de risco" explícitas antes de alterar uma integração ou cálculo financeiro
- Contexto compartilhado entre os Components de um APM deixa de divergir por duplicação
- Auditoria independente (modo PR) cria um gate de desatualização, hoje inexistente
- Caminho preparado para RAG sem acoplar esta decisão à escolha futura de vector store/embeddings

### Negativas / Limitações
- Um repositório novo por APM é overhead operacional adicional (ownership, CI, acesso)
- Qualidade do levantamento depende de acesso real às fontes (JIRA/Confluence/SharePoint/UAT/Control-M/APM) — sem application owner disponível, dúvidas Críticas permanecem abertas indefinidamente
- Dois agentes novos aumentam a superfície de manutenção do framework (model policy, skills, templates)

### Riscos
- Alucinação de fonte inexistente pelo discovery → mitigado pelo auditor independente (V2 é Bloqueante para fonte inexistente) e por rodar em sessão/modelo diferente
- Desatualização ao longo do tempo → mitigado por `last_reviewed` no frontmatter e reauditoria periódica (Fase 5.3 do plano)

---

## Implementação

**Passos de implementação** (ver `docs/plans/apm-knowledge-base-techdocs.md` para o detalhamento completo por fase):
1. Agentes `fiserv-context-discovery` e `fiserv-context-auditor`, skill `engineering-context` e templates (`.github/templates/engineering-context/`)
2. Seção de publicação no `fiserv-techdocs`, sub-verificação de contexto na Etapa 7 do `fiserv-dod`, e leitura de `AGENTS.md`/Áreas de risco no `fiserv-plan`/`fiserv-implementation`
3. Piloto no APM0002806 (Chargeback) — fora do escopo desta implementação inicial, conduzido por invocação direta dos novos agentes
4. Preparação de schema de frontmatter e script de validação para uso futuro em CI do repositório do APM

**Responsável**: time de Engineering Enablement (framework) + application owner do Chargeback para o piloto

---

## Referências

- `docs/plans/apm-knowledge-base-techdocs.md`
- `requirements/engineering-context/levantamento-aplicacao.prompt.md`
- `requirements/engineering-context/validacao-contexto.prompt.md`
- `.github/skills/engineering-context/SKILL.md`
- `.github/agents/fiserv-context-discovery.agent.md`
- `.github/agents/fiserv-context-auditor.agent.md`
