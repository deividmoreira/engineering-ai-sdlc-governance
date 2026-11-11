---
name: business-rules-extraction
description: Define taxonomia de regra de negócio, criticidade, heurísticas determinísticas de extração por stack, o cartão de regra em duas camadas (negócio + rastreabilidade arquivo:linha), o formato da página de jornada e do catálogo único, a métrica de cobertura e as regras de segurança para documentar regras de negócio a partir do código-fonte. Consumida por fiserv-context-discovery, fiserv-context-auditor e fiserv-techdocs; nunca invocada diretamente pelo usuário.
category: documentation
appliesTo: [Java, Node.js, Python, Dart, Go, .NET, PLSQL, Oracle, Angular, React]
version: 1.0.0
---

# Objetivo

Padronizar como uma **regra de negócio** é identificada no código, registrada com rastreabilidade técnica e publicada em **duas camadas de leitura** — linguagem de negócio (liderança/produto) e referência técnica (`arquivo:linha`, engenharia) — de modo que o resultado seja ao mesmo tempo apresentável e auditável.

Esta skill não substitui `.github/skills/engineering-context/SKILL.md` — reutiliza integralmente as convenções de confiança `[C][I][X][O]`, hierarquia de verdade, regras de UAT e contrato de frontmatter RAG já definidas ali. Esta skill acrescenta **o que é uma regra, como procurá-la e como registrá-la** no nível de jornada.

Consumida por:
- `fiserv-context-discovery` — extrai as regras durante a Fase 4 do levantamento
- `fiserv-context-auditor` — audita fidelidade e completude das regras (V10)
- `fiserv-techdocs` — publica a seção "Regras de negócio" nas docs de feature e a navegação de jornadas/catálogo

# Taxonomia de regra (campo `Tipo`)

| Tipo | O que é |
|---|---|
| **Validação de entrada** | Formato, obrigatoriedade, tamanho, padrão de um campo recebido |
| **Elegibilidade/autorização** | Condição que permite ou nega uma operação (perfil, permissão, estado prévio) |
| **Cálculo (financeiro)** | Qualquer fórmula que produza um valor monetário ou percentual |
| **Prazo/temporal** | Janela de tempo, SLA, vencimento, data limite |
| **Decisão/roteamento** | Variação de comportamento por bandeira, etapa, canal ou tipo de operação |
| **Transição de estado** | Mudança de status permitida/proibida e seu gatilho |
| **Parametrização** | Comportamento controlado por configuração externa (`properties`, `@Value`, feature flag) |
| **Integração condicional** | Chamada a um serviço externo que só ocorre sob certa condição |
| **Erro/reprocessamento** | Comportamento em falha: retry, fila morta, compensação, bloqueio |

# Criticidade

| Criticidade | Critério |
|---|---|
| **Financeira** | Envolve valor monetário, taxa, cálculo que afeta saldo ou cobrança |
| **Regulatória** | Decorre de norma de bandeira (Visa/Mastercard/Elo/Amex) ou exigência legal/PCI |
| **Operacional** | Afeta o fluxo do processo, mas sem impacto financeiro/regulatório direto |
| **Informativa** | Mensagem, log, rótulo — sem efeito de decisão |

Regra **financeira** ou **regulatória** registrada sem `[C]` (confirmada) gera automaticamente uma dúvida **Crítica**, pela mesma tabela de prioridade de `engineering-context`.

# Heurísticas determinísticas por stack (complemento à tabela de `engineering-context`)

Prefira busca exaustiva (grep por padrão) a leitura amostral. Registre em `sources.md` quais padrões foram usados.

| Stack | O que buscar | O que revela |
|---|---|---|
| **Java/Spring (hexagonal)** | `**/usecase/**`, `**/validation/**` | onde a regra normalmente vive |
| | `throw new .*Exception` | condição de rejeição e código/mensagem de erro |
| | Bean Validation: `@NotNull\|@Size\|@Pattern\|@Valid\|@Min\|@Max` | validação de entrada |
| | `enum .*(Status\|Stage\|Type\|Reason)` + `set<Status>(\|builder().status(` | estados e transições |
| | `LocalDate\|ChronoUnit\|plusDays\|isBefore\|isAfter` | prazos/temporal |
| | `BigDecimal` + `multiply\|divide\|subtract\|setScale` | cálculo financeiro |
| | `switch`/`if` sobre enum de bandeira, ou `factory`/`strategy` por bandeira | decisão/roteamento |
| | `@Value\|@ConfigurationProperties` | parametrização |
| | `@Scheduled\|@SchedulerLock` | erro/reprocessamento |
| **Angular/React** | `Validators.` | validação de entrada |
| | guard de rota, condicional por perfil/status | elegibilidade/autorização |
| **PL/SQL/Oracle** | `RAISE_APPLICATION_ERROR` | condição de rejeição |
| | `CASE`, `IF`/`ELSIF` sobre coluna de domínio | decisão/roteamento |
| | Triggers | transição de estado disparada por DML |
| **Batch/Shell** | condicionais, códigos de saída | erro/reprocessamento |

Para cada Component, a cobertura é `casos de uso com RN (ou marcados pass-through) / total de casos de uso` — meta ≥ 90%, registrada em `_progress.md` (ver seção "Cobertura").

# Procedimento de extração por jornada

Uma jornada é um fluxo ponta a ponta disparado por um gatilho observável (endpoint, tela, job agendado, listener de fila) e que termina em um resultado observável (resposta, arquivo, registro persistido, notificação).

1. **Gatilho**: identifique o controller/adapter/listener/job que inicia o fluxo.
2. **Caso de uso**: siga até a classe de aplicação/domínio que orquestra a regra (ex.: `usecase/`, `service/`).
3. **Validações**: liste cada validação de entrada e de estado aplicada antes de prosseguir.
4. **Decisão/roteamento**: identifique variações por bandeira, etapa, canal ou parâmetro.
5. **Portas de saída**: liste integrações condicionais, persistência e eventos emitidos.
6. **Resultado**: descreva o resultado observável (sucesso, erro, estado final).

Cada desvio condicional relevante dentro desse rastreio vira um cartão `RN-NNN`, **ou** é explicitamente marcado como `sem regra de negócio (pass-through)` quando o código apenas repassa um valor, sem decisão. Essa marcação conta para a métrica de cobertura — não é omissão.

# Cartão de regra (`## RN-NNN: {nome}`)

Um H2 por regra, metadados logo abaixo do título, subseções em H3. Definida **uma única vez**, na jornada primária onde a regra é aplicada pela primeira vez no fluxo; demais jornadas e o catálogo apenas referenciam o ID.

```markdown
## RN-{NNN}: {nome da regra}
**Confiança**: `[C|I|X|O]` — **Fonte**: {arquivo:linha, JIRA-123, ou owner, data}
**Tipo**: {uma da taxonomia} — **Criticidade**: {financeira|regulatória|operacional|informativa}
**Bandeiras**: {Visa, Mastercard, Elo, Amex, ou "todas"/"N/A"}
**Jornada primária**: JRN-{NNN} — **Jornadas secundárias**: {JRN-NNN, ...ou "nenhuma"}
**Components**: {component-1, component-2}

### Em linguagem de negócio
{1 a 3 frases, sem jargão técnico — o que a regra garante e por quê, na perspectiva de quem opera o processo}

### Quando se aplica
{gatilho/contexto em que a regra é avaliada}

### Condições e resultado
| Condição | Resultado | Código/mensagem |
|---|---|---|
| {condição observada no código} | {o que acontece} | {código de erro/status, se houver} |

### Parâmetros configuráveis
| Chave | Descrição | Default (não sensível) |
|---|---|---|
| {nome da property/flag, ou "nenhum"} | {o que controla} | {valor, nunca secret} |

### Exceções e reprocessamento
{comportamento em falha: exceção lançada, retry, fila morta, compensação}

### Rastreabilidade técnica
`{Classe}#{método} — {arquivo}:{linha}`

### Evidência de teste
{arquivo de teste que exercita a condição, se existir — nunca eleva a confiança a [C], pois não é fonte independente do código}

### Dúvidas relacionadas
{DBT-NNN, ou "nenhuma"}
```

**Regras invioláveis do cartão**:
- "Rastreabilidade técnica" é **obrigatória** para toda RN — sem ela, a regra não está pronta para publicação (ver validador, checagem C1).
- "Em linguagem de negócio" nunca afirma mais do que a "Rastreabilidade técnica" sustenta — extrapolação é achado de auditoria (V10, severidade Média).
- Teste automatizado não é fonte independente do código — não eleva `[I]` para `[C]`. Duas fontes independentes (ex.: código + JIRA, ou código + confirmação do owner) é que elevam a confiança.

# Página de jornada (`docs/context/journeys/JRN-{NNN}-{slug}.md`)

Uma página por jornada, com todos os cartões RN descobertos nela. Estrutura:

1. **Resumo executivo** — 2-3 frases, público de liderança.
2. **Atores, gatilho e resultado**.
3. **Fluxo ponta a ponta** — diagrama `sequenceDiagram` (Mermaid).
4. **Etapas** — tabela `etapa | Component | RN aplicadas`.
5. **Estados** (quando a jornada tem máquina de estado) — diagrama `stateDiagram-v2`.
6. **Variações por bandeira** — tabela `bandeira × etapa × RN` quando aplicável.
7. **Caminhos alternativos e erros**.
8. Os cartões `## RN-NNN` descobertos nesta jornada (definição única).
9. **Regras de outras jornadas aplicadas aqui** — apenas links, nunca redefinição.
10. **Cobertura e lacunas** — % de casos de uso mapeados nesta jornada e o que ficou pendente.

# Catálogo único (`docs/context/business-rules.md`)

Índice transversal, nunca redefine uma RN:

1. **Índice por jornada** — tabela `JRN | RN | nome | tipo | criticidade | confiança`.
2. **Regras críticas** — apenas financeiras/regulatórias, para leitura rápida de risco.
3. **Índice por tipo** — agrupado pela taxonomia.
4. **Índice por bandeira** — matriz bandeira × etapa × RN.

# Cobertura

Métrica por Component: `casos de uso com RN ou pass-through / total de casos de uso identificados`. Meta ≥ 90%. Registrar em `_progress.md`, na matriz `jornada × Component`. Lacuna abaixo da meta é relatada em "Cobertura e lacunas" da página de jornada, nunca omitida silenciosamente.

# Segurança (aplicar sempre, nas três camadas: discovery, auditor, techdocs)

- **Nunca** copiar valor literal de teste, fixture, arquivo `.properties`/`.yml` ou retorno de consulta UAT (PAN, CPF/CNPJ, conta, e-mail, valor individual, credencial, token, string de conexão). Descreva a **condição**, nunca o dado.
- Mensagens de erro só são transcritas se não interpolarem dado capturado em runtime (ex.: `"Valor inválido"` pode; `"Cliente 12345 não encontrado"` não).
- Parâmetro configurável no cartão nunca inclui valor de segredo, mesmo que o default do código não seja sensível em si — se houver dúvida, descrever o nome da chave e omitir o valor.
- Qualquer ocorrência encontrada pelo `fiserv-context-auditor` nesta checklist é severidade **Bloqueante** (mesmo critério V8 de `engineering-context`).

# Proibições

- **Não infira** intenção de negócio além do que o código, a condição e o resultado sustentam — isso é `[I]` e, se relevante, gera entrada em `doubts.md`.
- **Não resolva** divergência entre código e JIRA/Confluence — vira `[X]`, descrevendo as duas versões, nunca escolhendo uma.
- **Não renumere** uma RN já publicada — o ID é estável; uma regra alterada mantém o ID e atualiza o conteúdo.
- **Não duplique** a definição de uma RN em mais de um arquivo — toda referência fora da jornada primária é link, nunca cópia do cartão.

# Referências

- `.github/skills/engineering-context/SKILL.md` — convenções compartilhadas de confiança, hierarquia de verdade, UAT e frontmatter RAG
- `.github/templates/engineering-context/README.md` — templates de `journeys/`, `business-rules.md` e `domains/`
- `.github/agents/fiserv-context-discovery.agent.md`
- `.github/agents/fiserv-context-auditor.agent.md`
- `.github/agents/fiserv-techdocs.agent.md`
- `docs/adr/0012-regras-de-negocio-por-jornada.md`
