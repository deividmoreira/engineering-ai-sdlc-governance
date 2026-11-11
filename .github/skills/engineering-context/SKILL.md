---
name: engineering-context
description: Referência única de convenções para o levantamento e a auditoria de contexto de engenharia de uma aplicação legado (APM) — proveniência e confiança [C][I][X][O], hierarquia de verdade, regras de UAT, prioridade de dúvidas, contrato de frontmatter para RAG, padrões de busca determinística por stack e checklist de segurança. Consumida por fiserv-context-discovery e fiserv-context-auditor; nunca invocada diretamente pelo usuário.
category: documentation
appliesTo: [Java, Node.js, Python, Dart, Go, .NET, PLSQL, Oracle]
version: 1.0.0
---

# Objetivo

Padronizar como o contexto de engenharia de um APM (aplicação de negócio) é levantado, registrado e validado, para que agentes de código e um RAG futuro consigam distinguir **fato** de **inferência** e **dúvida** sem depender da leitura humana de cada fonte original.

Esta skill não produz documentação sozinha — é a referência de convenções compartilhada por:
- `fiserv-context-discovery` — levanta o contexto (escopo `apm` ou `component`)
- `fiserv-context-auditor` — audita o contexto já levantado (modo `AUDITORIA` ou `PR`)

# Terminologia (usar sempre, sem variação)

| Termo | Significado |
|---|---|
| **APM ID** | Identificador da aplicação de negócio no catálogo corporativo (ex.: `APM0002806`), que agrupa vários repositórios/Components (APIs, jobs, frontends, libs) |
| **APM (Dynatrace)** | Ferramenta de observabilidade usada como fonte de execução real (chamadas observadas), nunca confundir com APM ID |

Nunca escreva apenas "APM" quando o sentido não for óbvio pelo contexto da frase — qualifique como "APM ID" ou "APM (Dynatrace)".

# Convenção de confiança — toda afirmação tem fonte e nível

| Marca | Nome | Critério |
|---|---|---|
| `[C]` | Confirmada | Duas ou mais fontes independentes concordam, ou confirmação por execução (APM/Dynatrace, UAT) |
| `[I]` | Inferida | Apenas uma fonte (geralmente só o código) |
| `[X]` | Conflitante | Fontes divergem — **descreva as duas versões**, nunca escolha uma |
| `[O]` | Órfã | Código/tabela sem requisito que explique, ou requisito sem implementação encontrada |

**Formato de fonte** (sempre entre parênteses, logo após a afirmação): `arquivo:linha`, `JIRA-123`, `Confluence: <título>`, `SharePoint: <arquivo>`, `Control-M: <job>`, `APM (Dynatrace)`, `UAT: <consulta>`, ou `owner, <data>` (quando uma dúvida foi respondida pelo application owner).

Regra de ouro: **na dúvida, rebaixe a confiança e gere uma entrada em `doubts.md`.** Um documento incompleto que parece completo é o pior resultado possível — pior do que admitir a lacuna.

# Hierarquia de verdade

1. **Código e execução** (APM/Dynatrace, UAT) descrevem o comportamento **atual**.
2. **JIRA** descreve a **intenção**.
3. **Confluence/SharePoint** são **contexto, provavelmente desatualizado**.

Divergência entre essas fontes **nunca** é resolvida pelo agente — vira `[X]` e uma entrada em `doubts.md`. O agente nunca "decide" qual fonte está certa.

# Regras de acesso a UAT (banco de dados)

- **Permitido**: metadados (dicionário de dados, constraints, triggers, procedures, views, DB links, sinônimos) e consultas agregadas (`COUNT`, `DISTINCT` de colunas de domínio/status, `MIN`/`MAX` de datas).
- **Proibido**: `SELECT *` em tabela de negócio, retorno de dados pessoais ou sensíveis (nome, documento, conta, e-mail, telefone, endereço, valores individuais).
- Toda consulta tem `WHERE`/agregação e limite de linhas, e é **registrada em `sources.md`** (consulta executada, motivo, data).
- Consultar o UAT **apenas para confirmar ou refutar uma hipótese específica** de impacto alto — nunca para exploração livre.

# Prioridade de dúvidas (critério objetivo — nunca subjetivo)

| Prioridade | Critério |
|---|---|
| **Crítica** | Impede alteração segura: integração com outro lado desconhecido, cálculo financeiro, regra regulatória, escrita em tabela compartilhada, integração oculta (observada no APM/Dynatrace e não declarada) |
| **Importante** | Regra ativa sem requisito ou com conflito entre fontes (`[X]`); integração declarada e não observada no APM/Dynatrace |
| **Média** | Comportamento claro no código, mas sem justificativa de negócio conhecida |
| **Nice to have** | Histórico, nomenclatura, possível código morto sem impacto |

Toda dúvida é formulada como **pergunta fechada para o application owner**, respondível em poucos minutos, com a hipótese do agente explícita. Dúvida Crítica em aberto **sempre** aparece em "Áreas de risco" do `AGENTS.md` correspondente.

# Padrões de busca determinística por stack

Prefira busca exaustiva (grep por padrão) a leitura amostral para inventariar entradas/saídas. Registre em `sources.md` quais padrões foram buscados em cada stack.

| Stack | Entradas (APIs/listeners/batch) | Saídas (chamadas/filas/arquivos) | Dados |
|---|---|---|---|
| Java/Spring | `@RestController`, `@RequestMapping`, `@KafkaListener`, `@JmsListener`, `@Scheduled`, classes com `main(` | `RestTemplate`, `WebClient`, `FeignClient`, `KafkaTemplate`, `JmsTemplate`, `FileWriter`/`Files.write` | `@Entity`, `@Table`, `@Query`, `JdbcTemplate`, `*.xml` de MyBatis/Hibernate |
| Node.js/TypeScript | `router.get(`/`post(`, `@Controller()`, `app.listen(`, consumers de fila (`kafkajs`, `amqplib`) | `axios.`, `fetch(`, `fs.writeFile`, publish de fila | migrations, `*.entity.ts`, schemas Prisma/TypeORM |
| Angular/React | Rotas (`RouterModule`, `react-router`), chamadas HTTP (`HttpClient`, `axios`) nos serviços/hooks | mesmo cliente HTTP, acima | N/A (sem persistência própria, geralmente) |
| PL/SQL / Oracle | Packages em `src/package_spec/` e `src/package_body/`, jobs `DBMS_SCHEDULER`, triggers | chamadas a outros schemas, `UTL_HTTP`, `UTL_FILE`, `DBMS_SCHEDULER` externo, DB links | tabelas/colunas lidas e gravadas, `ALL_TAB_COLUMNS`, `ALL_TRIGGERS`, `ALL_DEPENDENCIES`, sinônimos (`ALL_SYNONYMS`), DB links (`ALL_DB_LINKS`) |
| Batch/Shell | scripts `*.sh`, cron/Control-M, arquivos de entrada monitorados (`inotify`, polling de diretório) | `scp`/`sftp`, `mail`, escrita de arquivo de saída com layout fixo | N/A ou chamada a procedures via `sqlplus`/`sqlcl` |

Para cada integração encontrada, registre o **outro lado** se identificável; caso contrário, `outro lado: pendente` — vira automaticamente dúvida Crítica se o sentido for externo ao APM.

# Contrato de frontmatter (camada RAG)

Todo arquivo de `docs/context/` leva este frontmatter YAML:

```yaml
---
apm_id: APM0002806
type: overview | domain | journey | business-rules | integrations | data-model | glossary | decisions | doubts | golden-questions | sources
domain: <nome do domínio, ou "transversal">
journey_id: JRN-NNN        # apenas em docs/context/journeys/*.md
rule_ids: [RN-001, RN-002] # apenas em docs/context/journeys/*.md — RN definidas nesta página
brands: [visa, mastercard, elo]   # omitir se não aplicável
components: [chargeback-api, chargeback-batch]  # repos/Components relacionados
owner: <squad ou application owner>
last_reviewed: 2026-11-07
validation_status: aprovado | aprovado-com-ressalvas | reprovado | pendente
---
```

Regras:
- **Chunk por seção H2.** Cada regra de negócio, termo, integração ou tabela é uma seção H2 autocontida, com ID estável (`RN-014`, `INT-003`, `TERM-007`) e a fonte + confiança **dentro da própria seção** — nunca apenas no topo do arquivo.
- Diagramas em **Mermaid**; se a fonte for SVG (ex.: C4 do draw.io), inclua também descrição em prosa logo abaixo.
- IDs são únicos **dentro do APM ID** — nunca reaproveitar um ID já usado por outra seção, mesmo em arquivo diferente.
- **Uma RN tem uma única definicão**: o cartão `## RN-NNN` só existe em `docs/context/journeys/JRN-{NNN}-{slug}.md`, na jornada primária. `business-rules.md` e `domains/*.md` apenas referenciam por link — nunca copiam o cartão. Ver `.github/skills/business-rules-extraction/SKILL.md` para taxonomia, heurísticas e formato completo do cartão.
- `_progress.md` e `validation-report.md` **não levam** o frontmatter RAG acima (não são conteúdo de consulta, são controle de processo).

# Checklist de segurança (aplicar em todo arquivo de docs/context/ antes de salvar)

- [ ] Nenhuma credencial, token, senha ou string de conexão
- [ ] Nenhum dado pessoal ou valor individual de cliente vindo do UAT (apenas metadados/agregações)
- [ ] Nenhuma consulta registrada em `sources.md` viola as regras de UAT (`SELECT *`, retorno de linha individual)
- [ ] Nenhum hostname/IP real de produção fora do necessário para entender a arquitetura (prefira nome lógico)

Qualquer ocorrência encontrada pelo `fiserv-context-auditor` nesta checklist é severidade **Bloqueante** (V8).

# Formato dos entregáveis

Templates completos de cada arquivo: **[.github/templates/engineering-context/README.md](../../templates/engineering-context/README.md)**.

| Arquivo | Dono | Escopo |
|---|---|---|
| `AGENTS.md` | Discovery (ambos os escopos) | Curto (~150 linhas): propósito, build/test, Áreas de risco, regra de atualização, convenção de confiança |
| `catalog-info.yaml` | Discovery | `System` no repo do APM; `Component`+`API`+`Resource` em cada repo |
| `docs/context/overview.md` | Discovery (escopo `apm`) | Propósito, usuários, stack, C4 em Mermaid, fronteiras, capacidades de negócio |
| `docs/context/domains/<dominio>.md` | Discovery (escopo `apm`) | Índice de regras do domínio (links para `journeys/`) — não define `RN-NNN` |
| `docs/context/journeys.md` | Discovery (escopo `apm`) | Índice de jornadas (links para `journeys/`) — não define `JRN-NNN` |
| `docs/context/journeys/JRN-{NNN}-{slug}.md` | Discovery (escopo `apm`) | Definição única da jornada e dos cartões `RN-NNN` nela descobertos (ver skill `business-rules-extraction`) |
| `docs/context/business-rules.md` | Discovery (escopo `apm`) | Catálogo único e transversal de regras (por jornada, tipo, criticidade, bandeira) — não define `RN-NNN` |
| `docs/context/integrations.md` | Discovery (escopo `apm`) | Direção, tipo, endereço, outro lado, Control-M, APM (Dynatrace), confiança, fonte |
| `docs/context/data-model.md` | Discovery (escopo `apm`) | Tabelas próprias/compartilhadas, leitura/escrita por módulo |
| `docs/context/glossary.md` | Discovery (escopo `apm`) | Termos, siglas, nomenclatura por bandeira |
| `docs/context/decisions.md` | Discovery (escopo `apm`) | Restrições regulatórias, SLAs, links de ADR |
| `docs/context/doubts.md` | Discovery (ambos) | Registro de dúvidas priorizado |
| `docs/context/golden-questions.md` | Discovery (escopo `apm`) | 15-20 perguntas de referência, pendentes de validação do owner |
| `docs/context/sources.md` | Discovery (ambos) | Cobertura por fonte, lacunas, consultas UAT, padrões buscados |
| `docs/context/_progress.md` | Discovery (ambos) | Checkpoint incremental do levantamento |
| `docs/context/validation-report.md` | Auditor | Veredito, achados V1-V9, métricas |

# Validação automática (Fase 6 — preparação para RAG)

`scripts/validate-engineering-context.sh [caminho-do-repo]` (neste framework) verifica, de forma determinística: estrutura mínima (V1), presença e chaves obrigatórias do frontmatter em todo arquivo de `docs/context/` (exceto `_progress.md`/`validation-report.md`), unicidade de IDs estáveis (`RN-`, `INT-`, `TERM-`, `DEC-`, `JRN-`, `DBT-`) e um subconjunto determinístico da checklist de segurança (V8: credenciais, chaves privadas, `SELECT *`, strings de conexão com senha). Quando `docs/context/journeys/` existe, o script também aplica as checagens **C1–C5** (cartão de regra completo, referência `RN-NNN` sem pendência, `journey_id` do frontmatter coerente com o H1, página listada no índice, aviso de confiança `[C]` com uma só fonte) definidas em `.github/skills/business-rules-extraction/SKILL.md`. Saída `exit 0` com `docs/context/` ausente (não aplicável), e também quando `journeys/` não existe (formato anterior à ADR-0012 continua válido, sem C1–C5). Este script não substitui a auditoria humana/LLM do `fiserv-context-auditor` — é um gate sintático, rápido e sem custo de modelo, pensado para rodar em todo MR do repositório do APM:

```yaml
# Exemplo de job GitLab CI no repositório dedicado do APM (pós-piloto, Fase 4)
validate-engineering-context:
  stage: test
  script:
    - bash scripts/validate-engineering-context.sh .
  rules:
    - changes:
        - docs/context/**/*
        - AGENTS.md
        - catalog-info.yaml
```

# Escalation

- Fonte inexistente citada (alucinação) → severidade Bloqueante, nunca uma correção silenciosa
- Dúvida Crítica sem resposta do owner após o prazo combinado → escalar para `fiserv-architect` (decisão de unidade de análise/hospedagem) ou `fiserv-security` (acesso a UAT)
- Achado V8 (segurança) em qualquer execução → tratar como incidente de dados, nunca apenas corrigir o arquivo sem reportar

# Referências

- `requirements/engineering-context/levantamento-aplicacao.prompt.md` — origem do fluxo de levantamento (fases 1-9)
- `requirements/engineering-context/validacao-contexto.prompt.md` — origem do fluxo de auditoria (V1-V9, modo PR)
- `docs/adr/0011-apm-engineering-context.md` — decisão arquitetural desta base de conhecimento
- `docs/adr/0012-regras-de-negocio-por-jornada.md` — evolução: regras de negócio por jornada, em duas camadas
- `.github/skills/business-rules-extraction/SKILL.md` — taxonomia, heurísticas por stack, cartão de regra, V10
- `docs/plans/apm-knowledge-base-techdocs.md` — plano completo
- `.github/agents/fiserv-context-discovery.agent.md`
- `.github/agents/fiserv-context-auditor.agent.md`
- `.github/skills/task-context-discovery/SKILL.md` — modelo de checkpoint incremental reaproveitado por `_progress.md`
