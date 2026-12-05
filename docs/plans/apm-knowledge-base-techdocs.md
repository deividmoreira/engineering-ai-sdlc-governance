# Plano: Base de conhecimento do APM (contexto de engenharia + TechDocs + RAG)

> Adotar os requisitos de engenharia de contexto (`requirements/engineering-context/`) como **padrão do conteúdo**: levantamento em várias fontes, níveis de confiança `[C] [I] [X] [O]`, registro de dúvidas, perguntas de referência e auditoria independente. Sobre esse padrão, este plano acrescenta a **camada de publicação** (Backstage/TechDocs no nível do APM) e a **camada de RAG** (metadados, chunking, ingestão e avaliação). Os dois prompts viram agentes do framework, e o `fiserv-techdocs` passa a publicar o contexto.

**Classificação de Risco**: 🟡 Médio (muda o processo de documentação e os agentes usados por vários times; não toca código de produção)
**ADR necessário**: Sim. `docs/adr/NNNN-apm-engineering-context.md`
**Task Context**: Nenhum
**Requisitos de origem**: `requirements/engineering-context/levantamento-aplicacao.prompt.md` e `requirements/engineering-context/validacao-contexto.prompt.md`
**APM piloto**: APM0002806 — Chargeback (18 Components no workspace `gitlab/chargeback`)
**Versão**: 2 (revisada após confronto com os requisitos; a matriz de aderência está no fim do documento)

---

## Contexto atual (diagnóstico)

- O `kind: System` (`apm0002806-chargeback`) fica dentro do repo `chargeback-api/catalog-info.yml`, com `techdocs-ref` temporário apontando para a branch `backstage-integration`.
- A documentação do APM em `chargeback-api/docs/system/` é só técnica (C1, C2 em draw.io e mapa de impacto).
- Os 18 Components têm de 3 a 8 páginas técnicas cada (arquitetura, endpoints). Não há camada funcional, registro de dúvidas, nível de confiança nem perguntas de referência.
- O `fiserv-techdocs` (cerca de 1.470 linhas) documenta Components e as visões C1/C2 do System. Ele extrai somente do código, não consulta outras fontes e não separa fato de inferência.

---

## Princípios (herdados dos requisitos)

1. **O produto principal é saber o que é fato, o que é inferência e o que é dúvida.** Um mapa incompleto que parece completo é o pior resultado possível.
2. **Toda afirmação tem fonte** (`arquivo:linha`, `JIRA-123`, `Confluence: <título>`, `SharePoint: <arquivo>`, `Control-M: <job>`, `APM (Dynatrace)`, `UAT: <consulta>`) **e nível de confiança**:
   - `[C]` confirmada: duas ou mais fontes independentes, ou confirmação por execução;
   - `[I]` inferida: uma única fonte, inclusive quando é só o código;
   - `[X]` conflitante: as duas versões ficam descritas;
   - `[O]` órfã: código sem requisito, ou requisito sem implementação.
3. **Hierarquia de verdade.** Código e execução mostram o comportamento atual; JIRA mostra a intenção; Confluence e SharePoint são contexto, provavelmente desatualizado. Divergência nunca é resolvida pela IA: vira dúvida.
4. **Somente leitura.** No banco de UAT, apenas metadados e agregações, sem `SELECT *` e sem dados pessoais. Cada consulta é registrada em `sources.md`.
5. **Fatos estruturais antes de interpretação.** Inventário exaustivo e determinístico (grep por padrões, configuração, metadados) antes de ler regras.
6. **Quem levanta não audita.** A auditoria roda em outra sessão, preferencialmente com outro modelo.

### Terminologia

- **APM ID**: identificador da aplicação de negócio (ex.: APM0002806), que agrupa APIs, jobs, frontends e libs.
- **APM (Dynatrace)**: ferramenta de observabilidade usada na Fase 6 para comparar chamadas observadas com integrações declaradas.

Os agentes e templates devem usar sempre esses dois termos, para não confundir os dois sentidos da sigla.

---

## Arquitetura da solução

### Unidade de análise e onde os artefatos ficam

| Nível | Repositório | Artefatos |
|---|---|---|
| **APM** (aplicação de negócio) | Repo dedicado por APM, ex.: `apm0002806-chargeback-context`, dono do `kind: System` | `docs/context/*` completo, `catalog-info.yaml` com System, Resources compartilhados e sistemas externos, `mkdocs.yml`, `AGENTS.md` do APM |
| **Component** (API, job, frontend, lib) | Cada um dos repos atuais | `AGENTS.md` curto (até ~150 linhas) com propósito, build/test, **Áreas de risco do componente** e link para o contexto do APM; `catalog-info.yaml` com Component, API e Resource, mais `context/other-side: pending` quando aplicável; TechDocs técnico atual mantido |

Justificativa: no Chargeback, o APM agrupa 18 repos. Regras, glossário, integrações e dados são compartilhados entre eles, e repetir esse conteúdo em cada repo levaria a divergência. Os agentes de código, porém, precisam das Áreas de risco no próprio repo em que estão trabalhando.

### Entregáveis do contexto (padrão dos requisitos, com extensões deste plano)

| Arquivo | Origem | Conteúdo |
|---|---|---|
| `AGENTS.md` | Requisito | Propósito (3 a 5 linhas), build/test, **Áreas de risco** (dúvidas Críticas abertas e módulos afetados, sem alterar sem revisão humana), regra de atualização no PR, convenção `[C][I][X][O]` |
| `catalog-info.yaml` | Requisito, estendido | System (no repo do APM); Component, API e Resource (filas, diretórios/arquivos, tabelas compartilhadas); anotação `context/other-side: pending` |
| `docs/context/overview.md` | Requisito, estendido | Propósito, usuários, stack, C4 de contexto e containers em **Mermaid**. Extensão: **fronteiras** (escopo dentro e fora, o que pertence a outro APM) e **capacidades de negócio** |
| `docs/context/domains/<dominio>.md` | Requisito, estendido | Fluxos (entrada → processamento → saída), regras, validações, cálculos, estados e transições, erro e reprocessamento. Extensão: cada regra numa **seção H2 com ID estável** (`RN-014`) |
| `docs/context/journeys.md` | **Extensão** | Jornadas ponta a ponta que atravessam vários componentes e domínios (ex.: ciclo do chargeback por bandeira), referenciando domínios e regras por ID |
| `docs/context/integrations.md` | Requisito | Tabela: direção, tipo, endereço/fila/arquivo, outro lado (ou `pendente`), job do Control-M, observado no APM (Dynatrace), confiança, fonte |
| `docs/context/data-model.md` | Requisito | Tabelas próprias ou compartilhadas, leitura e escrita por módulo, triggers e procedures, domínios de valores |
| `docs/context/glossary.md` | Requisito, estendido | Termos, siglas e campos. Extensão: uma seção H2 por termo, com sinônimos e nomenclatura por bandeira |
| `docs/context/decisions.md` | **Extensão** | Restrições regulatórias (prazos das bandeiras, BACEN/MED), SLAs e links para ADRs, sempre com fonte e confiança |
| `docs/context/doubts.md` | Requisito | Registro de dúvidas priorizado (Crítica, Importante, Média, Nice to have), com resumo e as 10 perguntas que mais destravam o conhecimento |
| `docs/context/golden-questions.md` | Requisito | 15 a 20 perguntas com resposta esperada e fonte, pendentes de validação do owner |
| `docs/context/sources.md` | Requisito | Cobertura por fonte, lacunas, consultas de UAT executadas e padrões de busca usados |
| `docs/context/_progress.md` | Requisito | Checkpoint incremental (fases concluídas, módulos analisados, próximos passos) |
| `docs/context/validation-report.md` | Requisito (auditor) | Veredito, critérios, achados, métricas e dúvidas novas |

### Camada RAG (extensão deste plano)

- **Frontmatter YAML** em todos os arquivos de `docs/context/`, com `apm_id`, `type` (overview, domain, journey, integrations, data-model, glossary, decisions, doubts, golden-questions), `domain`, `brands`, `components`, `owner`, `last_reviewed` e `validation_status` (último veredito do auditor).
- **Chunk por seção H2.** Cada regra, termo, integração ou tabela é uma seção que se sustenta sozinha, com ID estável e com a fonte e a confiança na própria seção, para que o chunk nunca perca a proveniência.
- **Diagramas em Mermaid**, ou com descrição em prosa quando forem SVG.
- **Filtro de confiança no retriever.** Respostas baseadas em `[I]`, `[X]` ou `[O]` precisam sinalizar a incerteza ao usuário. Seções `[X]` sempre vêm acompanhadas da dúvida correspondente.
- **Avaliação contínua** com `golden-questions.md` como conjunto de referência, usando o mesmo limiar do critério V7 (≥ 85% de respostas corretas).

---

## Fases de Implementação

### Fase 1 — ADR e alinhamento com o VP

1. Registrar a ADR com:
   - a convenção `[C][I][X][O]` e a hierarquia de verdade;
   - a unidade de análise (APM mais `AGENTS.md` por componente) e o repo dedicado dono do System;
   - as extensões deste plano (fronteiras, jornadas, decisões, frontmatter RAG);
   - a terminologia "APM ID" × "APM (Dynatrace)".
2. Validar com o VP os pré-requisitos de acesso: JIRA, Confluence, SharePoint, UAT (usuário só de leitura de metadados), export do Control-M, export do Dynatrace (mínimo de 90 dias, cobrindo um ciclo de negócio) e um application owner nomeado.
3. Ajustar os textos dos prompts de requisito para a terminologia padronizada, sem alterar as regras.

**Verificação**: ADR aprovada pelo VP e pelo `fiserv-architect`; tabela de acessos preenchida (acessível sim/não por fonte).

### Fase 2 — Agentes de contexto no framework (*depende da Fase 1*)

1. Criar `.github/agents/fiserv-context-discovery.agent.md` a partir de `levantamento-aplicacao.prompt.md`:
   - fases 1 a 9;
   - modo incremental via `_progress.md`, integrado ao checkpoint de task existente;
   - escrita restrita a `docs/context/`, `AGENTS.md` e `catalog-info.yaml`;
   - parâmetro `escopo`, com valor `apm` (repo do APM, varrendo todos os repos do workspace) ou `component` (gera apenas o `AGENTS.md` e as Áreas de risco do repo, apontando para o contexto do APM).
2. Criar `.github/agents/fiserv-context-auditor.agent.md` a partir de `validacao-contexto.prompt.md`:
   - modos AUDITORIA (V1 a V9) e PR;
   - somente leitura, escrevendo apenas `validation-report.md`;
   - modelo **diferente** do discovery, conforme a política de modelos dos agentes.
3. Criar a skill `.github/skills/engineering-context/SKILL.md` como referência única para os dois agentes, com:
   - convenção de confiança, formato de fonte, regras de UAT e prioridades das dúvidas;
   - formato de cada arquivo, contrato de frontmatter e padrões de busca determinística por stack (Java/Spring, Angular/React, PL/SQL, batch/shell).
4. Criar templates em `.github/templates/engineering-context/` para cada arquivo de entrega.
5. Incluir na skill um **checklist de segurança**: proibido incluir credenciais, strings de conexão, dados pessoais ou valores individuais de UAT (V8).

**Verificação**: os dois agentes rodam num repo de exemplo pequeno; o auditor reprova de propósito um contexto com uma fonte inventada (V2, Bloqueante) e uma afirmação `[C]` com fonte única (V3, Alta).

### Fase 3 — Publicação no TechDocs (*paralelo com a Fase 2*)

1. No `fiserv-techdocs.agent.md`, criar a seção "Publicação do contexto do APM":
   - quando o repo for dono do `kind: System`, gerar ou atualizar a navegação do `mkdocs.yml`: Visão e Fronteiras (`overview`) → Jornadas → Domínios → Integrações → Dados → Glossário → Decisões → Dúvidas → Perguntas de referência → Fontes e Validação → Arquitetura técnica (C1/C2/impacto) → Componentes;
   - o agente **não escreve conteúdo** de `docs/context/`; só publica, navega e vincula.
2. No modo Component, incluir no `docs/index.md` um link para o contexto do APM e para as Áreas de risco do `AGENTS.md`.
3. Migrar as visões C1/C2 do `chargeback-api/docs/system/` para o repo do APM, com C4 em Mermaid no `overview.md` e o draw.io mantido como visão complementar.

**Verificação**: `mkdocs build --strict` sem erro; System renderizado no Backstage com os 18 Components vinculados.

### Fase 4 — Piloto APM0002806 Chargeback (*depende das Fases 2 e 3*)

1. Criar o repo do APM, mover o System e o `catalog/external-systems.yaml` (no mesmo MR, para não quebrar vínculos no Backstage).
2. Rodar `fiserv-context-discovery` com escopo `apm`, em sessões incrementais e com todas as fontes disponíveis. As fontes inacessíveis ficam registradas como lacunas em `sources.md`.
3. Rodar `fiserv-context-discovery` com escopo `component` nos 18 repos, para gerar os `AGENTS.md`.
4. Rodar `fiserv-context-auditor` em modo AUDITORIA, em sessão nova e com outro modelo.
5. Rodada com o application owner: responder às dúvidas Críticas, validar as perguntas de referência e mover as respostas para os domínios com a fonte "owner, data".
6. Repetir os passos 4 e 5 até o veredito **Aprovado**, ou **Aprovado com ressalvas** com plano de ação aceito pelo VP.

**Verificação** (critérios do requisito):

| Critério | Aprovado |
|---|---|
| Achados Bloqueantes | 0 |
| Proveniência suportada (V2) | ≥ 95% |
| Completude de integrações (V4) | 100% |
| Completude de tabelas (V4) | ≥ 95% |
| Perguntas de referência corretas (V7) | ≥ 85% |
| Dúvidas com prioridade correta (V6) | ≥ 90% |

### Fase 5 — Manutenção contínua no fluxo SDLC (*depende da Fase 4*)

1. Incluir no `fiserv-dod` a etapa "Contexto de engenharia", que roda o `fiserv-context-auditor` em **modo PR**. Fica bloqueante quando:
   - uma integração ou tabela compartilhada muda sem atualizar a documentação;
   - o PR toca uma Área de risco sem revisão humana registrada.
2. Atualizar o `fiserv-plan` e o `fiserv-implementation` para ler o `AGENTS.md` e as Áreas de risco antes de planejar ou alterar código.
3. Reauditoria periódica, por exemplo trimestral ou após cada ciclo de releases, com `last_reviewed` vencido gerando alerta.

**Verificação**: um PR de teste que altera uma integração sem atualizar `integrations.md` é bloqueado pelo DoD.

### Fase 6 — Preparação para o RAG (*depende da Fase 4*)

1. Validação no CI do repo do APM:
   - frontmatter conforme schema;
   - IDs únicos e referências cruzadas válidas;
   - toda seção com fonte e confiança;
   - varredura de segurança (V8).
2. Pipeline de ingestão: fonte = `docs/context/**/*.md` (sem `_progress.md`), chunk por H2, metadados = frontmatter mais confiança da seção, citação = URL do Backstage.
3. Avaliação do RAG com `golden-questions.md` validadas pelo owner (≥ 85%). Respostas baseadas em `[I]`, `[X]` ou `[O]` precisam explicitar a incerteza.
4. Repetir o piloto num segundo APM, para validar que agentes e skill são genéricos.

**Verificação**: o CI barra uma seção sem fonte; o relatório de avaliação do RAG fica versionado.

### Fase Final — Validação DoD ⚠️ OBRIGATÓRIA

1. Concluídas as fases acima, invocar `@fiserv-dod Valide o DoD desta tarefa: Base de conhecimento do APM` (ou o botão **✅ Validate DoD**).
2. Aguardar a decisão **APROVADO ✅**. Sem ela, a tarefa não está concluída.
3. Se vier **BLOQUEADO ❌**: corrigir os itens apontados e reinvocar `@fiserv-dod`.

---

## Definition of Done (DoD)

| # | Critério | Aplicável? | Como verificar |
|---|---|---|---|
| 1 | Cobertura ≥ 90% | ✅ apenas para scripts de validação/CI | Testes do validador de frontmatter e de referências |
| 2 | Segurança | ✅ | `@fiserv-security` e V8 do auditor: sem credenciais, PII/PCI ou valores individuais de UAT |
| 3 | Resiliência | N/A | Sem integração runtime |
| 4 | OpenAPI | N/A | Nenhum endpoint novo |
| 5 | Code Review | ✅ | `@fiserv-reviewer` nos agentes, skill e templates: zero [BLOCKING] |
| 6 | TechDocs | ✅ | `mkdocs build --strict` e System renderizado no Backstage |
| 7 | Contexto auditado | ✅ | `validation-report.md` do piloto com veredito **Aprovado** |

---

## Riscos e Guardrails

| Item | Detalhe |
|---|---|
| Guardrails | GR-SEC-01 (sem secrets), GR-SEC-03 (sem PII/PCI), regras de UAT do requisito |
| Alucinação documentada | Mitigada por fonte obrigatória, `[I]` como padrão para fonte única, auditor independente (V2: fonte inexistente é Bloqueante) e filtro de confiança no RAG |
| Falta de acesso às fontes | Levantamento segue registrando lacunas; auditoria tende a "Aprovado com ressalvas". Ação: Fase 1, passo 2 |
| Owner indisponível | Dúvidas Críticas ficam abertas e viram Áreas de risco; o RAG continua útil, mas com a incerteza explícita |
| Desatualização | Modo PR no DoD, `last_reviewed` e reauditoria periódica |
| Custo de execução | Levantamento incremental com `_progress.md`; o escopo `component` é leve |
| Migração do System | Mover System e Location no mesmo MR; validar no Backstage antes de remover do `chargeback-api` |
| Escalação | `fiserv-architect` (hospedagem e unidade de análise), `fiserv-security` (acesso ao UAT) |
| Impacto em SLO | Nenhum |

---

## Fluxo SDLC desta Tarefa

1. `fiserv-plan` (este plano)
2. ▶ Start Implementation → `fiserv-implementation` (Fases 1 a 3, 5 e 6)
3. Piloto (Fase 4) → `fiserv-context-discovery`, depois `fiserv-context-auditor`, depois owner, repetindo até Aprovado
4. ✅ Validate DoD → `fiserv-dod`
5. 🚀 Release Check → `fiserv-release`

---

## Decisões e Escopo

- **Incluído**:
  - agentes `fiserv-context-discovery` e `fiserv-context-auditor`, skill e templates;
  - publicação via `fiserv-techdocs`;
  - modo PR no DoD;
  - piloto Chargeback;
  - preparação e avaliação para o RAG.
- **Excluído deliberadamente**: a implementação do RAG em si (vector store, embeddings, LLM) e a reescrita da documentação técnica dos Components.
- **Suposições**:
  1. Repo dedicado por APM.
  2. Idioma pt-BR, com os termos das bandeiras no original.
  3. O VP aprova as extensões (fronteiras, jornadas, decisões, frontmatter RAG) como adicionais ao padrão.
  4. Existe um application owner disponível para as rodadas de dúvidas.

---

## Anexo — Matriz de aderência aos requisitos

### Levantamento (`levantamento-aplicacao.prompt.md`)

| Requisito | Como o plano atende | Fase |
|---|---|---|
| Parâmetros e fontes (repo, JIRA, Confluence, SharePoint, UAT, Control-M, APM, owner) | Levantamento de acessos e parâmetros do agente discovery | 1, 2 |
| Somente leitura e restrição de escrita | Restrição de escrita no agente discovery | 2 |
| Regras de UAT (metadados, agregações, registro em `sources.md`) | Skill `engineering-context` e V8 do auditor | 2 |
| Fonte e confiança `[C][I][X][O]` em toda afirmação | Princípio 2, skill e frontmatter com confiança por seção | 2, 6 |
| Não inventar; hierarquia de verdade | Princípios 1 e 3 | 2 |
| Busca determinística, com padrões em `sources.md` | Padrões por stack na skill | 2 |
| Trabalho incremental (`_progress.md`) | Integrado ao checkpoint de task | 2 |
| Fases 1 a 9 | Agente `fiserv-context-discovery` | 2, 4 |
| Prioridade objetiva das dúvidas e perguntas fechadas | Skill e template de `doubts.md` | 2 |
| Perguntas de referência (15 a 20, pendentes do owner) | Template e rodada com o owner | 2, 4 |
| `AGENTS.md` com Áreas de risco e regra de manutenção | No repo do APM e em cada componente | 2, 4 |
| `catalog-info.yaml` com Component, API, Resource e `context/other-side: pending` | Discovery mais `fiserv-techdocs` | 2, 3 |
| Entregáveis em `docs/context/` | Todos mantidos, com extensões | 2 |
| Encerramento (cobertura, números, dúvidas Críticas, próximos passos) | Saída obrigatória do agente discovery | 2 |

### Validação (`validacao-contexto.prompt.md`)

| Requisito | Como o plano atende | Fase |
|---|---|---|
| Auditor independente, sessão nova ou outro modelo | Agente `fiserv-context-auditor` com modelo diferente | 2 |
| V1 Estrutura … V9 Manutenibilidade | Implementadas no auditor; V8 também no CI | 2, 6 |
| Critérios numéricos de aprovação | Critério de saída do piloto | 4 |
| Modo PR | Etapa bloqueante no `fiserv-dod` | 5 |
| `validation-report.md` e resposta no chat | Saída obrigatória do auditor; `validation_status` no frontmatter | 2, 6 |

### Extensões deste plano (não exigidas pelos requisitos)

| Extensão | Motivo |
|---|---|
| Repo dedicado por APM, dono do System | Um APM agrupa vários repos; evita duplicar o contexto compartilhado |
| Fronteiras e capacidades em `overview.md` | Responder "isso é responsabilidade deste APM?" |
| `journeys.md` | Fluxos ponta a ponta entre componentes, que os domínios isolados não mostram |
| `decisions.md` | Restrições regulatórias e prazos das bandeiras num lugar só |
| IDs estáveis por seção (`RN-`, `INT-`, `TERM-`) | Rastreabilidade e chunking para RAG |
| Frontmatter, ingestão e avaliação do RAG | Objetivo final: base de conhecimento consultável |
| Publicação no Backstage/TechDocs | Tornar o contexto visível para humanos no portal corporativo |
| Terminologia "APM ID" × "APM (Dynatrace)" | Eliminar a ambiguidade da sigla nos prompts |
