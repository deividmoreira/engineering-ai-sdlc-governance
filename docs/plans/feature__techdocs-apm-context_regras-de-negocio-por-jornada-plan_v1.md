# Plano: Regras de negócio por jornada nos agentes de documentação

> A liderança pediu granularidade de regras de negócio extraída do código-fonte no TechDocs do APM. A proposta cria a skill `business-rules-extraction`, que define taxonomia, heurísticas de extração por stack e o formato do cartão de regra em duas camadas (negócio + rastreabilidade `arquivo:linha`). Também ajusta `fiserv-context-discovery`, `fiserv-context-auditor` e `fiserv-techdocs` para gerar uma página por jornada, mais um catálogo único de regras, e valida o resultado com um piloto que cobre todas as jornadas do APM0002806 (Chargeback).

**Branch**: `feature/techdocs-apm-context` (framework) · `main` (chargeback-docs-apm — criar branch própria antes do piloto) | **Data**: 2026-11-10 | **Requisito/Spec**: pedido da liderança após apresentação do TechDocs do APM0002806 (sem issue Jira)
**Classificação de Risco**: 🟡 Médio — novo módulo (skill) e mudança de contrato de três agentes e de critérios de auditoria usados pelo DoD (Etapa 7); sem código de produção, endpoint ou dado PCI/PII alterado
**ADR necessário**: Sim — `docs/adr/0012-regras-de-negocio-por-jornada.md` (framework; evolução da ADR-0011)
**Task Context**: Nenhum — a branch não tem chave Jira e não foi informada nenhuma chave
**Arquivo do plano**: `docs/plans/feature__techdocs-apm-context_regras-de-negocio-por-jornada-plan_v1.md` (repo onefiserv-flow-framework) · `docs/plans/main_regras-de-negocio-por-jornada-plan_v1.md` (repo chargeback-docs-apm)

---

## Contexto Técnico

| Aspecto | Situação / decisão | Evidência ou pendência |
|---------|-------------------|-----------------------|
| Linguagem e versão | Markdown (agentes, skills, templates), Bash (validador) e JSON (manifesto do instalador). Piloto: MkDocs + `techdocs-core` | `.github/agents/*.agent.md`, `scripts/validate-engineering-context.sh`, `app/manifest/assets-manifest.json`, `chargeback-docs-apm/mkdocs.yml` |
| Dependências principais | Skill `engineering-context` (convenções [C][I][X][O], frontmatter RAG, IDs estáveis), templates `.github/templates/engineering-context/README.md`, `templates/techdocs/README.md`. Nenhuma dependência nova de runtime | caminhos citados |
| Persistência | N/A — apenas arquivos versionados no git | — |
| Testes e ferramentas | `scripts/validate-skills.sh`, `scripts/validate-engineering-context.sh` (sem teste automatizado hoje), suíte vitest do `app/` (manifesto/presets), `python3 -m mkdocs build --strict` (piloto) | `scripts/`, `chargeback-docs-apm/AGENTS.md` |
| Plataforma e tipo de projeto | Framework de governança (GitHub Copilot agents) distribuído via CLI `1flow-sdlc`; TechDocs/Backstage no repo dedicado do APM | `AGENTS.md`, `app/` |
| Metas de performance | N/A — documentação. Metas de **qualidade** do piloto: fidelidade das RN amostradas ≥ 95%; cobertura de casos de uso mapeados ≥ 90% por Component de negócio | definidas neste plano (V10) |
| Restrições | Hierarquia de verdade e proibição de inventar comportamento (skill `engineering-context`), GR-SEC-01/03 (nenhum secret/PII/PCI copiado do código, de testes ou fixtures), IDs RN existentes são imutáveis, retrocompatibilidade com APMs que ainda usam o formato antigo | `.github/skills/engineering-context/SKILL.md` |
| Escala e escopo | Framework: 3 agentes, 2 skills, 2 templates, 1 script, manifesto e docs. Piloto: 18 Components do APM0002806 (só o `chargeback-api` tem 607 classes Java, com pacotes `usecase/action/{visa,mastercard,elo,amex}` e `**/validation`), hoje com 5 jornadas (JRN-001..005) e 16 regras (RN-001..016) | `chargeback-docs-apm/docs/context/`, `chargeback-api/src/main/java/com/fiserv/chargebackapi/application/` |

## Verificação de Governança

| Gate / padrão aplicável | Evidência antes do design | Resultado após o design | Ação necessária |
|------------------------|---------------------------|-------------------------|-----------------|
| Hooks de telemetria (Fase 0.0) | `pre-commit` ausente no clone do framework | Conforme — reparado via `1flow-sdlc update` | Nenhuma |
| GR-SEC-01 (sem secret) | DBT-001: credencial em texto plano no `chargeback-batch/README.md` | Conforme com controle | A skill proíbe copiar literais sensíveis; o validador V8 passa a rodar sobre `journeys/` e `business-rules.md` (Fases 1, 6, 9) |
| GR-SEC-03 (sem PII/PCI) | Testes/fixtures podem ter PAN, CPF/CNPJ e valores de exemplo | Conforme com controle | Regra explícita na skill: nunca copiar valor literal de teste/fixture, descrever só a condição (Fase 1) |
| Hierarquia de verdade / [C][I][X][O] | Skill `engineering-context` | Conforme | O cartão de regra exige confiança + fonte dentro da própria seção H2 (Fase 2) |
| Áreas de risco (AGENTS.md do APM) | DBT-001 (credencial, `chargeback-batch`) e DBT-002 (consumidor desconhecido do fluxo MED) | A esclarecer no piloto | Jornadas que tocam `chargeback-batch` e MED exigem revisão humana antes de publicar (Fase 9) |
| GR-OPS-07 / GR-OPS-01 / GR-OPS-03 | Sem código de runtime, endpoint ou integração nova | N/A — mudança de documentação/agentes | Nenhuma |
| Política de modelos dos agentes | `agent-model-policy.instructions.md` (applyTo `.github/agents/**`) | Conforme | Não alterar o campo `model:` dos agentes (Fases 3–5) |
| Contrato do DoD | O auditor em modo PR soma Bloqueantes a `docs-techdocs` (ADR-0011) | Conforme | V10 entra no mesmo critério, sem criar critério novo no JSON do DoD (Fase 4) |

## Arquitetura da Solução

**Mudança arquitetural**: Sim. Entra um componente novo (skill `business-rules-extraction`) consumido por três agentes, e o contrato dos artefatos `docs/context/` muda: surgem `journeys/` e `business-rules.md`, a verificação de auditoria V10 e novas checagens determinísticas.

**Arquitetura atual**: `fiserv-context-discovery` gera `docs/context/` com `domains/<dominio>.md`, onde ficam as regras `RN-NNN` em nível de capacidade (Fase 4 do agente, sem roteiro de extração), e `journeys.md`, que traz só a sequência de Components. `fiserv-context-auditor` audita V1–V9, sem nenhuma verificação de fidelidade ou completude de regras. `fiserv-techdocs` publica o conteúdo (nav do mkdocs) e, nas features, usa um template sem seção de regras de negócio. `scripts/validate-engineering-context.sh` valida a estrutura, o frontmatter, IDs `^## ` únicos e V8. Resultado no piloto: as RN-001/002 do `chargeback-api` registram que "regras específicas por bandeira/etapa não foram extraídas" (`docs/context/domains/core-chargeback-actions.md`).

**Arquitetura proposta**: a skill `business-rules-extraction` concentra a taxonomia de regras, as heuristicas determinísticas por stack, o cartão de regra em duas camadas, o formato da página de jornada e do catálogo, a métrica de cobertura e as regras de segurança. O Discovery passa a gerar uma página por jornada com os cartões RN. Cada RN é definida uma única vez, na sua jornada primária. O catálogo `business-rules.md` e os `domains/` funcionam como índices. O Auditor ganha a V10 (fidelidade + completude de regras). O TechDocs publica a navegação e o índice para a liderança, além de ganhar a seção "Regras de negócio" nas features. O validador ganha checagens que só se aplicam quando `journeys/` existe.

| Componente / módulo | Responsabilidade | Alteração planejada | Interfaces / dependências |
|---------------------|------------------|---------------------|---------------------------|
| `.github/skills/business-rules-extraction/SKILL.md` | Como extrair e registrar regras de negócio a partir do código | novo | Lido por discovery, auditor e techdocs; referencia `engineering-context` |
| `.github/skills/engineering-context/SKILL.md` | Convenções compartilhadas de contexto | alterado — entregáveis, `type` do frontmatter, posse de IDs, validador | Discovery/Auditor |
| `.github/templates/engineering-context/README.md` | Templates dos entregáveis | alterado — `journeys.md` (índice), `journeys/JRN-*.md`, `business-rules.md`, domínio-índice, `_progress.md` com matriz | Discovery |
| `.github/agents/fiserv-context-discovery.agent.md` | Levantamento | alterado — nova Fase 4, parâmetros `foco`/`jornadas`, entregáveis, encerramento | skill nova |
| `.github/agents/fiserv-context-auditor.agent.md` | Auditoria | alterado — V10, critérios, modo PR | skill nova |
| `.github/agents/fiserv-techdocs.agent.md` + `templates/techdocs/README.md` | Publicação e docs de feature | alterado — seção Regras de negócio, publicação de jornadas/catálogo, índice para a liderança | skill nova |
| `scripts/validate-engineering-context.sh` | Gate determinístico de CI | alterado — checagens C1–C5 condicionais | CI do repo do APM |
| `scripts/test-validate-engineering-context.sh` | Teste de regressão do validador | novo | fixtures temporárias |
| `app/manifest/assets-manifest.json` | Distribuição | alterado — `dependencies` techdocs → skill nova | CLI `1flow-sdlc` |
| `chargeback-docs-apm/docs/context/**`, `docs/index.md`, `mkdocs.yml` | Contexto do APM (piloto) | alterado/novo | Backstage TechDocs |

**Fluxos e contratos**: código-fonte dos Components → Discovery (Fase 4 nova: inventário de gatilhos → jornadas → rastreio controller/listener/job → caso de uso → validações → portas/adaptadores → cartões RN) → `docs/context/journeys/*.md` + `business-rules.md` → Validador (C1–C5 + V8) → Auditor (V10) → TechDocs (nav + índice) → Backstage.
**Aspectos transversais**: segurança (V8 estendido, proibição de literais de teste/fixture), proveniência (`arquivo:linha` + `Classe#método` obrigatórios na camada técnica), RAG (um cartão por H2, ID estável, confiança dentro da seção).
**Compatibilidade e transição**: um APM sem `journeys/` continua válido no formato antigo, porque o validador e o auditor aplicam C1–C5/V10 apenas quando `journeys/` existe. No piloto, RN-001..016 mantêm os IDs e são movidas para a jornada primária, novas regras começam em RN-017 e JRN-001..005 são mantidas. Rollback: reverter o MR do framework, e no APM reverter o MR do piloto (só documentação).
**Decisões e alternativas**: (1) organização "ambos" — página por jornada + catálogo, por escolha do usuário; a alternativa "regras só em domains/" foi rejeitada porque a liderança lê por jornada. (2) Uma RN tem uma única definição, na jornada primária; definição duplicada quebraria a unicidade de IDs e o RAG. (3) Teste automatizado **não** eleva uma regra a `[C]`, porque não é fonte independente do código; entra como "Evidência de teste". (4) Skill nova em vez de inflar `engineering-context`, que fica como referência de convenções e não vira manual de extração. Tudo isso é registrado na ADR-0012.

### Diagrama de Arquitetura

```mermaid
flowchart LR
    code[("Código dos Components<br/>18 repos APM0002806")] -->|"leitura determinística"| disc["fiserv-context-discovery<br/>Fase 4 — jornadas e regras"]
    skill["skill business-rules-extraction<br/>(nova)"] -.->|"taxonomia, heurísticas,<br/>cartão RN"| disc
    skill -.-> aud["fiserv-context-auditor<br/>V10 (nova)"]
    skill -.-> tdocs["fiserv-techdocs"]
    ec["skill engineering-context"] -.->|"[C][I][X][O], IDs, RAG"| disc
    disc -->|"escreve"| jrn["docs/context/journeys/JRN-*.md<br/>(novo — cartões RN)"]
    disc -->|"escreve"| cat["docs/context/business-rules.md<br/>(novo — catálogo)"]
    disc -->|"reduz a índice"| dom["docs/context/domains/*.md"]
    jrn --> val["validate-engineering-context.sh<br/>C1–C5 + V8"]
    cat --> val
    val --> aud
    aud -->|"validation-report.md"| tdocs
    tdocs -->|"mkdocs nav + docs/index.md"| bs["Backstage TechDocs"]
```

**Delta arquitetural**: *adicionados*: a skill `business-rules-extraction`, os artefatos `journeys/` e `business-rules.md`, a V10 e as checagens C1–C5. *Alterados*: a Fase 4 do Discovery (de "capacidade" para "jornada → regra com rastreabilidade"), `domains/` (de definição de regra para índice), `journeys.md` (de definição de jornada para índice) e o template de feature do TechDocs. *Preservados*: convenções [C][I][X][O], hierarquia de verdade, regras de UAT, V1–V9, posse dos arquivos (Discovery escreve `docs/context/`; TechDocs publica `docs/index.md`/`mkdocs.yml`; Auditor só escreve `validation-report.md`). *Removidos*: nenhum.

## Estrutura do Projeto

```text
onefiserv-flow-framework/
├── .github/
│   ├── agents/
│   │   ├── fiserv-context-discovery.agent.md   # alterado — Fase 4 nova, parâmetros foco/jornadas, entregáveis
│   │   ├── fiserv-context-auditor.agent.md     # alterado — V10, critérios, modo PR
│   │   └── fiserv-techdocs.agent.md            # alterado — seção Regras de negócio, publicação jornadas/catálogo
│   ├── skills/
│   │   ├── business-rules-extraction/
│   │   │   └── SKILL.md                         # novo — taxonomia, heurísticas por stack, cartão RN, cobertura, segurança
│   │   └── engineering-context/SKILL.md         # alterado — entregáveis, type, posse de IDs, validador
│   └── templates/engineering-context/README.md  # alterado — journeys index/página, business-rules.md, domínio-índice, _progress
├── templates/techdocs/README.md                 # alterado — seção "Regras de negócio" no techdoc-feature-template
├── scripts/
│   ├── validate-engineering-context.sh          # alterado — C1–C5 condicionais, IDs em H1/H2, V8 estendido
│   └── test-validate-engineering-context.sh     # novo — cenários com fixtures temporárias
├── app/manifest/assets-manifest.json            # alterado — dependencies: techdocs → skills/business-rules-extraction
├── docs/
│   ├── adr/0012-regras-de-negocio-por-jornada.md # novo
│   ├── agents/README.md                          # alterado — seções 13/14 e techdocs
│   └── plans/                                    # este plano (versões imutáveis)
├── CATALOG.md                                    # alterado — linha da skill nova
└── CHANGELOG.md                                  # alterado — Unreleased

chargeback-docs-apm/
├── docs/
│   ├── index.md                                  # alterado — "Como ler as regras de negócio" (liderança)
│   └── context/
│       ├── journeys.md                           # alterado — vira índice (tabela de jornadas)
│       ├── journeys/
│       │   └── JRN-NNN-<slug>.md                 # novo — uma por jornada, com cartões RN
│       ├── business-rules.md                     # novo — catálogo único (por jornada, tipo, criticidade, bandeira)
│       ├── domains/*.md                          # alterado — RN movidas para a jornada primária; domínio vira índice
│       ├── doubts.md / golden-questions.md       # alterado — dúvidas e perguntas no nível de regra
│       ├── sources.md / _progress.md             # alterado — padrões de busca de regras, matriz jornada × Component
│       └── validation-report.md                  # novo — gerado pelo auditor
├── AGENTS.md                                     # alterado só se surgir nova dúvida Crítica
└── mkdocs.yml                                    # alterado — nav "Jornadas e regras"
```

**Decisão de estrutura**: no framework, a skill nova segue o padrão `.github/skills/<nome>/SKILL.md`, os templates ficam onde já estão e o teste do validador fica ao lado dele, como o `test-aggregate.sh` da telemetria. No APM, `journeys/` mantém um arquivo por jornada (melhor para leitura e chunking RAG), e o catálogo fica na raiz de `docs/context/`, ao lado de `integrations.md`/`data-model.md`.
**Artefatos do plano**: `/memories/session/plan.md` (sessão) e as versões imutáveis em `docs/plans/` dos dois repositórios.

## Controle de Complexidade

| Complexidade / desvio | Por que é necessário | Alternativa mais simples rejeitada e motivo | ADR / aprovação necessária |
|----------------------|----------------------|--------------------------------------------|----------------------------|
| Catálogo + página por jornada (duas visões) | A liderança lê por jornada e a engenharia/RAG precisa de índice transversal (tipo, criticidade, bandeira) | Só `domains/` (não atende a leitura por jornada) ou só jornadas (sem visão de regras críticas) | ADR-0012 |
| Checagens C1–C5 condicionais no validador | Garantem que a definição única de RN e o catálogo não divirjam | Confiar apenas no auditor LLM (custoso e não determinístico) | ADR-0012 |
| Piloto cobrindo todas as jornadas | Pedido explícito do usuário | Piloto com 1–2 jornadas | Executado em lotes com checkpoint em `_progress.md`; cada lote é auditado antes do próximo |

## Fases de Implementação

### Fase 1 — Skill `business-rules-extraction` + ADR-0012 (framework)

**Objetivo e critérios de aceite atendidos**: REQ-1 (granularidade de regra a partir do código), REQ-2 (dupla camada), REQ-5 (segurança)
**Pré-requisitos**: nenhum

1. Criar `.github/skills/business-rules-extraction/SKILL.md` com frontmatter (`name`, `description`, `category: documentation`, `appliesTo`, `version: 1.0.0`) e as seções:
   - **Taxonomia de regra** (campo `Tipo`): validação de entrada, elegibilidade/autorização, cálculo (financeiro), prazo/temporal, decisão/roteamento (variação por bandeira/etapa), transição de estado, parametrização, integração condicional, erro/reprocessamento.
   - **Criticidade**: financeira, regulatória, operacional, informativa. Regra financeira ou regulatória sem `[C]` gera dúvida **Crítica**, alinhada à prioridade de `engineering-context`.
   - **Heurísticas determinísticas por stack**, como complemento à tabela de entradas/saídas de `engineering-context`. Java/Spring hexagonal: `**/usecase/**`, `**/validation/**`, `throw new .*Exception`, Bean Validation (`@NotNull|@Size|@Pattern|@Valid|@Min|@Max`), `enum .*(Status|Stage|Type|Reason)` e todo `set<Status>(`/`builder().status(` (transições), `LocalDate|ChronoUnit|plusDays|isBefore|isAfter` (prazos), `BigDecimal` + `multiply|divide|subtract|setScale` (cálculos), `switch`/`if` sobre enum de bandeira ou `factory/strategy` (roteamento), `@Value|@ConfigurationProperties` (parametrização), `@Scheduled|@SchedulerLock` (reprocessamento). Angular/React: `Validators.`, guards de rota, condicional por perfil/status. PL/SQL: `RAISE_APPLICATION_ERROR`, `CASE`, triggers. Shell: condicionais e códigos de saída.
   - **Procedimento por jornada**: gatilho (endpoint/tela/job/listener) → controller/adapter → caso de uso → validações → portas de saída → persistência/integração → resultado. Cada desvio condicional relevante vira RN ou é marcado `sem regra de negócio (pass-through)`.
   - **Cartão de regra** (um H2 `## RN-NNN: nome` por regra). Metadados: Confiança, Fonte, Tipo, Criticidade, Bandeiras, Jornada primária/secundárias, Components. Subseções H3: "Em linguagem de negócio" (1–3 frases, sem jargão técnico), "Quando se aplica", "Condições e resultado" (tabela de decisão `condição | resultado | código/mensagem`), "Parâmetros configuráveis" (chave, default não sensível), "Exceções e reprocessamento", "Rastreabilidade técnica" (`Classe#método — arquivo:linha` obrigatório), "Evidência de teste" (arquivo de teste; não eleva confiança) e "Dúvidas relacionadas".
   - **Página de jornada e catálogo**: estrutura de seções, `sequenceDiagram` e `stateDiagram-v2` em Mermaid, matriz bandeira × etapa × RN.
   - **Cobertura**: `casos de uso com RN ou pass-through / total de casos de uso` por Component; meta ≥ 90%. Registro em `_progress.md`.
   - **Segurança**: nunca copiar valor literal de teste, fixture, properties ou banco (PAN, CPF/CNPJ, conta, valor individual, credencial). Descrever a condição, não o dado. Mensagens de erro só são transcritas se não interpolarem dado.
   - **Proibições**: não inferir intenção de negócio além do código (vira `[I]` + dúvida) e não "resolver" divergência entre código e JIRA (vira `[X]`).
2. Criar `docs/adr/0012-regras-de-negocio-por-jornada.md` (template `templates/adr/README.md`) registrando as decisões 1–4 de "Decisões e alternativas" e a relação com a ADR-0011.

**Arquivos a modificar**
- `.github/skills/business-rules-extraction/SKILL.md` — novo
- `docs/adr/0012-regras-de-negocio-por-jornada.md` — novo

**Verificação**
- `bash scripts/validate-skills.sh` → "Skills validadas com sucesso."
- Revisão: cada tipo da taxonomia tem pelo menos uma heurística de busca e um exemplo de cartão fictício sem dado real

---

### Fase 2 — Templates e skill `engineering-context` (framework)

**Objetivo e critérios de aceite atendidos**: REQ-3 (página por jornada + catálogo), REQ-4 (compatível com RAG)
**Pré-requisitos**: Fase 1

1. Em `.github/templates/engineering-context/README.md`:
   - substituir o template `journeys.md` por **índice** (tabela `JRN | nome | atores | gatilho | Components | nº RN | confiança predominante | link`, sem `## JRN-` de definição);
   - adicionar `docs/context/journeys/JRN-{NNN}-{slug}.md`: frontmatter com `type: journey`, `journey_id`, `rule_ids`, `brands`, `components`; H1 `# JRN-NNN: nome`; H2: Resumo executivo, Atores/gatilho/resultado, Fluxo ponta a ponta (sequence), Etapas (tabela etapa → Component → RN), Estados (state, se aplicável), Variações por bandeira, Caminhos alternativos e erros, cartões `## RN-NNN`, Regras de outras jornadas aplicadas (links), Cobertura e lacunas;
   - adicionar `docs/context/business-rules.md`: `type: business-rules`, com H2 Índice por jornada, Regras críticas (financeiras/regulatórias), Índice por tipo e Índice por bandeira, sempre como tabelas com link para o cartão e sem definir RN;
   - alterar o template de `domains/{dominio}.md`: propósito do domínio + tabela "Regras do domínio" (links), sem cartões;
   - alterar `_progress.md`: matriz `jornada × Component` com status e cobertura de casos de uso;
   - acrescentar ao `golden-questions.md` a orientação para incluir perguntas no nível de regra ("o que acontece se…", "qual o prazo…").
2. Em `.github/skills/engineering-context/SKILL.md`: incluir `business-rules` no enum `type`; acrescentar as chaves opcionais `journey_id`/`rule_ids`; adicionar a regra "RN é definida uma única vez, na jornada primária; demais arquivos só referenciam"; atualizar a tabela de entregáveis, a seção do validador (C1–C5) e as referências (skill nova, ADR-0012).

**Arquivos a modificar**
- `.github/templates/engineering-context/README.md` — templates novos/alterados
- `.github/skills/engineering-context/SKILL.md` — contrato atualizado

**Verificação**
- Os templates não contêm dados reais e todo bloco de exemplo usa placeholders `{...}`
- O cruzamento skill ↔ template não tem divergência de nomes de seção ou chaves de frontmatter (revisão manual na Fase 6, pelos testes do validador)

---

### Fase 3 — `fiserv-context-discovery` (framework)

**Objetivo e critérios de aceite atendidos**: REQ-1, REQ-3, REQ-6 (execução incremental)
**Pré-requisitos**: Fases 1–2

1. Parâmetros: adicionar `Foco` (`completo` | `regras` — `regras` reexecuta só a Fase 4 sobre um contexto existente, preservando os demais arquivos) e `Jornadas` (`todas` | lista `JRN-NNN`).
2. Reescrever a "Fase 4: Comportamento e regras de negócio" como **"Fase 4: Jornadas e regras de negócio"**, seguindo a skill `business-rules-extraction`: 4a inventário de gatilhos por Component, agrupados em jornadas candidatas (confirmar a lista com o usuário via `askQuestions` antes de detalhar); 4b rastreio passo a passo por jornada; 4c cartões RN em duas camadas; 4d matriz por bandeira e diagrama de estados; 4e catálogo; 4f cobertura de casos de uso; 4g atualização de `domains/` para índice. Trabalhar **uma jornada por vez**, atualizando `_progress.md` ao fim de cada uma.
3. Fase 9 (perguntas de referência): exigir ao menos 40% de perguntas no nível de regra.
4. Atualizar "Entregáveis" (`journeys/`, `business-rules.md`) e o "Encerramento" (números: jornadas, RN por tipo/criticidade/confiança, cobertura de casos de uso por Component).
5. Na descrição/frontmatter, mencionar regras de negócio por jornada sem alterar `model:` nem `tools:`, que já contêm `editFiles`.

**Arquivos a modificar**
- `.github/agents/fiserv-context-discovery.agent.md`

**Verificação**
- Frontmatter YAML válido (abre sem erro no seletor de agentes do VS Code)
- A Fase 4 referencia a skill por caminho e não duplica as heurísticas (fonte única)

---

### Fase 4 — `fiserv-context-auditor` (framework)

**Objetivo e critérios de aceite atendidos**: REQ-7 (qualidade auditável das regras)
**Pré-requisitos**: Fases 1–2 (*paralelo com Fase 3*)

1. Adicionar **V10. Regras de negócio** (aplicável quando `journeys/` existe):
   - *Completude*: recontagem independente, com as heurísticas da skill, de casos de uso, validadores e lançamentos de exceção de negócio por Component. Caso de uso sem RN e sem marcação pass-through = **Alta**; cálculo financeiro ou prazo regulatório omitido = **Bloqueante**.
   - *Fidelidade*: amostra ≥ 20 RN (todas as financeiras/regulatórias incluídas). Abrir `arquivo:linha` e conferir condição e resultado. Divergente = **Alta**; fonte inexistente = **Bloqueante**.
   - *Dupla camada*: a camada "Em linguagem de negócio" não afirma nada além do que a camada técnica sustenta. Extrapolação = **Média**.
   - *Consistência*: o catálogo, as jornadas e os domínios apontam para RN existentes, com definição única.
2. Critérios de aprovação: novas linhas "RN fiéis (V10)" (≥ 95% / 85–94% / < 85%) e "Cobertura de casos de uso (V10)" (≥ 90% / 75–89% / < 75%).
3. Modo PR: alteração em caso de uso ou validação sem atualizar o cartão RN correspondente = **Alta**; financeira/regulatória = **Bloqueante**.
4. V1: incluir `business-rules.md` e ao menos um `journeys/*.md` como obrigatórios **somente** se `journeys/` existir.

**Arquivos a modificar**
- `.github/agents/fiserv-context-auditor.agent.md`

**Verificação**
- As severidades de V10 seguem o mesmo vocabulário de V1–V9 e a integração com o DoD continua sem criar critério novo

---

### Fase 5 — `fiserv-techdocs` e template de feature (framework)

**Objetivo e critérios de aceite atendidos**: REQ-2, REQ-8 (publicação legível pela liderança)
**Pré-requisitos**: Fases 1–2 (*paralelo com Fases 3–4*)

1. No template "TechDoc Feature" do agente e em `templates/techdocs/README.md` (`techdoc-feature-template.md`): adicionar a seção `## Regras de negócio` com o cartão RN da skill. Se o Component pertence a um APM com `docs/context/` (link no `AGENTS.md`), **não criar IDs novos**: listar as RN afetadas e apontar a necessidade de atualizar o contexto do APM (handoff para `fiserv-context-discovery`, `Foco: regras`). Sem APM, usar o cartão com IDs locais da feature.
2. Nova subseção "Publicação de contexto de APM": gerar a nav do `mkdocs.yml` com "Jornadas e regras" (índice → páginas `journeys/*` → catálogo) e acrescentar ao `docs/index.md` o bloco "Como ler as regras de negócio" (público, dupla camada, legenda [C][I][X][O], link para as regras críticas). Reforçar que o TechDocs não altera o conteúdo de `docs/context/`.
3. Incluir a skill nova em "Skills invocados"/referências e no `description`, com as trigger words "regras de negócio" e "jornada".

**Arquivos a modificar**
- `.github/agents/fiserv-techdocs.agent.md`
- `templates/techdocs/README.md`

**Verificação**
- O template de feature e o cartão da skill usam os mesmos nomes de subseção

---

### Fase 6 — Validador determinístico + teste (framework)

**Objetivo e critérios de aceite atendidos**: REQ-4, REQ-7
**Pré-requisitos**: Fase 2

1. Em `scripts/validate-engineering-context.sh`:
   - ampliar o padrão de definição de ID para `^#{1,2} (RN|INT|TERM|DEC|JRN|DBT)-[0-9]+` (H1 de jornada);
   - quando `docs/context/journeys/` existir, aplicar **C1** (cada `## RN-` contém `**Confiança**`, `**Fonte**`, `### Em linguagem de negócio` e `### Rastreabilidade técnica`), **C2** (toda RN definida aparece em `business-rules.md` e toda referência `RN-NNN` em `docs/context/` tem definição — sem referência pendente), **C3** (`journey_id` do frontmatter = H1 da página), **C4** (toda página `journeys/*.md` listada em `journeys.md`; aviso se ausente da nav do `mkdocs.yml`), **C5** (aviso: `[C]` com uma só fonte citada);
   - garantir que V8 cubra `journeys/` e `business-rules.md` (a busca já é recursiva em `docs/context`; confirmar).
2. Criar `scripts/test-validate-engineering-context.sh` com fixtures em `mktemp -d` cobrindo: formato antigo sem `journeys/` (passa), formato novo válido (passa), RN sem "Rastreabilidade técnica" (falha C1), RN fora do catálogo (falha C2), referência pendente (falha C2), `journey_id` divergente (falha C3), RN duplicada em duas jornadas (falha unicidade) e credencial em cartão RN (falha V8).

**Arquivos a modificar**
- `scripts/validate-engineering-context.sh` — checagens novas
- `scripts/test-validate-engineering-context.sh` — novo

**Verificação**
- `bash scripts/test-validate-engineering-context.sh` → todos os cenários com o resultado esperado e `exit 0`
- `bash scripts/validate-engineering-context.sh ../../chargeback/chargeback-docs-apm` **antes do piloto** → continua passando (retrocompatibilidade com o formato atual)

---

### Fase 7 — Distribuição e documentação do framework

**Objetivo e critérios de aceite atendidos**: REQ-9 (disponível aos consumidores do CLI)
**Pré-requisitos**: Fases 1–6

1. `app/manifest/assets-manifest.json`: adicionar `"agents/fiserv-techdocs.agent.md": ["skills/business-rules-extraction"]` em `dependencies` (fechamento transitivo; ADR-0005) e `skills/business-rules-extraction` no grupo `skills`, se a lista for explícita.
2. `CATALOG.md`: nova linha da skill (`Multi-stack | Approved`).
3. `docs/agents/README.md`: atualizar as seções de `fiserv-context-discovery` (Fase 4/parâmetros/exemplo com `Foco: regras`), `fiserv-context-auditor` (V10) e `fiserv-techdocs`.
4. `CHANGELOG.md` → `Unreleased`: Adicionado (skill, ADR-0012, teste do validador) e Alterado (3 agentes, templates, validador, manifesto).

**Arquivos a modificar**
- `app/manifest/assets-manifest.json`, `CATALOG.md`, `docs/agents/README.md`, `CHANGELOG.md`

**Verificação**
- `cd app && npm test` → a suíte de manifesto/presets passa (dependência resolvível, sem ciclo). Se `cliCommandsIntegration`/`cliDistGate` falharem por timeout, rerodar isoladamente (flakiness conhecida do ambiente)
- `git status --short` no repo inteiro → só os arquivos previstos alterados

---

### Fase 8 — Piloto P0: preparação e inventário de jornadas (chargeback-docs-apm)

**Objetivo e critérios de aceite atendidos**: REQ-10 (piloto com todas as jornadas)
**Pré-requisitos**: Fases 1–7 concluídas (agentes atualizados disponíveis no workspace)

1. Criar a branch no `chargeback-docs-apm` (ex.: `feature/regras-negocio-por-jornada`) — não trabalhar na `main`.
2. Baseline: `bash <framework>/scripts/validate-engineering-context.sh .` e `python3 -m mkdocs build --strict`, ambos passando.
3. Executar `@fiserv-context-discovery` com `Escopo: apm`, `Foco: regras`, `Jornadas: todas`, só a etapa 4a. Inventariar os gatilhos dos 18 Components e propor a lista de jornadas. Hipótese inicial `[I]` a confirmar: JRN-001 Disputa Visa, JRN-002 Disputa Mastercard, JRN-003 Instrução Bankworks, JRN-004 Self-service EC, JRN-005 Conciliação batch, mais candidatas para Elo/Amex, MED (relatórios de infração), estorno em massa, gestão de documentos, integração Salesforce/CRM e API externa.
4. Confirmar a lista com o usuário/owner, reescrever `journeys.md` como índice e registrar em `_progress.md` a matriz `jornada × Component` e a ordem dos lotes (por criticidade: financeiras primeiro).

**Arquivos a modificar**
- `docs/context/journeys.md`, `docs/context/_progress.md`, `docs/context/sources.md`

**Verificação**
- Cada gatilho inventariado (endpoint/tela/job/listener) está associado a exatamente uma jornada ou marcado como fora de escopo com motivo

---

### Fase 9 — Piloto P1: extração por jornada, em lotes (chargeback-docs-apm)

**Objetivo e critérios de aceite atendidos**: REQ-1, REQ-2, REQ-3, REQ-10
**Pré-requisitos**: Fase 8

1. Para cada lote (1–3 jornadas, na ordem de `_progress.md`): executar o Discovery com `Foco: regras` e `Jornadas: <lote>` e gerar `journeys/JRN-NNN-<slug>.md` com os cartões RN. Mover as RN-001..016 existentes para a jornada primária sem renumerar; regras novas a partir de RN-017.
2. Ao fim de cada lote: rodar o validador; rodar `@fiserv-context-auditor` (V10 restrita ao lote) antes de avançar; corrigir os achados Bloqueantes/Altos.
3. **Revisão humana obrigatória**: lotes que tocam `chargeback-batch` (DBT-001 — nunca reproduzir a credencial) ou o fluxo MED (`med-api`/`chargeback-api-backoffice`, DBT-002) só seguem com o OK do owner ou do `fiserv-architect`, registrado em `doubts.md`.
4. Dúvidas no nível de regra entram em `doubts.md`; dúvida Crítica nova entra nas "Áreas de risco" do `AGENTS.md`.

**Arquivos a modificar**
- `docs/context/journeys/*.md` (novos), `docs/context/doubts.md`, `docs/context/_progress.md`, `AGENTS.md` (se surgir Crítica)

**Verificação**
- Por lote: validador `exit 0`; V10 sem Bloqueante; cobertura de casos de uso dos Components do lote ≥ 90% (ou lacuna justificada em "Cobertura e lacunas")

---

### Fase 10 — Piloto P2: consolidação e publicação (chargeback-docs-apm)

**Objetivo e critérios de aceite atendidos**: REQ-3, REQ-8
**Pré-requisitos**: Fase 9 com todos os lotes concluídos

1. Discovery: gerar `business-rules.md`, reduzir `domains/*.md` a índice e atualizar `golden-questions.md` (≥ 40% no nível de regra), `sources.md` (padrões de busca de regras) e `_progress.md` (Fase 4 concluída).
2. TechDocs (`📄 Publish TechDocs`): nav "Jornadas e regras" no `mkdocs.yml` e bloco "Como ler as regras de negócio" em `docs/index.md`.

**Arquivos a modificar**
- `docs/context/business-rules.md` (novo), `docs/context/domains/*.md`, `docs/context/golden-questions.md`, `docs/context/sources.md`, `docs/context/_progress.md`, `mkdocs.yml`, `docs/index.md`

**Verificação**
- `python3 -m mkdocs build --strict` sem erro; páginas de jornada renderizam os diagramas Mermaid

---

### Fase 11 — Piloto P3: auditoria completa (chargeback-docs-apm)

**Objetivo e critérios de aceite atendidos**: REQ-7, REQ-10
**Pré-requisitos**: Fase 10

1. `@fiserv-context-auditor` em modo **AUDITORIA** (sessão nova), com V1–V10, gerando `docs/context/validation-report.md`.
2. Corrigir via Discovery até chegar a veredito ≥ "Aprovado com ressalvas", sem Bloqueante; atualizar `validation_status` no frontmatter.

**Verificação**
- `validation-report.md`: 0 Bloqueantes; RN fiéis ≥ 95%; cobertura de casos de uso ≥ 90%; validador e `mkdocs build --strict` passando

---

### Fase Final — Validação DoD ⚠️ OBRIGATÓRIA

1. Concluídas todas as fases acima, invocar **obrigatoriamente**:
   ```
   @fiserv-dod Valide o DoD desta tarefa: Regras de negócio por jornada nos agentes de documentação
   ```
   Ou usar o botão **✅ Validate DoD** no agente `fiserv-plan`. Executar em cada repositório afetado (framework e chargeback-docs-apm).
2. Aguardar decisão **APROVADO ✅** — sem aprovação, a tarefa não está concluída
3. Se **BLOQUEADO ❌**: corrigir os itens apontados e re-invocar `@fiserv-dod`

---

## Rastreabilidade e Estratégia de Testes

| Requisito / critério de aceite | Fase / arquivos | Nível e cenário de teste | Comando / evidência esperada |
|-------------------------------|----------------|-------------------------|-----------------------------|
| REQ-1 Regras extraídas do código com granularidade de condição/resultado | F1 skill, F3 discovery, F9 | Auditoria V10 fidelidade (amostra ≥ 20) | `validation-report.md`: RN fiéis ≥ 95% |
| REQ-2 Dupla camada negócio + `arquivo:linha` | F1, F5, F6 (C1) | Validador C1 + V10 dupla camada | teste "RN sem Rastreabilidade técnica" falha; piloto passa |
| REQ-3 Página por jornada + catálogo único | F2, F3, F6 (C2–C4), F10 | Validador C2–C4 | testes C2/C3/unicidade falham como esperado; piloto `exit 0` |
| REQ-4 Compatível com RAG/IDs estáveis | F2, F6 | Unicidade H1/H2, frontmatter | `test-validate-engineering-context.sh` `exit 0` |
| REQ-5 Sem secret/PII/PCI | F1, F6 (V8), F9 | Cenário de credencial no cartão + V8 do auditor | teste V8 falha como esperado; relatório sem achado V8 |
| REQ-6 Execução incremental | F3, F8–F9 | `_progress.md` com matriz por lote | matriz preenchida ao fim de cada lote |
| REQ-7 Auditoria de completude/fidelidade | F4, F11 | V10 completa | cobertura de casos de uso ≥ 90% |
| REQ-8 Publicação para a liderança | F5, F10 | Build TechDocs | `mkdocs build --strict` OK; bloco "Como ler" presente |
| REQ-9 Distribuição via CLI | F7 | Testes de manifesto do `app/` | `npm test` verde |
| REQ-10 Piloto com todas as jornadas | F8–F11 | Matriz jornada × Component 100% concluída | `_progress.md` + `validation-report.md` |
| Não regressão (formato antigo) | F6 | Cenário "sem journeys/" | validador passa no `chargeback-docs-apm` antes do piloto |

---

## Definition of Done (DoD)

| # | Critério | Aplicável? | Como verificar |
|---|----------|------------|----------------|
| 1 | Cobertura ≥ 90% | N/A — sem código de aplicação; o script Bash ganha teste de cenários (`scripts/test-validate-engineering-context.sh`) | todos os cenários verdes |
| 2 | Segurança | ✅ sempre | `@fiserv-security` — GR-SEC-01/03 sobre a skill, os templates e o conteúdo do piloto (DBT-001) |
| 3 | Resiliência | N/A — sem integração externa | — |
| 4 | OpenAPI | N/A — sem endpoint | — |
| 5 | Code Review | ✅ sempre | `@fiserv-reviewer` — zero [BLOCKING] |
| 6 | TechDocs | ✅ sempre | `@fiserv-techdocs` — framework: `docs/agents/README.md` + ADR-0012 + CHANGELOG; APM: nav/index + `fiserv-context-auditor` (modo PR/AUDITORIA) |

> ⚠️ **Gate obrigatório**: ao concluir todas as fases, execute a **Fase Final — Validação DoD** acima ou use o botão **✅ Validate DoD**.
> A tarefa **NÃO está concluída** sem aprovação **APROVADO ✅** do `fiserv-dod`.

---

## TechDocs

**Feature slug**: `regras-de-negocio-por-jornada`
**O que documentar**:
- Propósito: granularidade de regras de negócio por jornada, extraída do código
- Novo artefato `journeys/` + `business-rules.md` e o cartão RN em duas camadas
- Novos parâmetros do Discovery (`Foco`, `Jornadas`) e a V10 do Auditor
- Decisões da ADR-0012

**Arquivo principal**: framework — `docs/agents/README.md` (seções dos agentes) + `docs/adr/0012-regras-de-negocio-por-jornada.md`; APM — `docs/index.md` ("Como ler as regras de negócio")
**Atualizar também**: `mkdocs.yml` nav do `chargeback-docs-apm`

> Após a implementação: **📄 Generate TechDocs** (botão acima)

---

## Riscos e Guardrails

| Item | Detalhe |
|------|---------|
| Guardrails aplicáveis | GR-SEC-01, GR-SEC-03 (literais de teste/fixture/properties nunca copiados) |
| Áreas de risco (AGENTS.md do APM) | DBT-001 (credencial em `chargeback-batch/README.md`) e DBT-002 (consumidor desconhecido do MED) — revisão humana obrigatória nos lotes afetados (Fase 9) |
| Alucinação de regra | Mitigação: `arquivo:linha` obrigatório (C1), V10 com reabertura da fonte, teste não eleva confiança |
| Volume do piloto | 18 Components e centenas de casos de uso. Mitigação: lotes, checkpoint em `_progress.md`, auditoria por lote. Risco de esgotar o contexto do modelo em uma sessão — retomar pelo `_progress.md` |
| Divergência entre catálogo e jornadas | Mitigação: C2 determinístico no CI |
| Retrocompatibilidade | Outros APMs no formato antigo continuam válidos (checagens condicionais a `journeys/`) |
| Gap pré-existente | `fiserv-context-discovery`/`fiserv-context-auditor`/`engineering-context` não estão no `assets-manifest.json` — fora do escopo, registrado |
| ADR necessário | Sim — ADR-0012 |
| Escalação | `fiserv-security` (revisão GR-SEC do piloto); `fiserv-architect` só se o owner não responder sobre DBT-001/002 |
| SLO impact | Baixo — documentação e agentes, sem runtime |

---

## Fluxo SDLC desta Tarefa

```
fiserv-plan (este plano)
  ↓ ▶ Start Implementation
fiserv-implementation (Fases 1–7 no framework)
  ↓ execução do piloto (Fases 8–11): fiserv-context-discovery → fiserv-context-auditor → fiserv-techdocs
  ↓ ✅ Validate DoD
fiserv-dod  →  fiserv-tester → fiserv-security → fiserv-architect → fiserv-reviewer → fiserv-techdocs
  ↓ 🚀 Release Check
fiserv-release
```

---

## Decisões e Escopo

- **Incluído**: skill nova; ajustes em `fiserv-context-discovery`, `fiserv-context-auditor` e `fiserv-techdocs`; templates; validador + teste; manifesto/CATALOG/docs/CHANGELOG; ADR-0012; piloto com todas as jornadas do APM0002806.
- **Excluído deliberadamente**: `fiserv-ask` (não selecionado); registrar os agentes de contexto no `assets-manifest.json` (gap pré-existente, tarefa separada); alterar código dos Components do APM; consultas UAT novas (só se uma RN financeira `[I]` exigir confirmação, dentro das regras de UAT).
- **Suposições**: testes automatizados não contam como fonte independente para `[C]`; RN-001..016 mantêm os IDs; a lista final de jornadas é confirmada com o owner na Fase 8; a criação da branch do piloto no `chargeback-docs-apm` fica a cargo da implementação.
