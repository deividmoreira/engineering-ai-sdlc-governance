# Plano: Rastreabilidade da versão do framework nos artefatos SDLC

> Padroniza a gravação e a correlação da versão do `onefiserv-ai-flow` (ex.: `2.0.16` / `v2.0.16`) nos quatro pontos de evidência do fluxo SDLC: arquivo de plano (`.md`), marcador semântico no chat (`[1flow-usage]`), relatório JSON do DoD (`docs/reports/dod/*.json`) e métricas de telemetria (`.1flow/metrics/*.json`). Para funcionar sem terminal em qualquer sistema operacional e tanto em repositórios consumidores quanto no próprio repositório do framework, introduz o artefato canônico `.github/1flow-version` sincronizado a `app/package.json` e uma cascata determinística de resolução fail-open. Todas as adições em JSON e no marcador são retrocompatíveis e preservam os `schemaVersion` vigentes.

**Branch**: `feature/LBCO-1452` | **Data**: 2026-11-25 | **Framework**: `v2.0.16` | **Requisito/Spec**: Solicitação direta do usuário nesta conversa (sem issue Jira dedicada)
**Classificação de Risco**: 🟡 Médio
**ADR necessário**: Sim — `docs/adr/0015-rastreabilidade-versao-framework-artefatos.md`
**Task Context**: Nenhum (a issue `LBCO-1452` da branch atual refere-se a escopo anterior já concluído; confirmado com o usuário seguir sem vínculo a ela)
**Arquivo do plano**: `docs/plans/feature__LBCO-1452_rastreabilidade-versao-framework-artefatos-sdlc-plan_v1.md` (repo onefiserv-flow-framework)

---

## Contexto Técnico

| Aspecto | Situação / decisão | Evidência ou pendência |
|---------|-------------------|-----------------------|
| Linguagem e versão | Node.js `>=20` + TypeScript `5.8.3` (CLI `app/`), Bash 3.2+/Git Bash + `jq` + Python 3 (hooks de telemetria), Markdown/JSON (agentes, skills, instructions e templates) | `app/package.json`, `.github/hooks/usage-telemetry/lib/common.sh` |
| Dependências principais | Zero novas dependências externas; reutiliza `node:fs/promises` no CLI, `jq`/Python na telemetria e ferramentas `read` nativas nos agentes | `app/package.json`, `.github/hooks/lib/platform.sh` |
| Persistência | Arquivos versionados no Git: `.github/1flow-version` (novo), `docs/plans/*.md`, `docs/reports/dod/*.json`, `.1flow/metrics/*.json`; metadado local/instalado `.github/.onefiserv-ai-flow-install.json` e cache local `~/.1flow/telemetry/scan-cache/` | `app/src/receipt/installReceipt.ts`, `.github/hooks/usage-telemetry/aggregate.sh` |
| Testes e ferramentas | Vitest `4.1.5` (`cd app && npm test`, `npm run build`), suítes shell `test-aggregate.sh`, `test-install.sh`, `lib/test-platform.sh` e `scripts/validate-skills.sh` | `app/vitest.config.ts`, `.github/hooks/usage-telemetry/test-aggregate.sh` |
| Plataforma e tipo de projeto | CLI npm (`onefiserv-ai-flow` / `1flow-sdlc`) + assets `.github/` multi-plataforma (macOS, Linux e Windows/Git Bash/PowerShell) | `Makefile`, `app/scripts/prepare-package-assets.js`, `docs/adr/0012-suporte-windows-hooks.md` |
| Metas de performance | Resolução da versão em O(1) por leitura direta de arquivo local (≤ 2 leituras curtas, zero chamadas de rede e zero `find`), mantendo latência desprezível no `pre-commit` (< 10 ms adicionais) | `.github/hooks/usage-telemetry/aggregate.sh` |
| Restrições | Fail-open absoluto nos hooks e agentes; UTF-8 sem BOM e LF em todos os JSONs e arquivos gerados (ADR-0011); funcionar sem ferramenta de terminal (`execute`) habilitada (ADR-0013); manter `schemaVersion` `"1.1"` no DoD e `"1.0"` nas métricas | `docs/adr/0011-normalizacao-utf8-sem-bom-e-lf.md`, `docs/adr/0013-resolucao-branch-e-capacidades-de-ambiente.md`, `.github/hooks/usage-telemetry/adr/0011-consolidacao-schema-1-0.md` |
| Escala e escopo | 18 agentes `.github/agents/*.agent.md`, 1 instruction global (`ai-usage-telemetry`), 2 skills de preflight (`environment-preflight`, `framework-update-preflight`), coletor de telemetria (`common.sh`, `aggregate.sh`, `aggregate.jq`, schema/template), template do DoD e empacotamento do CLI (`app/` + `Makefile` + `scripts/sync-to-template.sh`) | `app/manifest/assets-manifest.json` |

## Verificação de Governança

| Gate / padrão aplicável | Evidência antes do design | Resultado após o design | Ação necessária |
|------------------------|---------------------------|-------------------------|-----------------|
| `GR-SEC-01` (sem secrets no código/plano) | Nenhum secret manipulado | Conforme | Nenhuma |
| `GR-SEC-03` (sem PII/PCI em logs/telemetria) | `tel_extract_markers_all` usa allowlist fechada e regex estrita por campo | Conforme — `version` aceita exclusivamente semver (`^v?[0-9]+\.[0-9]+\.[0-9]+(-[A-Za-z0-9._-]+)?$`, máx. 40 chars); texto livre é descartado | Validar com cenário de privacidade/rejeição em `test-aggregate.sh` (Fase 3) |
| `GR-OPS-07` (logging estruturado) | `tel_log_degraded` / `tel_log_timing` já seguem `event.category=telemetry` | Conforme | Manter formato estruturado em logs degradados se aplicável |
| `GR-OPS-01` (OpenAPI) | Sem endpoints HTTP | N/A — este repositório é CLI/framework local, sem API REST | — |
| `GR-OPS-03` (resiliência em integrações externas) | Resolução de versão é 100% via disco local, sem chamada de rede | N/A — nenhuma integração externa adicionada ou alterada | — |
| `ADR-0003` (Context Budget) | `ai-usage-telemetry.instructions.md` tem `applyTo: "**"` (carregado em 100% dos turnos) | Conforme — adicionar apenas 1 linha na tabela da allowlist em `ai-usage-telemetry.instructions.md` e delegar o passo a passo da cascata para `environment-preflight/SKILL.md` | Fase 2 e Fase 4 |
| `ADR-0011` (UTF-8 sem BOM e LF) | JSONs de DoD e telemetria exigem UTF-8 sem BOM + LF | Conforme — `.github/1flow-version` e template DoD gravados em UTF-8 LF; `tel_framework_version` sanitiza BOM/CR na leitura | Fase 1 e Fase 3 |
| `ADR-0013` (Resolução sem terminal e delegação pai→subagente) | Agentes como `fiserv-ask` ou sessões Windows podem não ter `execute` | Conforme — versão resolvida por leitura de arquivo (`.github/.onefiserv-ai-flow-install.json` → `.github/1flow-version` → `app/package.json`) e repassada via `Framework-Version:` aos subagentes | Fase 2 e Fase 4 |

## Arquitetura da Solução

**Mudança arquitetural**: Sim — introduz uma fonte canônica distribuída da versão do framework dentro de `.github/` (`.github/1flow-version`) e altera contratos transversais de rastreabilidade entre CLI/empacotamento, protocolos de agentes, template do DoD e pipeline de agregação da telemetria.

**Arquitetura atual**:
- Existem duas versões desconectadas no repositório: `app/package.json` (`"2.0.16"`, versão real do pacote `onefiserv-ai-flow`) e `VERSION` na raiz (`"0.6.0"`, legada e não consumida pelo CLI).
- Em repositórios consumidores, `1flow-sdlc init` grava `.github/.onefiserv-ai-flow-install.json` com `cliVersion` (`app/src/receipt/installReceipt.ts`), mas esse recibo não existe no próprio `onefiserv-flow-framework` (dogfooding), nem em `engineering-service-template` (`scripts/sync-to-template.sh`), nem quando não foi commitado no repositório consumidor.
- Os planos em `docs/plans/*.md` não registram a versão do framework nem assinatura de geração.
- O marcador `[1flow-usage]` (`lib/common.sh` + `ai-usage-telemetry.instructions.md`) não possui rótulo para versão do framework; tokens desconhecidos são descartados silenciosamente.
- O JSON do DoD (`.github/templates/dod/fiserv-dod-report.template.json`, `schemaVersion: "1.1"`) possui apenas `"agentVersion": "fiserv-dod@v1"` e `"rulesVersion": "dod-rules@v1"` estáticos.
- O JSON de métricas (`.1flow/metrics/*.json`, `schemaVersion: "1.0"`) possui apenas `"collectorVersion": "usage-telemetry@v11"`, sem registrar a versão do pacote `onefiserv-ai-flow` no topo, nos blocos ou nas execuções.

**Arquitetura proposta**:
- **Fonte única de verdade e distribuição**: `app/package.json` (`version`) permanece como autoridade de release. Um script `app/scripts/sync-framework-version.js` mantém `.github/1flow-version` (e `VERSION` na raiz) sincronizados no bump de versão (`npm version` / `make patch`), enquanto `app/scripts/prepare-package-assets.js` carimba `app/.github/1flow-version` diretamente com `app/package.json#version` durante `npm pack` — garantindo que builds locais `make install-dev` propaguem automaticamente o sufixo `-dev` (ex.: `2.0.16-dev`) sem sujar o working tree. `1flow-version` entra em `app/package.json#files`, `app/manifest/assets-manifest.json` (incluído em todos os presets) e `scripts/sync-to-template.sh`.
- **Cascata única de resolução (`frameworkVersion`, sem prefixo `v`)** usada tanto pelos agentes (via leitura de arquivo, sem terminal) quanto por `tel_framework_version()` em `lib/common.sh`:
  1. `.github/.onefiserv-ai-flow-install.json` → campo `cliVersion` (prioritário no consumidor porque reflete a instalação exata executada no repositório, incluindo `-dev`);
  2. `.github/1flow-version` → conteúdo trimmed (cobre dogfooding no `onefiserv-flow-framework`, `sync-to-template.sh` e repositórios onde o recibo oculto não foi versionado);
  3. `app/package.json` → campo `version` quando `name == "onefiserv-ai-flow"` (rede de segurança adicional no repo do framework);
  4. Fallback fail-open: ausente/`null`/`"unknown"` conforme o consumidor — nunca inventar versão.
- **Propagação nos 4 artefatos**:
  1. **Plano (`.md`)**: cabeçalho com `**Framework**: \`v{frameworkVersion}\`` e rodapé final `_ai generated by fiserv-plan v{frameworkVersion}_` (um único prefixo `v` na exibição humana).
  2. **Chat (`[1flow-usage]`)**: novo rótulo opcional `version=<frameworkVersion>` na allowlist oficial (ex.: `version=2.0.16`, aceitando `v` opcional na entrada e normalizando para semver puro `2.0.16` na extração Python). Agentes pai repassam `Framework-Version: <frameworkVersion>` junto com `Branch:` aos subagentes.
  3. **JSON do DoD (`docs/reports/dod/<branch_slug>.json`)**: novo campo de topo `"frameworkVersion": "2.0.16"` (mantendo `schemaVersion: "1.1"`, `agentVersion: "fiserv-dod@v1"` e `rulesVersion: "dod-rules@v1"` intactos) + linha `**Framework**: v<frameworkVersion>` no relatório visual Markdown.
  4. **JSON de Métricas (`.1flow/metrics/<branch_slug>.json`)**: bump de `.github/hooks/usage-telemetry/VERSION` para `usage-telemetry@v12` (invalidando `scan-cache` antigo) e adição aditiva (mantendo `schemaVersion: "1.0"`) de `"frameworkVersion"` em três níveis complementares:
     - **Topo** (`.frameworkVersion`): versão atual instalada no repositório no momento do commit;
     - **Bloco** (`.blocks[].frameworkVersion`): versão instalada no momento em que aquele bloco incremental foi gerado (preservada imutavelmente em blocos anteriores caso o framework seja atualizado no meio da branch);
     - **Execução** (`.executions[].frameworkVersion` e `.blocks[].executions[].frameworkVersion`): versão auto-declarada pelo agente no marcador `[1flow-usage]` (`version=...`) correlacionado àquele turno/subagente (`null` quando turno nativo ou marcador legado sem `version=`).

| Componente / módulo | Responsabilidade | Alteração planejada | Interfaces / dependências |
|---------------------|------------------|---------------------|---------------------------|
| `.github/1flow-version` + `VERSION` + `app/scripts/sync-framework-version.js` | Materializar versão canônica do pacote em `.github/` e manter sincronismo no release/pack | novo / alterado | `app/package.json`, `app/scripts/prepare-package-assets.js`, `Makefile`, `scripts/sync-to-template.sh` |
| `app/manifest/assets-manifest.json` + `app/src/presets/resolveSelection.ts` (ou dependências/grupos) | Garantir que todo `1flow-sdlc init` (qualquer preset) copie `.github/1flow-version` | alterado | `app/tests/manifestIntegrity.test.ts`, `app/tests/cliCommandsIntegration.test.ts` |
| `.github/skills/environment-preflight/SKILL.md` | Protocolo único de resolução de `frameworkVersion` sem terminal e contrato `Framework-Version:` pai→subagente | alterado | Referenciado por `.github/agents/*.agent.md` |
| `.github/instructions/ai-usage-telemetry.instructions.md` | Allowlist oficial do marcador `[1flow-usage]` com rótulo `version` | alterado | Consumido por todos os agentes `fiserv-*` |
| `.github/hooks/usage-telemetry/{VERSION,lib/common.sh,aggregate.sh,aggregate.jq,schema/*,README.md}` | Extrair `version=` do marcador, resolver `tel_framework_version` e gravar `frameworkVersion` no topo, `blocks[]` e `executions[]` | alterado | `.1flow/metrics/<branch-slug>.json` (schema `1.0` mantido) |
| `.github/agents/fiserv-plan.agent.md` + `.github/skills/plsql-plan-standards/SKILL.md` | Incluir `**Framework**: \`v{ver}\`` no cabeçalho e `_ai generated by fiserv-plan v{ver}_` no rodapé do plano `.md` | alterado | `docs/plans/<branchSlug>_<nome>-plan_v<N>.md` |
| `.github/agents/fiserv-dod.agent.md` + `.github/templates/dod/fiserv-dod-report.template.json` + `templates/dod/README.md` | Incluir `"frameworkVersion"` no contrato JSON do DoD e no relatório visual | alterado | `docs/reports/dod/<branch_slug>.json` (schema `1.1` mantido) |
| Demais `.github/agents/*.agent.md` + `ci-hooks/telemetry-evidence-check.sh` | Emitir `version=` no `[1flow-usage]`, repassar `Framework-Version:` a subagentes e exibir versão no check informativo de CI | alterado | Todos os 18 agentes `fiserv-*` |

**Fluxos e contratos**:
- Formato humano (Markdown — planos e relatório visual DoD): prefixado com `v` (`v2.0.16`, `v2.0.16-dev`), assinatura literal no rodapé do plano `_ai generated by fiserv-plan v2.0.16_`.
- Formato estruturado (marcador `[1flow-usage]` e JSONs de DoD/métricas): semver canônico **sem** prefixo `v` (`"2.0.16"`, `"2.0.16-dev"`). O parser Python de `[1flow-usage]` aceita `version=2.0.16` ou `version=v2.0.16` (tolerância na entrada, Postel's Law) e normaliza removendo `v` inicial antes de persistir no ledger/métricas.

**Aspectos transversais**:
- **Segurança e privacidade (`GR-SEC-01`, `GR-SEC-03`)**: `version` no marcador é validado por regex estrita `^v?([0-9]+\.[0-9]+\.[0-9]+(?:-[A-Za-z0-9._-]+)?)$` com limite de 40 caracteres — impossível vazar código, path ou PII por esse campo.
- **Portabilidade e encoding (`ADR-0011`, `ADR-0012`)**: leituras em bash usam `onef_sanitize_string` para remover `\r`/BOM; gravações JSON continuam passando por `tel_atomic_write` e pelo normalizador `15-normalize-1flow-json.sh`.
- **Fail-open**: ausência de versão nos arquivos locais não falha o coletor (`frameworkVersion: null`), não invalida o marcador (`version` é opcional na allowlist; apenas `agent` e `outcome` são obrigatórios) e não bloqueia nenhum agente.

**Compatibilidade e transição**:
- **Backend / consumidores de `.1flow/metrics/*.json`**: `schemaVersion` permanece `"1.0"` e `1flow-usage-metrics.schema.json` já define `"additionalProperties": true`. Blocos já commitados em arquivos existentes não possuem `frameworkVersion` (ou ficam sem a chave) e não sofrem migração destrutiva; apenas novos blocos e o topo passam a carregar `frameworkVersion`.
- **Backend / consumidores de `docs/reports/dod/*.json`**: `schemaVersion` permanece `"1.1"`; `agentVersion` (`"fiserv-dod@v1"`) e `rulesVersion` (`"dod-rules@v1"`) permanecem inalterados; `"frameworkVersion"` entra como campo adicional no topo.
- **Cache local de varredura (`~/.1flow/telemetry/scan-cache/`)**: o bump de `usage-telemetry@v11` → `usage-telemetry@v12` altera `tel_scan_signature`, invalidando automaticamente caches locais antigos na primeira execução pós-atualização.
- **Rollback**: reverter o commit restaura os templates e scripts; artefatos JSON já gerados com `"frameworkVersion"` continuam válidos nos validadores anteriores graças a `additionalProperties: true`.

**Decisões e alternativas**:
- **Escolhida**: `.github/1flow-version` sincronizado a `app/package.json` + cascata `.onefiserv-ai-flow-install.json` → `.github/1flow-version` → `app/package.json`, campos aditivos `"frameworkVersion"` nos JSONs e `version=` no `[1flow-usage]`, documentados na `ADR-0015`.
- **Alternativa 1 rejeitada — ler versão via `1flow-sdlc --help` no terminal**: falha em agentes sem `execute` (`fiserv-ask`), falha em sessões Windows com terminal desabilitado (ADR-0013) e mediria a versão do CLI *global* da máquina do dev, que pode divergir da versão dos assets `.github/` efetivamente instalados no repositório.
- **Alternativa 2 rejeitada — depender apenas de `.github/.onefiserv-ai-flow-install.json`**: arquivo começa com ponto, não existe no próprio `onefiserv-flow-framework` nem em templates sincronizados via `rsync`, deixando lacunas onde a versão cairia em `unknown`.
- **Alternativa 3 rejeitada — incrementar `schemaVersion` de métricas (`1.0` → `1.1`)**: a ADR-0011 da telemetria trava `aggregate.jq` para rejeitar qualquer `schemaVersion != "1.0"` e exigir apagar artefatos históricos; como o campo é 100% aditivo, manter `"1.0"` evita quebra no coletor e no `CodingTelemetryValidator` do backend.

### Diagrama de Arquitetura

```mermaid
flowchart LR
    pkg["app/package.json<br/>version: 2.0.16"] -->|"sync-framework-version.js<br/>& prepare-package-assets.js"| verFile[".github/1flow-version"]
    pkg -->|"1flow-sdlc init"| receipt[".github/.onefiserv-ai-flow-install.json<br/>cliVersion"]

    subgraph repo["Repositório (Consumidor ou Framework)"]
        receipt --> cascade["Cascata de Resolução (O(1), sem terminal)<br/>1. install receipt (cliVersion)<br/>2. .github/1flow-version<br/>3. app/package.json"]
        verFile --> cascade
    end

    cascade -->|"fiserv-plan"| planMd["docs/plans/*-plan_vN.md<br/>Cabeçalho: v2.0.16<br/>Rodapé: ai generated by fiserv-plan v2.0.16"]
    cascade -->|"Todos os agentes fiserv-*"| marker["Chat [1flow-usage]<br/>agent=... version=2.0.16 outcome=..."]
    cascade -->|"fiserv-dod"| dodJson["docs/reports/dod/<slug>.json<br/>frameworkVersion: '2.0.16'"]
    cascade -->|"pre-commit: aggregate.sh"| metricsJson[".1flow/metrics/<slug>.json<br/>topo + blocks[].frameworkVersion"]
    marker -->|"tel_extract_markers_all<br/>join por requestId"| metricsExec["executions[].frameworkVersion"]
    metricsExec --> metricsJson
```

**Delta arquitetural**:
- **Adicionados**: `.github/1flow-version`, `app/scripts/sync-framework-version.js`, função `tel_framework_version()` em `lib/common.sh`, rótulo `version=` no parser/allowlist do `[1flow-usage]`, campo `frameworkVersion` nos JSONs de DoD e métricas, assinatura `ai generated by fiserv-plan v<versão>` nos planos `.md`, e `docs/adr/0015-rastreabilidade-versao-framework-artefatos.md`.
- **Alterados**: `prepare-package-assets.js`, `assets-manifest.json`, `sync-to-template.sh`, `environment-preflight/SKILL.md`, `ai-usage-telemetry.instructions.md`, `fiserv-plan.agent.md`, `fiserv-dod.agent.md`, demais `.agent.md`, `aggregate.sh`/`aggregate.jq` e `VERSION` (`0.6.0` → `2.0.16` na raiz; `usage-telemetry@v11` → `v12` no coletor).
- **Preservados**: `schemaVersion: "1.0"` das métricas, `schemaVersion: "1.1"` do DoD, `agentVersion`/`rulesVersion`, ledger `claims.jq` e semântica fail-open de todos os hooks.

## Estrutura do Projeto

```text
onefiserv-flow-framework/
├── VERSION                                                      # alterado — sincronizado com app/package.json (2.0.16)
├── Makefile                                                     # alterado — preserva/sincroniza .github/1flow-version no patch
├── scripts/
│   └── sync-to-template.sh                                      # alterado — sincroniza .github/1flow-version ao template repo
├── ci-hooks/
│   ├── telemetry-evidence-check.sh                              # alterado — exibe frameworkVersion no log informativo
│   └── tests/                                                   # alterado — cobre exibição de frameworkVersion
├── templates/
│   └── dod/
│       └── README.md                                            # alterado — inclui **Framework** no template visual do DoD
├── docs/
│   ├── adr/
│   │   └── 0015-rastreabilidade-versao-framework-artefatos.md   # novo — ADR da decisão transversal de versionamento
│   └── plans/
│       └── feature__LBCO-1452_rastreabilidade-versao-framework-artefatos-sdlc-plan_v1.md # novo — este plano
├── app/
│   ├── package.json                                             # alterado — files inclui .github/1flow-version + script version
│   ├── manifest/
│   │   └── assets-manifest.json                                 # alterado — distribui 1flow-version em todos os presets
│   ├── scripts/
│   │   ├── sync-framework-version.js                            # novo — sincroniza .github/1flow-version e VERSION com package.json
│   │   └── prepare-package-assets.js                            # alterado — grava app/.github/1flow-version com a versão empacotada (-dev incluso)
│   ├── src/
│   │   └── presets/
│   │       └── resolveSelection.ts                              # alterado (se necessário) — garante inclusão automática de 1flow-version
│   └── tests/
│       ├── versionSync.test.ts                                  # novo — gate garantindo .github/1flow-version == VERSION == app/package.json
│       ├── manifestIntegrity.test.ts                            # alterado — valida presença de 1flow-version nos presets
│       └── cliCommandsIntegration.test.ts                       # alterado — valida cópia de .github/1flow-version no init
└── .github/
    ├── 1flow-version                                            # novo — versão canônica distribuída (2.0.16)
    ├── instructions/
    │   └── ai-usage-telemetry.instructions.md                   # alterado — adiciona rótulo opcional version na allowlist
    ├── skills/
    │   ├── environment-preflight/SKILL.md                       # alterado — seção F (resolução de frameworkVersion + delegação)
    │   ├── framework-update-preflight/SKILL.md                  # alterado — alinha nota de allowlist com rótulo version
    │   ├── ai-usage-analysis/SKILL.md                           # alterado — documenta leitura de frameworkVersion nas análises
    │   └── plsql-plan-standards/SKILL.md                        # alterado — alinha metadado/rodapé de versão no complemento PL/SQL
    ├── templates/
    │   └── dod/
    │       └── fiserv-dod-report.template.json                  # alterado — adiciona "frameworkVersion" no topo
    ├── agents/
    │   ├── fiserv-plan.agent.md                                 # alterado — cabeçalho **Framework** + rodapé ai generated by fiserv-plan v<ver>
    │   ├── fiserv-dod.agent.md                                  # alterado — grava frameworkVersion no JSON e no relatório visual
    │   └── fiserv-*.agent.md (demais 16 agentes)                # alterado — emitem version=<ver> no [1flow-usage] e repassam em subagentes
    └── hooks/
        └── usage-telemetry/
            ├── VERSION                                          # alterado — usage-telemetry@v11 -> usage-telemetry@v12
            ├── lib/common.sh                                    # alterado — tel_framework_version() + version= em tel_extract_markers_all
            ├── aggregate.sh                                     # alterado — resolve FRAMEWORK_VERSION e passa a aggregate.jq
            ├── aggregate.jq                                     # alterado — grava frameworkVersion no topo, blocks[] e executions[]
            ├── schema/
            │   ├── 1flow-usage-metrics.schema.json              # alterado — declara frameworkVersion no topo, block e executions
            │   └── 1flow-usage-metrics.template.json            # alterado — inclui frameworkVersion e collectorVersion v12
            ├── README.md                                        # alterado — documenta campo version= e frameworkVersion
            └── test-aggregate.sh                                # alterado — novos cenários cobrindo version=, topo/bloco/execução e rejeição de valor inválido
```

**Decisão de estrutura**: mantém a arquitetura autocontida de `.github/hooks/usage-telemetry/` (nenhuma dependência externa fora do repo alvo), reutiliza `environment-preflight` como ponto único de protocolo de ambiente para não inflar instruções globais (`applyTo: "**"`), e coloca `.github/1flow-version` na raiz de `.github/` com teste de sincronismo em `app/tests/versionSync.test.ts` para impedir deriva em futuros bumps `make patch`.

**Artefatos do plano**: plano persistido em `/memories/session/plan.md` (sessão) e em `docs/plans/feature__LBCO-1452_rastreabilidade-versao-framework-artefatos-sdlc-plan_v1.md` (repo `onefiserv-flow-framework`); `docs/adr/0015-rastreabilidade-versao-framework-artefatos.md` criado na Fase 5.

## Controle de Complexidade

| Complexidade / desvio | Por que é necessário | Alternativa mais simples rejeitada e motivo | ADR / aprovação necessária |
|----------------------|----------------------|--------------------------------------------|----------------------------|
| Abertura controlada da allowlist de `[1flow-usage]` com rótulo `version` | Requisito explícito do usuário para correlacionar mensagens de chat à versão exata dos agentes em execução, inclusive quando o framework é atualizado entre turnos/commits de uma mesma branch | Gravar `frameworkVersion` apenas no `aggregate.sh` (sem marcador no chat) não mostra a versão no chat e perde a granularidade turno-a-turno se o dev atualizar o framework antes de commitar | Documentar em `docs/adr/0015-rastreabilidade-versao-framework-artefatos.md` |
| Arquivo `.github/1flow-version` além de `.github/.onefiserv-ai-flow-install.json` | Necessário para que o próprio `onefiserv-flow-framework`, o `engineering-service-template` e repositórios onde o dotfile de recibo não foi commitado resolvam a versão sem terminal | Ler apenas `.onefiserv-ai-flow-install.json` falharia (`unknown`) no dogfooding do framework e no template repo | Documentar na mesma `ADR-0015` |

## Fases de Implementação

### Fase 1 — Fonte Canônica da Versão e Distribuição no CLI (`app/` + `.github/1flow-version`)

**Objetivo e critérios de aceite atendidos**: disponibilizar a versão exata do `onefiserv-ai-flow` em `.github/1flow-version` (inclusive sufixo `-dev` em `make install-dev`), sincronizada automaticamente com `app/package.json` e copiada em todo `1flow-sdlc init` e `sync-to-template.sh`.
**Pré-requisitos**: nenhum.

1. Criar `.github/1flow-version` contendo `2.0.16` (UTF-8 sem BOM, LF) e atualizar `VERSION` na raiz de `0.6.0` para `2.0.16`, eliminando a divergência legada.
2. Criar `app/scripts/sync-framework-version.js` que lê `app/package.json#version` e grava `.github/1flow-version` e `VERSION` na raiz com `\n` (LF), registrando hook `"version": "node scripts/sync-framework-version.js && git add ../.github/1flow-version ../VERSION"` em `app/package.json` para que `make patch` (`npm version patch`) mantenha os três arquivos sincronizados no mesmo commit de release (*depende do passo 1*).
3. Atualizar `app/scripts/prepare-package-assets.js` para, logo após copiar `.github/` para `app/.github/`, sobrescrever `app/.github/1flow-version` com o valor atual de `app/package.json#version` — garantindo que `make build-local` / `make install-dev` embutam `2.0.16-dev` no tarball sem sujar `.github/1flow-version` do repositório (*paralelo com passo 2*).
4. Atualizar `app/package.json` (`"files"` adicionando `".github/1flow-version"`), `app/manifest/assets-manifest.json` e `app/src/presets/resolveSelection.ts` (ou grupo/dependência base) para que qualquer execução de `1flow-sdlc init` (preset `all` ou seletivo) inclua `1flow-version` nos assets copiados para `.github/1flow-version`, além de atualizar `scripts/sync-to-template.sh` para copiar `./.github/1flow-version` (*depende do passo 1*).
5. Criar `app/tests/versionSync.test.ts` verificando igualdade estrita entre `app/package.json#version`, `.github/1flow-version` e `VERSION` (e ausência de BOM/CRLF), e estender `app/tests/manifestIntegrity.test.ts` e `app/tests/cliCommandsIntegration.test.ts` para comprovar que `init` copia `.github/1flow-version` em qualquer preset (*depende dos passos 2, 3 e 4*).

**Arquivos a modificar**
- `.github/1flow-version` — criar com versão atual `2.0.16`
- `VERSION` — atualizar para `2.0.16`
- `app/scripts/sync-framework-version.js` — criar script de sincronização para `npm version`
- `app/scripts/prepare-package-assets.js` — carimbar `app/.github/1flow-version` a partir de `app/package.json`
- `app/package.json` — adicionar `".github/1flow-version"` em `files` e script `"version"`
- `app/manifest/assets-manifest.json` — registrar `1flow-version`
- `app/src/presets/resolveSelection.ts` — garantir resolução de `1flow-version` em todos os presets
- `scripts/sync-to-template.sh` — sincronizar `.github/1flow-version`
- `app/tests/versionSync.test.ts` — novo teste de sincronia de versão e encoding
- `app/tests/manifestIntegrity.test.ts` — validar presença de `1flow-version`
- `app/tests/cliCommandsIntegration.test.ts` — validar cópia de `.github/1flow-version` no `init`

**Verificação**
- `cd app && npm run build && npm test` — 100% dos testes Vitest passando, incluindo `versionSync.test.ts`, `manifestIntegrity.test.ts`, `cliDistGate.test.ts` e `cliCommandsIntegration.test.ts`.

---

### Fase 2 — Protocolo de Resolução sem Terminal e Instrução do Marcador `[1flow-usage]`

**Objetivo e critérios de aceite atendidos**: definir o protocolo único para qualquer agente resolver `frameworkVersion` sem terminal, repassá-lo a subagentes e emitir `version=<semver>` no marcador `[1flow-usage]`.
**Pré-requisitos**: Fase 1 concluída (conceito e caminhos de `.github/1flow-version` e `.onefiserv-ai-flow-install.json` estabelecidos; pode iniciar em paralelo após passo 1 da Fase 1).

1. Atualizar `.github/skills/environment-preflight/SKILL.md`:
   - Adicionar seção **F. Resolução da versão do framework (`frameworkVersion`)** descrevendo a cascata sem terminal: (1) `.github/.onefiserv-ai-flow-install.json` → `cliVersion`; (2) `.github/1flow-version`; (3) `app/package.json` (`version` se `name == "onefiserv-ai-flow"`); (4) omitir no marcador / usar `"unknown"` em artefatos se nenhum existir (nunca inventar).
   - Atualizar seções **B** e **C** (contrato pai → subagente) para incluir a linha opcional `Framework-Version: <frameworkVersion>` logo abaixo de `Branch: <branch-original>`, evitando releitura de disco em cada subagente.
2. Atualizar `.github/instructions/ai-usage-telemetry.instructions.md`:
   - Na tabela **Campos permitidos (allowlist)**, incluir o rótulo opcional `version` → campo canônico `frameworkVersion`, tipo semver (`^v?[0-9]+\.[0-9]+\.[0-9]+(-[A-Za-z0-9._-]+)?$`, emitido preferencialmente sem `v`, ex.: `version=2.0.16`), referenciando `.github/skills/environment-preflight/SKILL.md` (seção F) para resolução.
   - Atualizar o exemplo canônico do marcador para exibir `version=2.0.16`.
3. Atualizar `.github/skills/framework-update-preflight/SKILL.md` (seção Telemetria) e `.github/skills/ai-usage-analysis/SKILL.md` para refletir o campo oficial `version` / `frameworkVersion` nas análises de métricas (*paralelo com passo 2*).

**Arquivos a modificar**
- `.github/skills/environment-preflight/SKILL.md` — adicionar seção F e linha `Framework-Version:` nas seções B/C
- `.github/instructions/ai-usage-telemetry.instructions.md` — adicionar `version` à tabela da allowlist e exemplo
- `.github/skills/framework-update-preflight/SKILL.md` — ajustar nota da allowlist
- `.github/skills/ai-usage-analysis/SKILL.md` — documentar uso de `frameworkVersion` em relatórios/comparações

**Verificação**
- `bash scripts/validate-skills.sh` e `cd app && npm test -- frontmatter` — skills e instructions com frontmatter e referências íntegras.

---

### Fase 3 — Coletor e JSON de Métricas (`.github/hooks/usage-telemetry/` + `ci-hooks/`)

**Objetivo e critérios de aceite atendidos**: extrair `version=` do `[1flow-usage]` no chat e persistir `frameworkVersion` no topo, em `blocks[]` e em `executions[]` de `.1flow/metrics/<branch-slug>.json` mantendo `schemaVersion: "1.0"`.
**Pré-requisitos**: Fase 1 concluída.

1. Atualizar `.github/hooks/usage-telemetry/VERSION` de `usage-telemetry@v11` para `usage-telemetry@v12` (garantindo invalidação automática de `~/.1flow/telemetry/scan-cache/*.sig`).
2. Em `.github/hooks/usage-telemetry/lib/common.sh`:
   - Implementar `tel_framework_version [<repo_root>]` seguindo a cascata `.github/.onefiserv-ai-flow-install.json` (`jq -r '.cliVersion // empty'`) → `.github/1flow-version` → `app/package.json` (somente quando `name == "onefiserv-ai-flow"`), aplicando `onef_sanitize_string` (remoção de BOM/CR), removendo prefixo `v` eventual e validando contra `^[0-9]+\.[0-9]+\.[0-9]+(-[A-Za-z0-9._-]+)?$` (até 40 chars); se inválido ou ausente, retorna string vazia (fail-open).
   - Em `tel_extract_markers_all` (bloco Python inline), adicionar `VERSION_RE = re.compile(r'^v?([0-9]+\.[0-9]+\.[0-9]+(?:-[A-Za-z0-9._-]+)?)$')` (com `len <= 40`) em `sanitize(raw)`: quando `version` casar, gravar `result['frameworkVersion'] = match.group(1)`; quando inválido, ignorar apenas o campo `version` mantendo o marcador válido (*depende do passo 1*).
3. Em `.github/hooks/usage-telemetry/aggregate.sh` e `.github/hooks/usage-telemetry/aggregate.jq`:
   - Em `aggregate.sh`, resolver `FRAMEWORK_VERSION="$(tel_framework_version "$REPO_ROOT")"` e repassar `--arg frameworkVersion "$FRAMEWORK_VERSION"` para `aggregate.jq`.
   - Em `aggregate.jq`:
     - Em `emptyBase` e na seção 13 (documento final), gravar `.frameworkVersion = ($frameworkVersion | if . == "" then null else . end)` logo após `.collectorVersion`.
     - Em `$nextBlock` (novo bloco incremental da seção 9), gravar `frameworkVersion: ($frameworkVersion | if . == "" then null else . end)` (preservando intacto o `frameworkVersion` já congelado em `$committedBlocks`).
     - Em `buildExecutionsForSession`, gravar `frameworkVersion: ($rootMarker.frameworkVersion // null)` no `$rootNode` e `frameworkVersion: ($childMarker.frameworkVersion // null)` nos `$childNodes` (e `null` em `$structuralExecutions`), além de enriquecer marcadores legados do ledger via `$freshMarkersByKey` caso `frameworkVersion` tenha sido reextraído do transcript local (*depende do passo 2*).
4. Atualizar `.github/hooks/usage-telemetry/schema/1flow-usage-metrics.schema.json`, `schema/1flow-usage-metrics.template.json`, `.github/hooks/usage-telemetry/README.md` e `ci-hooks/telemetry-evidence-check.sh` (exibindo `frameworkVersion` nos logs informativos de métricas e DoD) (*paralelo com passo 3*).
5. Adicionar cenários automatizados em `.github/hooks/usage-telemetry/test-aggregate.sh` cobrindo:
   - Extração de `version=2.0.16`, `version=v2.0.16` (normalizado para `"2.0.16"`) e `version=2.0.16-dev` chegando em `executions[].frameworkVersion`;
   - Rejeição segura de `version=` malformado/malicioso (ex.: `version=../../etc/passwd` ou texto livre) sem descartar `agent`/`outcome` do marcador (privacidade/fail-open);
   - Resolução de `tel_framework_version` via recibo `.onefiserv-ai-flow-install.json` (precedência sobre `.github/1flow-version`) e fallback para `.github/1flow-version`;
   - Preservação imutável de `blocks[0].frameworkVersion` (`"2.0.15"`) quando um segundo commit gera `blocks[1].frameworkVersion` (`"2.0.16"`) e atualiza o topo `.frameworkVersion` para `"2.0.16"` (*depende dos passos 2 e 3*).

**Arquivos a modificar**
- `.github/hooks/usage-telemetry/VERSION` — atualizar para `usage-telemetry@v12`
- `.github/hooks/usage-telemetry/lib/common.sh` — `tel_framework_version()` + suporte a `version=` em `tel_extract_markers_all`
- `.github/hooks/usage-telemetry/aggregate.sh` — passar `--arg frameworkVersion`
- `.github/hooks/usage-telemetry/aggregate.jq` — popular `frameworkVersion` no topo, `blocks[]` e `executions[]`
- `.github/hooks/usage-telemetry/schema/1flow-usage-metrics.schema.json` — documentar `frameworkVersion`
- `.github/hooks/usage-telemetry/schema/1flow-usage-metrics.template.json` — incluir `frameworkVersion` e `usage-telemetry@v12`
- `.github/hooks/usage-telemetry/README.md` — documentar `version=` e `frameworkVersion`
- `.github/hooks/usage-telemetry/test-aggregate.sh` — adicionar cenários de teste de ponta a ponta
- `ci-hooks/telemetry-evidence-check.sh` — exibir `frameworkVersion` quando presente

**Verificação**
- `bash .github/hooks/usage-telemetry/test-aggregate.sh` — todos os cenários existentes + novos cenários passando com exit 0.
- `bash .github/hooks/usage-telemetry/test-install.sh` e `bash .github/hooks/lib/test-platform.sh` — 100% passando.

---

### Fase 4 — Plano (`.md`), JSON do DoD e Propagação nos Agentes `fiserv-*`

**Objetivo e critérios de aceite atendidos**: gravar `ai generated by fiserv-plan v<versão>` + metadado no cabeçalho dos planos `.md`, incluir `frameworkVersion` no JSON e relatório visual do DoD, e atualizar os 18 agentes para emitirem `version=` no `[1flow-usage]`.
**Pré-requisitos**: Fase 2 concluída (*paralelo com Fase 3*).

1. Atualizar `.github/agents/fiserv-plan.agent.md` (e `.github/skills/plsql-plan-standards/SKILL.md`):
   - Instruir na Fase 0.5 / Persistência versionada a resolução de `frameworkVersion` via `environment-preflight` (seção F).
   - No **Template do Plano**, incluir `**Framework**: \`v{frameworkVersion}\`` na linha de metadados do cabeçalho e adicionar ao final do template a assinatura obrigatória:
     ```markdown
     ---
     _ai generated by fiserv-plan v{frameworkVersion}_
     ```
     garantindo normalização de um único `v` (ex.: `v2.0.16`; se irresolúvel, `_ai generated by fiserv-plan_`).
   - Atualizar instrução de delegação a subagentes (`fiserv-architect`, `fiserv-security`) para repassar `Framework-Version: <frameworkVersion>` junto a `Branch:`.
2. Atualizar `.github/templates/dod/fiserv-dod-report.template.json`, `.github/agents/fiserv-dod.agent.md` e `templates/dod/README.md`:
   - Em `fiserv-dod-report.template.json`, adicionar `"frameworkVersion": "{{FRAMEWORK_VERSION}}"` no topo (mantendo `"schemaVersion": "1.1"`, `"agentVersion": "fiserv-dod@v1"` e `"rulesVersion": "dod-rules@v1"`).
   - Em `fiserv-dod.agent.md`, documentar a resolução de `frameworkVersion` (sem prefixo `v`, ex.: `"2.0.16"`, ou `"unknown"` em fail-open), listá-lo entre os campos obrigatórios do contrato JSON, incluí-lo como `**Framework**: v[frameworkVersion]` no template visual Markdown (em `fiserv-dod.agent.md` e `templates/dod/README.md`) e repassar `Framework-Version:` nas delegações das Etapas 1–7 (*paralelo com passo 1*).
3. Atualizar a seção `## Telemetria de Uso 1Flow` (e pontos de delegação `Branch:`, quando houver) nos demais 16 arquivos `.github/agents/*.agent.md` (`fiserv-architect`, `fiserv-ask`, `fiserv-cucumber-automate`, `fiserv-cucumber-automator`, `fiserv-cucumber-bdd`, `fiserv-dba`, `fiserv-implementation`, `fiserv-logger`, `fiserv-qa-specification`, `fiserv-qtest`, `fiserv-release`, `fiserv-reviewer`, `fiserv-security`, `fiserv-techdocs`, `fiserv-tester`, `fiserv-zephyr-qtest-migration`) para instruir o preenchimento de `agent`, `version`, `outcome`, `branch` conforme `.github/instructions/ai-usage-telemetry.instructions.md`, sem alterar `model:`, `tools:` ou `handoffs:` (*depende de Fase 2*).

**Arquivos a modificar**
- `.github/agents/fiserv-plan.agent.md` — cabeçalho, rodapé `ai generated by fiserv-plan v<versão>`, delegação e telemetria
- `.github/skills/plsql-plan-standards/SKILL.md` — alinhar metadado/rodapé complementar PL/SQL
- `.github/templates/dod/fiserv-dod-report.template.json` — adicionar `"frameworkVersion"`
- `.github/agents/fiserv-dod.agent.md` — contrato JSON `frameworkVersion`, relatório visual, delegação e telemetria
- `templates/dod/README.md` — adicionar `**Framework**` ao cabeçalho do template visual
- `.github/agents/fiserv-{architect,ask,cucumber-automate,cucumber-automator,cucumber-bdd,dba,implementation,logger,qa-specification,qtest,release,reviewer,security,techdocs,tester,zephyr-qtest-migration}.agent.md` — incluir `version` na instrução de emissão do `[1flow-usage]` (e `Framework-Version:` onde houver delegação a subagentes)

**Verificação**
- `cd app && npm test` — valida frontmatter de todos os agentes/skills (`frontmatterValidation.test.ts`, `scanGithubAssets.test.ts`), integridade de manifesto/dependências (`manifestIntegrity.test.ts`) e ausência de BOM/CRLF (`scanEncoding.test.ts`).

---

### Fase 5 — ADR e Documentação Técnica (`TechDocs`)

**Objetivo e critérios de aceite atendidos**: registrar formalmente a decisão arquitetural (`ADR-0015`) e atualizar a documentação dos agentes/governança para consulta futura.
**Pré-requisitos**: Fases 1 a 4 concluídas.

1. Criar `docs/adr/0015-rastreabilidade-versao-framework-artefatos.md` documentando contexto, cascata de resolução (`.onefiserv-ai-flow-install.json` → `.github/1flow-version` → `app/package.json`), formato nos 4 artefatos (`v<semver>` em Markdown vs `<semver>` em marcador/JSON), retrocompatibilidade de schema e alternativas descartadas.
2. Atualizar `docs/agents/README.md` e `CHANGELOG.md` (seção Unreleased / próxima versão) descrevendo a rastreabilidade de versão nos planos, no `[1flow-usage]`, no JSON do DoD e nas métricas `.1flow/metrics/*.json`.

**Arquivos a modificar**
- `docs/adr/0015-rastreabilidade-versao-framework-artefatos.md` — criar ADR
- `docs/agents/README.md` — documentar `frameworkVersion` e assinatura de versão nos artefatos
- `CHANGELOG.md` — registrar a feature

**Verificação**
- Executar bateria completa: `cd app && npm run build && npm test`, `bash .github/hooks/usage-telemetry/test-aggregate.sh`, `bash .github/hooks/usage-telemetry/test-install.sh`, `bash scripts/validate-skills.sh`.

---

### Fase Final — Validação DoD ⚠️ OBRIGATÓRIA

1. Concluídas todas as fases acima, invocar **obrigatoriamente**:
   ```
   @fiserv-dod Valide o DoD desta tarefa: Rastreabilidade da versão do framework nos artefatos SDLC
   ```
   Ou usar o botão **✅ Validate DoD** no agente `fiserv-plan`.
2. Aguardar decisão **APROVADO ✅** — sem aprovação, a tarefa não está concluída
3. Se **BLOQUEADO ❌**: corrigir os itens apontados e re-invocar `@fiserv-dod`

---

## Rastreabilidade e Estratégia de Testes

| Requisito / critério de aceite | Fase / arquivos | Nível e cenário de teste | Comando / evidência esperada |
|-------------------------------|----------------|-------------------------|-----------------------------|
| CA-01: Versão no arquivo `.md` do plano (`ai generated by fiserv-plan v<ver>` + cabeçalho) | Fase 4 (`.github/agents/fiserv-plan.agent.md`, `plsql-plan-standards/SKILL.md`) | Validação estrutural de frontmatter/template e inspeção do template | `cd app && npm test` |
| CA-02: Versão no chat `[1flow-usage]` (`version=<semver>`) aceita, normalizada e correlacionada ao turno | Fase 2 e Fase 3 (`ai-usage-telemetry.instructions.md`, `lib/common.sh`, `aggregate.jq`, `*.agent.md`) | Testes de integração shell: `version=2.0.16`, `version=v2.0.16`, `version=2.0.16-dev` e rejeição de valor inválido | `bash .github/hooks/usage-telemetry/test-aggregate.sh` |
| CA-03: Versão no JSON do DoD (`docs/reports/dod/*.json` → `"frameworkVersion"`) mantendo `schemaVersion: "1.1"` | Fase 4 (`fiserv-dod-report.template.json`, `fiserv-dod.agent.md`, `templates/dod/README.md`) | Validação de JSON/encoding + integridade de dependências do manifesto | `cd app && npm test` |
| CA-04: Versão no JSON de métricas (`.1flow/metrics/*.json` → topo, `blocks[]` e `executions[]`) mantendo `schemaVersion: "1.0"` e imutabilidade de blocos anteriores | Fase 3 (`aggregate.sh`, `aggregate.jq`, `1flow-usage-metrics.schema.json`) | Teste multi-commit em `test-aggregate.sh` simulando upgrade `2.0.15` → `2.0.16` entre dois blocos | `bash .github/hooks/usage-telemetry/test-aggregate.sh` |
| CA-05: Resolução consistente da versão em consumidor (`init`), `install-dev` (`-dev`), template repo e dogfooding sem depender de terminal | Fase 1 e Fase 2 (`.github/1flow-version`, `sync-framework-version.js`, `prepare-package-assets.js`, `environment-preflight/SKILL.md`) | Testes unitários/integração Vitest (`versionSync.test.ts`, `cliCommandsIntegration.test.ts`, `manifestIntegrity.test.ts`) | `cd app && npm run build && npm test` |

---

## Definition of Done (DoD)

| # | Critério | Aplicável? | Como verificar |
|---|----------|------------|----------------|
| 1 | Cobertura ≥ 90% | ✅ aplicável (`app/` TS + cenários shell) | `cd app && npx vitest run --coverage` (delta ≥ 90%) + `bash .github/hooks/usage-telemetry/test-aggregate.sh` |
| 2 | Segurança | ✅ sempre | `@fiserv-security` — GR-SEC-01..07 (validação estrita de regex em `version=`, sem command injection no bash/jq/Python) |
| 3 | Resiliência | N/A | Sem chamadas HTTP/integrações externas novas (leitura 100% local com fail-open) |
| 4 | OpenAPI | N/A | Sem endpoints REST criados ou alterados |
| 5 | Code Review | ✅ sempre | `@fiserv-reviewer` — zero `[BLOCKING]` |
| 6 | Logging | N/A (ou consultivo em `common.sh`) | Formato `event.category=telemetry` preservado em `collector.log`, sem paths/PII |
| 7 | TechDocs | ✅ sempre | `@fiserv-techdocs` — `docs/adr/0015-rastreabilidade-versao-framework-artefatos.md`, `docs/agents/README.md` e `.github/hooks/usage-telemetry/README.md` atualizados |

> ⚠️ **Gate obrigatório**: ao concluir todas as fases, execute a **Fase Final — Validação DoD** acima ou use o botão **✅ Validate DoD**.
> A tarefa **NÃO está concluída** sem aprovação **APROVADO ✅** do `fiserv-dod`.

---

## TechDocs

**Feature slug**: `framework-version-traceability`
**O que documentar**:
- Cascata de resolução de `frameworkVersion` sem terminal (`.onefiserv-ai-flow-install.json` → `.github/1flow-version` → `app/package.json`)
- Assinatura nos planos Markdown (`**Framework**: v<ver>` e `_ai generated by fiserv-plan v<ver>_`)
- Novo rótulo `version=<semver>` na allowlist do `[1flow-usage]`
- Novo campo `frameworkVersion` em `docs/reports/dod/<branch_slug>.json` e em `.1flow/metrics/<branch-slug>.json` (topo, `blocks[]` e `executions[]`)

**Arquivo principal**: `docs/adr/0015-rastreabilidade-versao-framework-artefatos.md` e `.github/hooks/usage-telemetry/README.md`
**Atualizar também**: `docs/agents/README.md` e `CHANGELOG.md`

> Após a implementação: **📄 Generate TechDocs** (botão acima)

---

## Riscos e Guardrails

| Item | Detalhe |
|------|---------|
| Guardrails aplicáveis | `GR-SEC-01` (sem secrets), `GR-SEC-03` (allowlist rígida sem texto livre no transcript), `GR-OPS-07` (formato de log em `collector.log`), `ADR-0003` (context budget), `ADR-0011` (UTF-8 sem BOM + LF), `ADR-0012` (portabilidade Windows), `ADR-0013` (resolução sem terminal) |
| ADR necessário | Sim — `docs/adr/0015-rastreabilidade-versao-framework-artefatos.md` |
| Escalação | Nenhuma prévia (risco 🟡 Médio); validação padrão por `@fiserv-security` e `@fiserv-reviewer` durante o `@fiserv-dod` |
| SLO impact | Baixo — leitura local de 1 arquivo pequeno no `pre-commit` (< 10 ms), com fail-open total |

---

## Fluxo SDLC desta Tarefa

```text
fiserv-plan (este plano)
  ↓ ▶ Start Implementation
fiserv-implementation (implementação SDLC — Fases 1 a 5)
  ↓ ✅ Validate DoD
fiserv-dod  →  fiserv-tester → fiserv-security → fiserv-reviewer → fiserv-techdocs
  ↓ 🚀 Release Check
fiserv-release
```

---

## Decisões e Escopo

- **Incluído**:
  - Fonte canônica `.github/1flow-version` sincronizada com `app/package.json` (incluindo `-dev` em `make install-dev` e distribuição em todos os presets do CLI);
  - Assinatura `_ai generated by fiserv-plan v<versão>_` no rodapé + `**Framework**: \`v<versão>\`` no cabeçalho dos planos `.md`;
  - Rótulo `version=<semver>` no marcador `[1flow-usage]` emitido pelos 18 agentes `fiserv-*` e extraído por `tel_extract_markers_all`;
  - Campo `"frameworkVersion"` aditivo no JSON do DoD (`schemaVersion: "1.1"`) e no JSON de métricas (`schemaVersion: "1.0"` — topo, `blocks[]` e `executions[]`).
- **Excluído deliberadamente**:
  - Alteração no backend Java (`ai-sdlc-workflow-backend`) ou UI (`onefiserv-flow-ui`) para indexar/exibir `frameworkVersion` em tela — escopo de outros repositórios, que já aceitam os JSONs sem quebra graças a schemas aditivos;
  - Reescrita retroativa de planos antigos em `docs/plans/`, relatórios antigos em `docs/reports/dod/` ou blocos já congelados em `.1flow/metrics/*.json`;
  - Alteração de `agentVersion` (`"fiserv-dod@v1"`) ou `rulesVersion` (`"dod-rules@v1"`) no DoD JSON (confirmado com o usuário manter separados de `frameworkVersion`);
  - Modificação das alterações não commitadas já presentes no working tree no campo `model:` de `.github/agents/fiserv-{dod,implementation,plan}.agent.md` (preservar intactas ao editar esses arquivos).
- **Suposições**:
  - Os validadores do backend para DoD (`1.1`) e telemetria (`1.0`) ignoram propriedades desconhecidas no JSON (`@JsonIgnoreProperties(ignoreUnknown = true)` / `additionalProperties: true`), conforme já praticado na evolução de `collectorVersion` (`ADR-0008`).

---
_ai generated by fiserv-plan v2.0.16_
