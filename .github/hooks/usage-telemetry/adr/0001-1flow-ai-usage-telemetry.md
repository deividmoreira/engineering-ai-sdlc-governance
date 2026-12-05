# ADR-0001: Telemetria de Uso de IA no 1Flow Framework

## Status
Proposta

> ⚠️ **Parcialmente superseded por [ADR-0002](0002-telemetria-sem-agent-hooks.md)**: o mecanismo de coleta descrito aqui (agent hooks do VS Code) foi substituído por uma arquitetura pull executada no pre-commit, após se confirmar que `chat.useHooks` é forçado a `false` por policy corporativa (`ChatHooks`) em ambientes Fiserv — nenhum agent hook chega a disparar. Os princípios de design (local-first, opt-in, versionado com o código, pseudonimização, marcador semântico dos agentes, guarda anti-vazio) permanecem válidos e foram herdados pela ADR-0002; apenas a camada de captura "quente" (hooks) foi trocada por leitura direta dos transcripts de chat no momento do commit.

## Contexto

O 1Flow Framework (`.github/agents`, `.github/hooks`, `.github/skills`) orquestra um fluxo SDLC completo assistido por IA (plan → implementation → dod → security → architect → reviewer → techdocs → release), mas não há hoje nenhuma visibilidade estruturada sobre **como** esse fluxo está sendo usado: quantos tokens são consumidos por tarefa, quanto tempo é gasto, quais modelos são usados, qual a taxa de aprovação/bloqueio no DoD, e quanto da janela de contexto é ocupada por definições de ferramentas versus histórico de conversa.

Sem esses dados, decisões sobre o framework (ex.: qual modelo recomendar por agente, onde o contexto está sendo desperdiçado, quais etapas do SDLC mais bloqueiam) são feitas sem evidência.

Uma investigação técnica identificou as seguintes fontes de dados disponíveis localmente na máquina do desenvolvedor, sem qualquer dependência de backend externo:

| Fonte | Conteúdo | Confiabilidade |
|---|---|---|
| `chatSessions/<sessionId>.jsonl` (VS Code) | tokens de prompt/completion, créditos, duração, modelo, agente ativo, composição do prompt | Alta nos números; formato de delta log **não documentado como API estável** |
| `debug-logs/<sid>/models.json` | limites de janela de contexto e preços por modelo | Alta — autoritativa |
| `GitHub.copilot-chat/transcripts/<sid>.jsonl` | eventos de turno e de tool call com timestamps | Alta para latência de ferramentas; sem tokens/modelo |
| Hooks do VS Code (`SessionStart`, `PreToolUse`, `PostToolUse`, `Stop`, `SubagentStart/Stop`, `PreCompact`) | payload JSON documentado e estável via stdin | Alta — API oficial |
| `session-store.db` (chronicle) | repositório, branch, nome do agente | Média — sem tokens/custo |
| Git local | branch, commit, autoria | Alta |

Já existia uma tentativa anterior de coletor (`~/.1flow/telemetry/`), porém órfã, sem código correspondente na branch atual e com falha registrada (`extract.jq não produziu turnos`). Decidiu-se **não reaproveitar** esse código e desenhar o coletor do zero, tratando o diretório anterior apenas como dado a ser arquivado.

Uma restrição adicional relevante: o hook de commit (`.git/hooks/pre-commit`) já é ocupado exclusivamente pelo DoD Gate (`.github/hooks/dod-gate/install.sh`, symlink direto). Qualquer nova automação de pre-commit precisa coexistir com esse gate sem substituí-lo.

## Decisão

Adotaremos uma arquitetura de telemetria **local-first, opt-in e versionada com o código**:

1. **Coleta via hooks documentados** (`SessionStart`, `UserPromptSubmit`, `PreToolUse`, `PostToolUse`, `PreCompact`, `SubagentStart`, `SubagentStop`, `Stop`) gravando eventos leves em NDJSON fora do repositório (`~/.1flow/telemetry/events/`), com fail-open absoluto (qualquer erro resulta em `exit 0` silencioso).
2. **Extração best-effort do transcript** (`chatSessions/<sessionId>.jsonl`) para obter tokens, tempo e modelo, com parser que reconstrói o delta log (`kind:0/1/2`) usando a regra **last-write-wins por `requestId`**, e cursor de byte-offset por sessão para processamento incremental.
3. **Marcador semântico emitido pelos próprios agentes 1Flow** (`<!-- 1flow:telemetry {...} -->`) ao final de cada execução, contendo apenas campos estruturados de uma allowlist (agente, outcome, skills usadas, handoff) — nunca texto livre.
4. **Agregação determinística e idempotente** em `.1flow/metrics/<branch-slug>.json`, um arquivo por branch, commitado junto com o código através de um **dispatcher de pre-commit** que roda a telemetria (sem nunca bloquear o commit) antes do DoD Gate existente.
5. **Identificação pseudonimizada**: hash SHA-256 do e-mail git (`userHash`) + domínio em claro (`userDomain`) — nunca o e-mail em claro, nunca conteúdo de prompt/resposta/código.
6. **Qualidade honesta do dado**: todo arquivo produzido carrega um campo `quality.completeness` (`full`/`partial`/`degraded`) e `knownLimitations[]`, reconhecendo explicitamente que o formato do transcript não é uma API estável e que a atribuição de modelo é em escopo de sessão (não por turno, quando há troca de modelo no meio da sessão).

## Alternativas consideradas

1. **Banco de dados SQLite global (ex.: reaproveitar `session-store.db` ou o `metrics.db` legado)** — Prós: consultas ricas via SQL, sem poluir o repositório. Contras: não viaja com o código/branch, não é visível em code review, exige infraestrutura de sincronização entre máquinas para visão agregada do time. Rejeitada para este primeiro momento.
2. **Envio para um backend/dashboard remoto** — Prós: visão centralizada em tempo real. Contras: exige endpoint, autenticação, política de retenção e aprovação de segurança adicional antes de sequer prototipar; maior superfície de risco de privacidade. Adiada para uma fase futura, após validar o valor do dado localmente.
3. **Usar apenas `debug-logs/main.jsonl`** — Prós: já teria hook de sessão. Contras: verificado empiricamente que esse arquivo contém somente o evento `session_start`, sem tokens, modelo ou duração — não atende ao objetivo.
4. **Arquivo único cumulativo (`ai-usage-metrics.json`) em vez de um por branch** — Prós: menos arquivos. Contras: alto risco de conflito de merge entre desenvolvedores trabalhando em branches simultâneas. Rejeitada.

## Consequências

- (+) Visibilidade de custo (tokens/créditos) e tempo por tarefa, modelo e agente, sem depender de infraestrutura nova
- (+) Dado versionado com o código: rastreável por commit, branch e PR
- (+) Fail-open e opt-in — nenhum hook pode travar a sessão do desenvolvedor nem é habilitado sem consentimento
- (+) Pseudonimização desde o desenho — reduz superfície de exposição de PII (GR-SEC-03)
- (-) Métrica de uso individual versionada no repositório é sensível do ponto de vista de relações de trabalho — requer comunicação transparente ao time e, recomenda-se, validação de Compliance/RH antes do rollout amplo
- (-) Dependência de um formato de transcript não documentado como API estável — pode quebrar em atualizações do VS Code; mitigado por versionamento de schema e degradação graciosa
- (-) Cobertura parcial no Copilot CLI (sem o transcript de tokens do VS Code) — documentado como limitação conhecida
- (-) Adiciona uma segunda automação ao fluxo de commit — mitigado pelo dispatcher, mantendo o DoD Gate como está

## Conformidade

- **GR-SEC-01** (nenhum secret no código): scripts de hook não persistem nem logam variáveis de ambiente sensíveis
- **GR-SEC-03** (nenhum PII/PCI em logs): nenhum e-mail em claro, nenhum prompt, nenhuma resposta, nenhum caminho de arquivo de negócio é persistido no JSON versionado
- **GR-OPS-07** (logging estruturado): eventos internos do coletor seguem o padrão `event.category`/`event.action` em `collector.log`
- Desvio a registrar: uso de dado de produtividade individual — recomenda-se parecer de Compliance/RH antes do rollout para múltiplos times, fora do escopo técnico desta ADR

## Evolução

- **2026-08-20 — Atribuição de branch por turno**: identificado que `aggregate.sh` casava sessões com a branch atual usando **apenas** a branch capturada no evento `SessionStart`. Ao trocar de branch (`git checkout`/`checkout -b`) no meio de uma sessão já em andamento, nenhum evento/turno casava com a branch de destino, resultando em `.1flow/metrics/<branch-slug>.json` **integralmente vazio** sendo criado e commitado. Corrigido carimbando a branch git vigente em cada turno individual (`extract-usage.sh`) e no evento `Stop`/`SubagentStop`, e ampliando o matching de sessão em `aggregate.sh`/`aggregate.jq` para considerar qualquer branch observada na sessão (com fallback para a branch do `SessionStart` em turnos gravados antes desta correção). Adicionada também uma guarda que impede `aggregate.sh` de criar ou sobrescrever um arquivo de métricas com uma agregação integralmente vazia ou que regrida um arquivo já commitado com dados para zero. Ver `../README.md` seção "Limitações conhecidas".

## Referência

- Task: telemetria de uso de IA no 1Flow Framework (branch `feature/LBCO-984`)
- Revisão: `@fiserv-architect` e `@fiserv-security` (obrigatórios pela classificação de risco 🟠 Alto)
