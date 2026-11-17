# Plano: Fluxo Corporativo Agêntico de Vulnerabilidades

> Unificar CodeGuard (remediação local com gates), vul_fix_repo (monitoramento/KPIs) e a proposta `fluxo-remediacao-vulnerabilidades.md` em um fluxo único distribuído pelo `1flow-sdlc`: scans e gates no GitLab CI, comando `1flow-sdlc vuln` determinístico (SSC, Sonatype Lifecycle, Nexus, GitLab), agentes 1Flow para triagem/correção de SAST e MR automático com aprovação humana. Automação máxima onde é determinística (upgrade de dependências), IA onde precisa de raciocínio (código SAST, triagem), humano onde há risco (waiver, supressão, merge).

**Branch**: `feature/techdocs-apm-context` (branch atual; recomenda-se criar `feature/vuln-flow` antes da implementação) | **Data**: 2026-11-17 | **Requisito/Spec**: solicitação do usuário + `docs/plans/fluxo-remediacao-vulnerabilidades.md`
**Classificação de Risco**: 🔴 Crítico (credenciais de SSC/Sonatype/GitLab, escrita automatizada em repositórios de todas as squads, novo componente de plataforma)
**ADR necessário**: Sim — `docs/adr/NNNN-fluxo-corporativo-vulnerabilidades.md` (onde roda o orquestrador, identidade de serviço, runtime LLM em CI)
**Task Context**: Nenhum (sem chave Jira na branch)
**Arquivo do plano**: `docs/plans/feature__techdocs-apm-context_fluxo-corporativo-vulnerabilidades-plan_v1.md` (repo onefiserv-flow-framework)

---

## 1. Diagnóstico do estado atual (evidências)

| Ativo | O que entrega hoje | Pontos fortes a reaproveitar | Limitações para escala corporativa |
|---|---|---|---|
| **codeguard-autonomous** (`guard.py` 2.265 linhas, `CodeGuard.agent.md` 1.085 linhas, 25 instructions) | Agente de IDE que faz inventário Sonatype/SSC (REST via curl), remediação Maven, testes, SAST local (`sourceanalyzer`/`FPRUtility`), relatório e state por módulo | Gates determinísticos (`guard.py`: SLA-first, pre-mutation, transições de estado com Surefire real), freshness check (`git pull --ff-only`), anti-staleness (dependency:tree × relatório Sonatype), `credential_store.py` (Keychain/env, sem plaintext), filtro `Security-*` + waived, knowledge base (remediation-history, false_positives, scope-decisions), regra "MR/merge só humano" | APM `APM0004547` e paths `/Users/rodolfo.luizao/...` fixos; núcleo só Maven; enforcement cooperativo (prompt); sem GitLab CI (há apenas workflow **GitHub Actions** `.github/workflows/codeguard-module-audit-reusable.yml`); validação Nexus só prescrita, sem cliente; contexto de prompt enorme (regras se contradizem entre versões); estado em YAML/Obsidian por máquina |
| **vul_fix_repo** (`FortifyCLI/daily_vuln_monitor.sh`, `fortify-apm-assessment/`) | Monitor diário via `fcli` (SSC: SAST + OSS do Sonatype importado), histórico TSV/CSV, Power BI, status de MRs via `git ls-remote` + MCP GitLab, relatório Teams | Uso de **fcli** (CLI oficial OpenText) em vez de curl; snapshot diário + tendência; mapeamento appVersion → projeto GitLab (`repos.json`); visão Maven + npm; checagens de frescor dos dados | Somente monitoramento (não corrige, não abre MR); Windows/Power BI Desktop/sessão fcli local; `repos.json` curado manualmente; parsing de pom/package-lock por regex |
| **onefiserv-flow-framework** (CLI `1flow-sdlc` 2.0.13, TS/Node 20) | `init/update/doctor/jira issue`; distribui agents/skills/instructions/hooks por manifesto e presets; telemetria via hooks | Canal de distribuição oficial para todas as squads; padrão de cliente HTTP resiliente (`app/src/jira/`: cache, retry, circuit breaker, HTTPS, `NODE_EXTRA_CA_CERTS`); agentes `fiserv-security`, `fiserv-plan`, `fiserv-implementation`, `fiserv-dod`; skills `fortify-remediation`, `dependency-risk-review`, `sbom-generator`, `gitlab-pipeline-patterns`; CI usa template corporativo `latam/latam/sre/fiserv-gitlab-ci` | Nenhum conector SSC/Sonatype/Nexus/GitLab; proposta de fluxo existe só em doc; sem template de CI distribuído para consumidores |
| **onefiserv-flow-core** (Spring Boot 3.5, LangChain4j/LangGraph4j, Oracle) + **flow-ui** | Orquestração SDLC com HITL, RAG Confluence/Jira | Motor de workflow com aprovação humana e UI já existentes — candidato natural para portal/painel corporativo de vulnerabilidades (fase posterior) | Ainda não conhece o domínio de vulnerabilidades |

**Conclusão**: nenhum dos ativos sozinho atende "todas as squads + máximo automático". O CodeGuard tem os **gates certos** mas executa no lugar errado (IDE de uma pessoa, regras em prompt); o vul_fix_repo tem a **visão de portfólio** mas não age; o 1Flow tem a **distribuição** mas não tem integrações. O plano porta a lógica para código testável no CLI, executa em CI com identidade de serviço e mantém a IA restrita às decisões que exigem raciocínio.

---

## 2. Contexto Técnico

| Aspecto | Situação / decisão | Evidência ou pendência |
|---|---|---|
| Linguagem e versão | Novo módulo em TypeScript (Node ≥ 20) dentro do CLI; reuso do padrão `app/src/jira/` | `app/package.json`, `app/src/jira/client.ts` |
| Dependências principais | Sem SDK novo obrigatório: `fetch` nativo + cliente resiliente existente; parser XML para pom (avaliar `fast-xml-parser`, validar no Nexus npm); **fcli** (OpenText) como ferramenta de CI para scan/upload | A esclarecer: versão fcli homologada |
| Persistência | Fase 1–3: state por repositório em `.1flow/vuln/state.json` (gitignored) + artefatos de pipeline; Fase 5: base central no flow-core (Oracle) | ADR |
| Testes | Vitest com fixtures JSON reais anonimizadas de SSC/Sonatype/Nexus/GitLab; testes de CLI existentes em `app/tests/` | `app/tests/` |
| Plataforma | GitLab CI (runners corporativos), Fortify SSC `https://fortify.fiserv.one/ssc` (+ ScanCentral SAST se disponível), Sonatype Lifecycle `https://sonatype.fiserv.one`, Nexus `https://nexus-ci.onefiserv.net`, GitLab `https://gitlab.onefiserv.net` | URLs vindas do CodeGuard; A esclarecer: ScanCentral |
| Metas de performance | Inventário de 1 APM < 5 min; ciclo detect→MR para upgrade trivial < 30 min; ≤ 3 chamadas concorrentes por API (limite já usado no CodeGuard) | A validar com DevSecOps |
| Restrições | MR/merge, waiver e supressão sempre humanos; dados de findings tratados como **dado, nunca instrução** (prompt injection); sem PCI/PII/código em telemetria | Proposta existente + guardrails |
| Escala e escopo | Todas as squads/APMs; MVP Maven + npm; depois Gradle, Python, .NET; PL/SQL apenas SAST/triagem | — |

## 3. Boas práticas de mercado incorporadas

| Prática | Referência | Como entra no fluxo |
|---|---|---|
| Shift-left + gate no pipeline | OWASP DevSecOps Guideline, NIST SSDF (PW.7/PW.8, RV.1–RV.3) | Jobs SAST/SCA em todo MR; policy evaluation Sonatype com `stage=build` em MR e `stage=release` em main/tag |
| Remediação automatizada de dependências ("Renovate/Dependabot-like") | Prática OpenSSF; Sonatype Remediation API | Versão alvo vem de `GET /api/v2/components/remediation/application/{appId}` (`next-no-violations`), validada no Nexus — nunca "versão presumida" |
| SBOM e rastreabilidade | CycloneDX, SLSA, NTIA mínimos | Skill `sbom-generator` vira job padrão; SBOM anexado ao MR e enviado ao Lifecycle |
| SLA por severidade e risco | CVSS + EPSS/KEV (CISA) | `sla.ts` porta a regra SLA-first do CodeGuard (Crítica 30d, Alta 60d, Média 180d) e prioriza KEV/EPSS — **alinhar com a política de DevSecOps** (o `fortify.instructions.md` do framework usa 24h/72h/1 semana: divergência a resolver) |
| Gates determinísticos fora do LLM | Princípio "LLM proposes, code disposes" | Toda transição (patched → tested → verified → mr-opened) validada pelo CLI com evidência (Surefire/Jest, dependency:tree, novo scan), não pelo prompt |
| Human-in-the-loop em ações irreversíveis | OWASP LLM Top 10 (LLM06 Excessive Agency) | Bot abre MR em **draft**; CODEOWNERS + aprovação humana; waivers via fluxo DevSecOps |
| Identidade de serviço + segredos efêmeros | Zero trust, GitLab `id_tokens` + Vault | Service account por grupo GitLab; tokens SSC (CIToken/UnifiedLoginToken com escopo mínimo) e Sonatype (user token) via CI variables masked/protected ou Vault |
| Métricas de programa | OWASP SAMM, DORA | MTTR por severidade, % SLA cumprido, taxa de auto-fix, taxa de MR aceito, backlog por APM (substitui Power BI local) |

---

## 4. Arquitetura da Solução

**Mudança arquitetural**: Sim — novo módulo de integração no CLI, novos componentes de CI distribuídos a todos os repositórios, nova identidade de serviço com escrita em repositórios e (fase 5) novo domínio no flow-core.

**Arquitetura atual**: três soluções isoladas, executadas em estações de trabalho individuais, com credenciais pessoais; nenhuma conectada ao pipeline GitLab dos consumidores; o 1Flow só distribui texto (agents/skills).

**Arquitetura proposta** (híbrida, em camadas):

1. **Camada de detecção (GitLab CI)** — CI/CD Component `fiserv-vuln/scan` incluído pelos repositórios: Fortify SAST (fcli + ScanCentral ou `sourceanalyzer` no runner) com upload ao SSC, Sonatype CLI (`nexus-iq-cli`/`policy-evaluation`), SBOM CycloneDX. Resultado: findings no SSC e no Lifecycle + artefatos.
2. **Camada de integração determinística (CLI `1flow-sdlc vuln`)** — conectores SSC, Sonatype, Nexus e GitLab; normalização em um modelo único de finding; SLA; política; remediação determinística de dependências; gates e state. Executável **igual** em CI e na IDE.
3. **Camada agêntica (1Flow agents)** — novo `fiserv-vuln` (orquestrador, baseado no CodeGuard enxuto) que chama `fiserv-security` (triagem), `fiserv-implementation` (correção SAST/upgrade com breaking change), `fiserv-tester` e `fiserv-dod`. Roda na IDE (modo assistido) e, após ADR, em CI headless para correções de SAST.
4. **Camada de entrega (GitLab)** — branch `vuln/<appVersion>/<data>`, MR draft com template padrão (findings, versões, evidências, SBOM diff), labels `security::sla-p1` etc., pipeline revalida; merge humano.
5. **Camada de governança e visibilidade** — fase 1–4: relatório agregado gerado por pipeline agendado (por APM) publicado como artifact/Pages; fase 5: domínio "vulnerabilidades" no flow-core + flow-ui (painel, HITL de waiver, knowledge base central de remediação/falsos positivos, credenciais centralizadas — o serviço `fiserv-core-security` da proposta existente).

| Componente / módulo | Responsabilidade | Alteração planejada | Interfaces / dependências |
|---|---|---|---|
| `app/src/vuln/clients/ssc.ts` | Ler projectVersions, issues (filtros `showsuppressed/hidden/removed=false`), artifacts | novo | SSC REST v1, header `FortifyToken` |
| `app/src/vuln/clients/sonatype.ts` | Applications, reports, `/policy`, remediation, waivers (leitura) | novo | Lifecycle REST v2, Basic (user token) |
| `app/src/vuln/clients/nexus.ts` | Validar existência de GAV/pacote npm nos repositórios permitidos | novo | Nexus `GET /service/rest/v1/search` |
| `app/src/vuln/clients/gitlab.ts` | Branch, commit via API (ou git), MR draft, labels, notas, status de pipeline | novo | GitLab REST v4, token de service account |
| `app/src/vuln/model.ts` + `normalize.ts` | Modelo único `Finding` (source, tool, severity, cve/cwe, component, purl, file:line, foundDate, slaDue, status, policyName) e deduplicação SSC×Sonatype | novo | — |
| `app/src/vuln/sla.ts` / `policy.ts` | SLA-first (P1–P4), filtro `Security-*` com alerta para policyName desconhecido, escopo autorizado | novo (porta de `guard.py`) | `.1flow/vuln-policy.yml` |
| `app/src/vuln/remediate/{maven,npm}.ts` | Upgrade determinístico: property/dependencyManagement (Maven), overrides/`npm install pkg@ver` (npm); anti-staleness e verificação negativa (`dependency:tree -Dincludes`) | novo (porta CodeGuard) | Maven/npm do runner |
| `app/src/vuln/gates.ts` / `state.ts` | Máquina de estados com evidência obrigatória (testes reais, verificação negativa, reavaliação Sonatype local, contabilidade remediados + pendências legítimas = total) | novo (porta `guard.py`) | Surefire/JUnit XML, Jest |
| `app/src/vuln/report.ts` | Relatório MD/JSON por repo e por APM; métricas | novo | — |
| `app/src/cli/args.ts`, `index.ts` | Subcomando `vuln` | alterado | — |
| `.github/agents/fiserv-vuln.agent.md` | Orquestrador agêntico enxuto (regras críticas no CLI, não no prompt) | novo | `fiserv-security`, `fiserv-implementation`, `fiserv-dod` |
| `.github/skills/{fortify-ssc-api,sonatype-lifecycle,nexus-version-check,vuln-triage}` | Conhecimento de referência (portado do CodeGuard, sem APM/paths fixos) | novo | — |
| `.github/instructions/vuln-remediation.instructions.md` | Regras globais consolidadas (anti-alucinação, freshness, HITL) — versão única e curta | novo | — |
| `app/manifest/assets-manifest.json` | Preset `security-vuln` e inclusão nos presets backend/frontend | alterado | — |
| Repo `fiserv-gitlab-ci` (SRE) | CI/CD Components `vuln/scan`, `vuln/remediate`, `vuln/portfolio-report` | novo (outro repositório) | Aprovação SRE |
| `onefiserv-flow-core` / `flow-ui` | Domínio vulnerabilidades, painel, HITL de waiver, KB central | fase 5 | ADR |

**Fluxos e contratos**: `1flow-sdlc vuln <cmd> --json` produz JSON versionado (`schemaVersion`) e exit codes estáveis (0 ok, 10 findings acima do limite, 20 gate bloqueado, 30 dados incompletos, 40 credenciais indisponíveis) para uso em CI.

**Aspectos transversais**:
- *Segurança*: tokens somente via env/CI variables/Vault ou keychain local (portar `credential_store.py`); nunca em state, relatório, telemetria ou prompt; HTTPS obrigatório com CA corporativa (`NODE_EXTRA_CA_CERTS`, **sem `-k`** — corrigir prática do CodeGuard); conteúdo de findings sanitizado e delimitado ao entrar em prompt.
- *Resiliência*: timeout, retry com backoff e circuit breaker por conector (padrão `jira/client.ts`); concorrência ≤ 3; falha remota = `REMOTE_BLOCKED` registrado, nunca valor presumido.
- *Observabilidade*: logs JSON (`event.category=security`, `event.action=vuln.*`); marcador `[1flow-usage]` nos agentes; métricas de programa no relatório de portfólio.
- *Autorização*: service account com `Developer` (push em branch não protegida + MR), sem permissão de merge; branch protection e CODEOWNERS obrigatórios.

**Compatibilidade e transição**: CodeGuard e vul_fix_repo continuam operando até a fase 4; squad piloto (a do CodeGuard) migra primeiro, com comparação lado a lado dos resultados; `application-map.yml` → `.1flow/vuln-policy.yml` via comando de migração; rollback = remover include do component e preset (nenhuma mudança irreversível nos repositórios consumidores).

**Decisões e alternativas**:
- *Escolhida*: híbrido CLI + CI Components, serviço central só na fase 5. *Rejeitadas*: (a) serviço central desde o início — maior lead time e ponto único de falha antes de validar valor; (b) manter só agente de IDE (CodeGuard) — não escala, depende de pessoa e de enforcement por prompt; (c) só Renovate/Dependabot — não conhece política Sonatype/Nexus corporativo nem SAST.
- *fcli vs curl*: usar **fcli** em CI para scan/upload/sessão (oficial, mantido pela OpenText) e cliente TS próprio para leitura no CLI (portável, testável, sem binário extra na IDE).
- ADR registra: runtime LLM em CI (Copilot CLI headless × flow-core/LangChain4j com Azure OpenAI), identidade de serviço e local do state.

### Diagrama de Arquitetura — atual

```mermaid
flowchart LR
    subgraph DEV1["Estação dev squad A"]
        CG["CodeGuard agent<br/>guard.py + prompts"]
    end
    subgraph DEV2["Estação dev squad B (Windows)"]
        VF["vul_fix_repo<br/>fcli + PowerShell + Power BI"]
    end
    subgraph FW["1Flow"]
        CLI["1flow-sdlc<br/>init/update/doctor/jira"]
    end
    SSC[("Fortify SSC")]
    IQ[("Sonatype Lifecycle")]
    NX[("Nexus")]
    GL[("GitLab")]
    CG -->|"curl -k token pessoal"| SSC
    CG -->|"curl token pessoal"| IQ
    CG -.->|"prescrito, sem cliente"| NX
    CG -->|"edita pom local<br/>MR manual"| GL
    VF -->|"fcli sessão local"| SSC
    VF -->|"git ls-remote + MCP"| GL
    CLI -->|"copia agents/skills"| GL
```

### Diagrama de Arquitetura — proposta

```mermaid
flowchart TB
    subgraph REPO["Repositório da squad (GitLab)"]
        MRP["Pipeline MR/main<br/>include: fiserv-vuln/scan"]
        SCHED["Pipeline agendado<br/>include: fiserv-vuln/remediate"]
        POL[".1flow/vuln-policy.yml"]
    end
    subgraph CLI["1flow-sdlc vuln (Node)"]
        CONN["Conectores<br/>SSC · Sonatype · Nexus · GitLab"]
        NORM["Normalização + SLA + Política"]
        REM["Remediação determinística<br/>Maven · npm"]
        GATE["Gates + state + evidências"]
    end
    subgraph AG["Agentes 1Flow"]
        VULN["fiserv-vuln (orquestrador)"]
        SEC["fiserv-security"]
        IMP["fiserv-implementation"]
        DOD["fiserv-dod"]
    end
    SSC[("Fortify SSC<br/>+ ScanCentral")]
    IQ[("Sonatype Lifecycle")]
    NX[("Nexus Repository")]
    GL[("GitLab API")]
    VAULT[("CI variables / Vault")]
    CORE["Fase 5: flow-core + flow-ui<br/>painel, HITL waiver, KB central"]
    HUM(["Squad / DevSecOps"])

    MRP -->|"fcli scan + upload"| SSC
    MRP -->|"policy-evaluation"| IQ
    SCHED --> CLI
    VAULT -->|"tokens de serviço"| CONN
    CONN --> SSC & IQ & NX & GL
    CONN --> NORM --> REM --> GATE
    NORM -->|"findings SAST / casos complexos"| VULN
    VULN --> SEC --> IMP --> DOD --> GATE
    GATE -->|"MR draft + evidências"| GL
    GL -->|"review/merge"| HUM
    HUM -->|"waiver/supressão aprovados"| IQ & SSC
    GATE -.->|"métricas/relatório"| CORE
    POL --> NORM
```

### Diagrama do fluxo operacional proposto

```mermaid
flowchart TD
    A["1. Gatilho<br/>MR · push main · agenda diária · nova CVE (reavaliação Lifecycle)"] --> B["2. Scan no CI<br/>Fortify SAST + Sonatype SCA + SBOM"]
    B --> C["3. vuln inventory/list<br/>normaliza, deduplica, SLA P1–P4"]
    C --> D{"4. Classificação automática"}
    D -->|"SCA com versão sem violação<br/>patch/minor validada no Nexus"| E["5a. vuln fix --deps<br/>(determinístico, sem LLM)"]
    D -->|"SAST ou SCA major/breaking"| F["5b. fiserv-vuln + fiserv-security<br/>triagem e plano"]
    D -->|"Possível falso positivo / sem fix"| G["5c. Rascunho de justificativa<br/>→ DevSecOps decide waiver/supressão"]
    F --> H["6. fiserv-implementation<br/>correção + teste de regressão"]
    E --> I["7. vuln verify<br/>build + testes + dependency:tree negativa<br/>+ policy-evaluation local + SAST"]
    H --> I
    I -->|"falhou"| J["Revert automático + registro<br/>escala para squad"]
    I -->|"passou"| K["8. fiserv-dod (gates)<br/>contabilidade: remediados + pendências legítimas = total"]
    K --> L["9. vuln mr<br/>MR draft, labels SLA, evidências, SBOM diff"]
    L --> M["10. Pipeline do MR revalida scans"]
    M --> N{"11. Aprovação humana<br/>CODEOWNERS"}
    N -->|"merge"| O["12. Reavaliação SSC/Lifecycle em main<br/>finding fechado?"]
    O -->|"não"| C
    O -->|"sim"| P["13. KB + métricas<br/>MTTR, SLA, auto-fix rate"]
    G --> P
    J --> P
```

**Delta arquitetural**: sai a execução em estação pessoal com token pessoal e regras em prompt; entra execução em CI com identidade de serviço, regras em código testado, distribuição pelo 1Flow e MR automático. O CodeGuard vira a "espinha" de regras (portada), o vul_fix_repo vira o job de portfólio/KPI, e a proposta existente do framework é mantida e detalhada.

### Níveis de automação

| Nível | Caso | Automação | Humano |
|---|---|---|---|
| L1 | SCA patch/minor com versão `next-no-violations` existente no Nexus | 100% até MR draft | Aprova MR |
| L2 | SCA major / transitiva complexa / BOM drift | Agente propõe + testes | Revisa diff e aprova |
| L3 | SAST (Fortify) em código próprio | Agente corrige com teste de regressão (IDE na fase 3; CI após ADR) | Revisa e aprova |
| L4 | Sem fix, falso positivo, waiver, supressão | Agente redige justificativa com evidências | DevSecOps decide |

---

## 5. Estrutura do Projeto

```text
onefiserv-flow-framework/
├── app/
│   ├── src/
│   │   ├── cli/args.ts                      # alterado — subcomando vuln
│   │   ├── cli/index.ts                     # alterado — despacho vuln
│   │   └── vuln/                            # novo
│   │       ├── config.ts                    # resolução de credenciais/URLs (env/keychain), policy file
│   │       ├── http.ts                      # cliente resiliente (extraído de jira/client.ts)
│   │       ├── clients/{ssc,sonatype,nexus,gitlab}.ts
│   │       ├── model.ts · normalize.ts · sla.ts · policy.ts
│   │       ├── remediate/{maven,npm}.ts
│   │       ├── gates.ts · state.ts · evidence.ts
│   │       ├── report.ts
│   │       └── commands/{doctor,inventory,list,fix,verify,mr,report,migrate}.ts
│   ├── manifest/assets-manifest.json        # alterado — preset security-vuln
│   └── tests/vuln/                          # novo — unit + fixtures anonimizadas + integração CLI
├── .github/
│   ├── agents/fiserv-vuln.agent.md          # novo
│   ├── skills/{fortify-ssc-api,sonatype-lifecycle,nexus-version-check,vuln-triage}/SKILL.md  # novos
│   ├── instructions/vuln-remediation.instructions.md  # novo
│   └── templates/vuln/{vuln-policy.yml,mr-description.md}  # novos
└── docs/
    ├── adr/NNNN-fluxo-corporativo-vulnerabilidades.md  # novo
    ├── vuln-flow/README.md                  # novo — TechDocs
    └── plans/fluxo-remediacao-vulnerabilidades.md      # alterado — aponta para este plano

fiserv-gitlab-ci/ (repo SRE)
└── templates/vuln/{scan,remediate,portfolio-report}.yml  # novos — CI/CD Components
```

**Decisão de estrutura**: integrações em `app/src/vuln/` espelhando `app/src/jira/`; conhecimento em `.github/` distribuído pelo manifesto; componentes de CI no repositório corporativo de templates (já consumido pelo próprio framework), evitando que o CLI vire dono de pipeline.

## 6. Controle de Complexidade

| Complexidade / desvio | Por que é necessário | Alternativa rejeitada | ADR / aprovação |
|---|---|---|---|
| Service account com escrita em repositórios | Automação de MR sem pessoa | Token pessoal (CodeGuard) — não auditável, não escala | ADR + AppSec + SRE |
| LLM em runner de CI | Correção SAST sem dev na IDE | Somente IDE — limita automação | ADR; fase 3 só IDE |
| Port de `guard.py` (Python) para TS | Um único runtime distribuído pelo 1Flow | Embutir Python no CLI — duas stacks no consumidor | Não |

---

## 7. Fases de Implementação

### Fase 0 — Decisões e governança (pré-requisito de tudo)
1. Workshop com DevSecOps/AppSec/SRE para fechar as decisões em aberto (seção 10).
2. Redigir ADR (orquestração, identidade, runtime LLM, state, SLA oficial).
3. Inventariar APMs/AppVersions e convenção de nomes (`DEV_`, `DEV_FEATURE_`, `PROD_`) — generalizar a resolução do CodeGuard.
4. Selecionar 2 squads piloto (Maven: squad do CodeGuard; npm: um front).
**Verificação**: ADR aprovado; política SLA única publicada; tokens de serviço emitidos em ambiente de homologação.

### Fase 1 — Conectores read-only + inventário (`vuln doctor/inventory/list/report`)
1. Extrair `http.ts` de `app/src/jira/client.ts` (retry, timeout, circuit breaker, CA corporativa) sem quebrar `jira issue`.
2. Implementar clientes SSC, Sonatype, Nexus, GitLab (somente GET).
3. `model.ts`/`normalize.ts`: dedupe SSC (OSS importado) × Lifecycle; filtro `Security-*` + alerta para policyName desconhecido; ignorar `waived/suppressed/removed/hidden`.
4. `sla.ts`: P1–P4 (porta do SLA-first) + KEV/EPSS opcional.
5. `vuln report --apm`: substitui o monitor diário do vul_fix_repo (JSON + Markdown, tendência via artifact anterior).
6. `vuln doctor`: valida credenciais (status 200 sem imprimir token), CA, ferramentas.
**Verificação**: `npm test` (Vitest) com fixtures; comparar `vuln list` com a saída do CodeGuard e do monitor fcli para os mesmos AppVersions do piloto (divergência = 0 ou explicada).

### Fase 2 — Componentes de CI (detecção e gate) (*paralelo com Fase 1*)
1. Component `vuln/scan`: fcli (SSC session via token de CI) + ScanCentral/`sourceanalyzer`, `nexus-iq-cli` com stage `build` (MR) e `release` (main), SBOM CycloneDX.
2. Gate: falha no MR para violação `Security-Critical/High` nova (policy action `fail` do Lifecycle) e findings Fortify C/H/M conforme `fortify.instructions.md`.
3. Artefatos: relatórios + SBOM; opcionalmente exportar para relatórios de segurança do GitLab se o tier permitir (A esclarecer).
**Verificação**: pipelines dos pilotos verdes/vermelhos nos cenários esperados (MR com dependência vulnerável conhecida → falha).

### Fase 3 — Remediação determinística L1 + MR automático
1. `remediate/maven.ts`: alterar property / `dependencyManagement` via parser XML (nunca `sed` hardcoded); versão de `remediation API` → validação Nexus → aplicação; famílias BOM (lição INC-2026-08-26-002).
2. `remediate/npm.ts`: `overrides`/upgrade direto + `npm install --package-lock-only`.
3. `gates.ts`/`state.ts`: transições com evidência (JUnit XML real, `dependency:tree -Dincludes` negativa, `npm ls`), contabilidade fechando, revert automático em falha.
4. `vuln mr`: branch `vuln/<appVersion>/<yyyymmdd>`, commit assinado pela service account, MR **draft** com template, labels de SLA, link para findings; nunca merge.
5. Component `vuln/remediate` (pipeline agendado diário + manual).
**Verificação**: nos pilotos, ≥ 1 MR L1 aberto automaticamente com testes verdes e o finding ausente na reavaliação Lifecycle do branch.

### Fase 4 — Camada agêntica (L2/L3/L4) no 1Flow
1. `fiserv-vuln.agent.md` enxuto: chama `1flow-sdlc vuln` para todo dado e gate (regras críticas fora do prompt); handoffs para `fiserv-security`, `fiserv-implementation`, `fiserv-tester`, `fiserv-dod`.
2. Skills portadas do CodeGuard sem APM/paths fixos; instruction única consolidando anti-alucinação, freshness, HITL, prompt injection.
3. Preset `security-vuln` no manifesto e inclusão em `backend-java`/`frontend-react`.
4. Fluxo L4: agente gera rascunho de waiver/supressão com evidências; DevSecOps aprova na ferramenta.
5. (Após ADR) execução headless em CI para L3.
**Verificação**: `1flow-sdlc init --preset security-vuln --dry-run` lista os assets; execução assistida no piloto corrige 1 finding SAST com teste de regressão e DoD APROVADO.

### Fase 5 — Escala e plataforma
1. Rollout por ondas (APM a APM) com `vuln migrate` a partir de `application-map.yml`.
2. Domínio vulnerabilidades no flow-core/flow-ui: painel de portfólio (substitui Power BI), HITL de waiver, KB central (remediation-history e falsos positivos compartilhados entre squads), credenciais centralizadas (`fiserv-core-security`).
3. Desativar CodeGuard e monitor do vul_fix_repo após paridade comprovada.
**Verificação**: KPIs publicados (MTTR, % SLA, auto-fix rate) para todas as APMs da onda.

---

### Fase Final — Validação DoD ⚠️ OBRIGATÓRIA

1. Concluídas as fases acima (por incremento), invocar:
   ```
   @fiserv-dod Valide o DoD desta tarefa: Fluxo Corporativo Agêntico de Vulnerabilidades
   ```
2. Aguardar **APROVADO ✅**; se **BLOQUEADO ❌**, corrigir e reinvocar.

---

## 8. Rastreabilidade e Estratégia de Testes

| Requisito | Fase / arquivos | Teste | Evidência esperada |
|---|---|---|---|
| Integração Fortify SSC | F1 `clients/ssc.ts`; F2 `scan.yml` | unit (fixtures) + integração homolog | lista igual à UI SSC p/ AppVersion piloto |
| Integração Sonatype Lifecycle | F1 `clients/sonatype.ts`; F2 | unit + integração | `/policy` Security-* idêntico ao relatório |
| Validação Nexus antes de alterar versão | F1 `clients/nexus.ts`; F3 | unit (404 → bloqueio) | nenhuma versão aplicada sem 200 no Nexus |
| GitLab pipelines e MR | F2, F3 `clients/gitlab.ts` | integração em projeto sandbox | MR draft criado, sem permissão de merge |
| Máximo automático | F3 L1, F4 L2/L3 | E2E piloto | MR L1 sem intervenção até aprovação |
| Uso por todas as squads | F4 preset, F5 | `init --dry-run` | assets instalados sem paths/APM fixos (`grep` negativo de `APM0004547` e `/Users/`) |
| Segurança (tokens, injection) | todas | unit de redaction + testes de prompt adversarial | nenhum token em logs/state/relatórios |
| Não regressão do CLI | `cli/*`, `jira/*` | testes existentes `app/tests/` | 100% verdes |

## 9. Definition of Done (DoD)

| # | Critério | Aplicável? | Como verificar |
|---|---|---|---|
| 1 | Cobertura ≥ 90% | ✅ | `npm test -- --coverage` (Vitest) no delta de `app/src/vuln/` |
| 2 | Segurança | ✅ | `@fiserv-security` — GR-SEC-01/02/03, credenciais, prompt injection |
| 3 | Resiliência | ✅ | `@fiserv-architect` — timeout + retry + circuit breaker nos 4 conectores |
| 4 | OpenAPI | N/A até a fase 5 (CLI sem endpoint); ✅ na fase 5 (flow-core) | `openapi.yaml` do flow-core |
| 5 | Code Review | ✅ | `@fiserv-reviewer` — zero [BLOCKING] |
| 6 | TechDocs | ✅ | `@fiserv-techdocs` — `docs/vuln-flow/README.md` |

> ⚠️ A tarefa **NÃO está concluída** sem **APROVADO ✅** do `fiserv-dod`.

## 10. Decisões em aberto (bloqueiam a Fase 0)

| # | Pergunta | Impacto |
|---|---|---|
| 1 | Política oficial de SLA: 30/60/180 dias (CodeGuard) ou 24h/72h/1 semana (`fortify.instructions.md`)? | `sla.ts`, priorização |
| 2 | Tier GitLab (Ultimate?) — relatórios de segurança nativos e MR security widget disponíveis? | Fase 2 |
| 3 | Fortify ScanCentral SAST disponível para runners, ou `sourceanalyzer` licenciado no runner? | Fase 2 |
| 4 | Runtime de LLM permitido em CI: Copilot CLI headless, Azure OpenAI via flow-core, ou só IDE? | Fase 4 L3 |
| 5 | Vault corporativo com `id_tokens` no GitLab ou só CI variables protegidas? | Credenciais |
| 6 | Quem emite/possui a service account (por grupo GitLab ou única)? | Segurança/auditoria |
| 7 | Squads piloto e APMs da primeira onda | Rollout |

## 11. TechDocs

**Feature slug**: `vuln-flow` — documentar propósito, comandos `vuln`, variáveis (`SSC_URL`, `SSC_AUTH`, `SONATYPE_URL`, `SONATYPE_AUTH`, `NEXUS_URL`, `GITLAB_TOKEN`), `vuln-policy.yml`, componentes CI, níveis L1–L4, ADR. Arquivo: `docs/vuln-flow/README.md` + `mkdocs.yml` nav.

## 12. Riscos e Guardrails

| Item | Detalhe |
|---|---|
| Guardrails | GR-SEC-01 (tokens), GR-SEC-02 (zero C/H/M), GR-SEC-03 (sem PII/PCI), GR-OPS-03 (resiliência), GR-OPS-07 (logging) |
| Riscos | MR em massa gerando ruído (mitigar: limite de MRs abertos por repo, agrupamento por APM); regressão funcional por upgrade (testes obrigatórios + draft); excesso de agência do LLM (gates no CLI, sem merge); token de serviço vazado (escopo mínimo, rotação, masked/protected); divergência SSC × Lifecycle (normalização + anti-staleness) |
| Escalação | `fiserv-architect` + `fiserv-security` antes da Fase 1 (risco 🔴) |
| SLO impact | Médio — pipelines ganham etapas de scan (paralelizar, cache) |

## 13. Fluxo SDLC desta Tarefa

```
fiserv-plan (este plano) → ADR (Fase 0)
  ↓ 🔒 Security Pre-flight (obrigatório — risco 🔴)
fiserv-security + fiserv-architect
  ↓ ▶ Start Implementation (por fase)
fiserv-implementation
  ↓ ✅ Validate DoD
fiserv-dod → fiserv-tester → fiserv-security → fiserv-architect → fiserv-reviewer → fiserv-techdocs
  ↓ 🚀 Release Check
fiserv-release
```

## 14. Decisões e Escopo

- **Incluído**: integração SSC, Sonatype Lifecycle, Nexus e GitLab; componentes CI; comando `vuln`; agentes/skills; remediação Maven + npm; migração do CodeGuard e do monitor do vul_fix_repo.
- **Excluído deliberadamente**: DAST/WebInspect (há CSV no vul_fix_repo — fase futura); container scanning; Gradle/Python/.NET no MVP; merge automático (nunca).
- **Suposições**: URLs corporativas extraídas do CodeGuard estão vigentes; o repositório `latam/latam/sre/fiserv-gitlab-ci` aceita novos componentes; o Lifecycle expõe a Remediation API na versão instalada.
