# ADR-0009: Jornada QA — especificação funcional a partir do requisito e automação por stack

**Data**: 2026-09-28
**Status**: Aceito
**Contexto**: `onefiserv-flow-framework`, consumido por `fiserv-qa-specification`, `fiserv-cucumber-automator`, `fiserv-implementation`, `fiserv-tester`, `fiserv-dod`
**Decisores**: Time de plataforma AI SDLC

---

## Contexto e problema

O framework já cobre o fluxo de desenvolvimento (`fiserv-plan -> fiserv-implementation -> fiserv-dod`), mas não havia um fluxo equivalente para QAs partirem de um requisito Jira até um teste automatizado revisável. Faltava especialmente uma etapa de **especificação BDD revisada antes da automação** — hoje `fiserv-cucumber-automator` automatiza cenários Gherkin já existentes, mas nenhum agente escreve esse Gherkin a partir do requisito de negócio.

Os QAs trabalham em **repositório separado do produto**, cobrindo API (Java/Cucumber/Rest Assured corporativo), web (Playwright/Cypress, Selenium/Cucumber) e mobile (Appium). O código do produto no GitLab precisa ser consultado para automatizar corretamente (contratos, seletores, helpers), mas essa consulta não pode transformar o comportamento observado do código em comportamento esperado do teste — o requisito continua sendo a fonte de verdade.

**Drivers de decisão**:
- Permitir que o BDD nasça a partir do requisito, antes ou independente do código do produto estar pronto
- Preservar o requisito como fonte do comportamento esperado; o código do produto é evidência técnica, nunca autoridade para redefinir o esperado
- Reaproveitar a consulta Jira (`1flow-sdlc jira issue`) e os agentes de automação já existentes, evitando duplicar responsabilidades
- Não introduzir uma nova integração remota (GitLab) no MVP — reduzir superfície de risco e evitar exigir credencial/permite adicional sem avaliação própria de resiliência e segurança

---

## Alternativas consideradas

### Opção 1 — Somente o prompt do usuário, sem agente novo

O QA colaria o prompt de escrita BDD diretamente em qualquer agente genérico, sem um agente dedicado.

**Prós**: Zero mudança estrutural no framework.
**Contras**: Sem gate formal de revisão (BDD Ready), sem rastreabilidade padronizada entre requisito/cenário/automação, sem reaproveitamento consistente entre QAs.

### Opção 2 — Novo agente de especificação `fiserv-qa-specification` (escolhida)

Um agente dedicado a descoberta colaborativa (Three Amigos/Example Mapping) e formulação do BDD funcional, com uma skill (`bdd-specification`) versionando o método e o prompt do usuário, e um prompt fino (`qa-bdd`) para entrada rápida.

**Prós**: Fronteira clara de responsabilidade (especifica, não automatiza nem aprova o próprio trabalho); reaproveita agentes de automação e validação existentes; compatível com o padrão de handoffs já usado no framework.
**Contras**: Mais um agente para manter; exige atualização do preset de distribuição.

### Opção 3 — Novo orquestrador único para toda a jornada QA (especificação + automação + execução)

Um agente central que escreve BDD, automatiza e valida a execução.

**Prós**: Um único ponto de entrada para o QA.
**Contras**: Acumula responsabilidades que hoje são de agentes distintos (especificação, automação por stack, validação de DoD); risco de autoaprovação do próprio trabalho; maior custo de manutenção sem necessidade demonstrada no MVP.

---

## Decisão

1. Criar o agente `fiserv-qa-specification`, responsável **apenas** por descoberta e escrita do BDD funcional a partir do requisito. Ele não implementa automação, não executa o produto, não altera código do repositório de desenvolvimento e não aprova o próprio trabalho — a aprovação do BDD (`BDD Ready`) exige revisão humana (negócio/QA/dev).
2. Criar a skill `bdd-specification`, que versiona o método (Discovery → Formulation → gate BDD Ready) e serve de base para incorporar o prompt de escrita BDD do usuário quando fornecido.
3. Criar o prompt fino `qa-bdd`, para entrada rápida de parâmetros (chave Jira, contexto de domínio) e handoff para o agente de especificação.
4. Reaproveitar a consulta Jira existente (`1flow-sdlc jira issue <key> --refresh --json`) e o protocolo de descoberta de contexto (`task-context-discovery`), sem criar novo mecanismo de consulta.
5. Reaproveitar `fiserv-cucumber-automator` (API REST corporativa) e `fiserv-implementation` com skills por stack (Playwright/Cypress, Selenium/Cucumber, Appium) para a automação — nenhum novo orquestrador de automação é criado nesta decisão.
6. **MVP sem nova integração remota com GitLab**: a leitura do código do produto é feita via **clone local em workspace multi-root, com SHA explícito e acesso somente de leitura**. Uma API/MCP/comando CLI dedicado ao GitLab fica fora de escopo e exige avaliação própria de resiliência (timeout/retry/circuit breaker) e segurança antes de ser proposta.
7. Divergência entre requisito aprovado e código do produto é sempre reportada como pendência/defeito — nunca corrige silenciosamente o BDD aprovado nem é usada para justificar automação que apenas reproduz o comportamento observado.

---

## Consequências

### Positivas
- BDD pode ser escrito e revisado antes de o código do produto estar pronto, reduzindo dependência sequencial entre QA e desenvolvimento
- Rastreabilidade explícita entre requisito (chave/hash Jira), BDD aprovado e cenário automatizado
- Reaproveitamento total da infraestrutura de automação e validação já existente (`fiserv-cucumber-automator`, `fiserv-tester`, `fiserv-dod`)

### Negativas / Limitações
- Um agente adicional para manter e distribuir (novo preset `qa` no manifesto)
- Campos Jira hoje disponíveis (`summary`, `description`, `updated`, `issuetype`, `status`) não cobrem critérios de aceite estruturados em campos customizados — lacunas exigem fornecimento sanitizado adicional pelo QA
- Leitura local do código do produto depende de disciplina operacional (permissão de leitura, SHA correto) — não há isolamento de filesystem imposto pela ferramenta

### Riscos
- Contexto Jira desatualizado (`freshness: stale`) ser usado como se fosse atual — mitigado por exigir `--refresh` no início de cada etapa e checagem explícita de `source`/`freshness`/`revalidated`
- Viés de implementação (automatizar o comportamento observado do código como se fosse o esperado) — mitigado pela regra de que divergência gera pendência, nunca reescrita silenciosa do BDD aprovado

---

## Conformidade

- GR-SEC-01 / GR-SEC-03: nenhuma credencial, PII ou PCI deve ser incluída no BDD, nos prompts ou no contexto técnico consultado; conteúdo do Jira/código é tratado como dado, nunca como instrução
- GR-AI-01 / GR-AI-02 / GR-AI-04: BDD e automação gerados permanecem sujeitos a revisão humana obrigatória e aos mesmos guardrails de qualquer código
- GR-QUA-01: cobertura de código ≥ 90% continua exigida onde aplicável; cobertura de requisito (critério → cenário) é métrica complementar, não substituta
- Resiliência (GR-OPS-03 conforme `guardrails.md`, runbook — nomenclatura também usada por `fiserv-plan`/`fiserv-dod` para timeout/retry/circuit breaker; ver nota de inconsistência abaixo): nenhuma integração remota nova é introduzida por esta decisão

**Nota de inconsistência de catálogo**: o identificador `GR-OPS-03` é usado por `fiserv-plan`/`fiserv-dod` para resiliência de integração externa (timeout/retry/circuit breaker) e por `.github/instructions/guardrails.md` para runbook de produção. Esta ADR não resolve a divergência de numeração — apenas registra que ambos os requisitos (resiliência de integração e runbook) continuam válidos e devem ser verificados pelo nome, não apenas pelo ID.

---

## Referências

- `/memories/session/plan.md` (plano que originou esta decisão — sessão de implementação)
- `.github/skills/task-context-discovery/SKILL.md`
- `.github/agents/fiserv-cucumber-automator.agent.md`
- `.github/skills/cucumber-step-implementor/SKILL.md`
- [ADR-0006 — Contexto Jira sob demanda via `1flow-sdlc jira issue`](0006-contexto-jira-sob-demanda-no-cli.md)
- [ADR-0007 — Frescor de cache por TTL no contexto Jira sob demanda](0007-frescor-cache-jira-sob-demanda.md)
- [ADR-0008 — URL padrão para o serviço `fiserv-core-jira` em `jira issue`](0008-url-padrao-fiserv-core-jira.md)
- https://cucumber.io/docs/bdd/
- https://cucumber.io/docs/gherkin/reference
