# Plano: Blindagem de Segurança Front, Apigee e Back contra ATO

> Plano faseado de defesa em profundidade (curto, médio e longo prazo) para aplicações Web/Mobile e APIs REST expostas na internet via F5 Distributed Cloud (F5 XC) e Apigee, mitigando campanhas de Account Takeover (ATO), replay de sessão por scripts automatizados, enumeração multi-tenant (BOLA/IDOR) e fraude financeira. Combina contenção imediata 100% server-side (EDL unificada, Bot Defense/JA3, Rate Limit por identidade e Quarentena Financeira) com evolução estrutural para BFF (`HttpOnly`), Step-Up MFA transacional, DPoP + App Attestation Mobile e resposta automatizada via SOAR.

**Branch**: `feature/vuln-flow` (blueprint gerado no `onefiserv-flow-framework`; aplicar em branches dedicadas nos repositórios-alvo da aplicação) | **Data**: 2026-11-25 | **Requisito/Spec**: Solicitação do usuário em chat + análise arquitetural pós-incidente de ATO
**Classificação de Risco**: 🔴 Crítico — envolve autenticação/sessão, endpoints financeiros (PIX/antecipação de recebíveis), dados cadastrais/PII e superfície pública de internet
**ADR necessário**: Sim — `docs/adr/0001-bff-cookies-httponly-e-dpop-mobile.md`, `docs/adr/0002-apigee-shared-flow-seguranca-e-rate-limit-identidade.md`, `docs/adr/0003-step-up-mfa-transacional-e-cooling-off-financeiro.md` e `docs/adr/0004-automacao-soar-edl-f5xc-apigee-revogacao-sessao.md` (nos repositórios-alvo)
**Task Context**: Nenhum (branch sem chave Jira; blueprint multi-repositório para outra aplicação)
**Arquivo do plano**: `docs/plans/feature__vuln-flow_blindagem-seguranca-front-apigee-back-plan_v1.md` (repo onefiserv-flow-framework)

---

## Contexto Técnico

| Aspecto | Situação / decisão | Evidência ou pendência |
|---------|-------------------|-----------------------|
| Linguagem e versão | Multi-stack nos repositórios-alvo: API Proxies/Shared Flows Apigee (XML/Policies), Backend Java Spring Boot / Node.js, Frontend Web SPA (React/Angular) e App Mobile (Android/iOS/Flutter) | A confirmar versões exatas nos manifests (`pom.xml`, `package.json`, `pubspec.yaml`) de cada repositório-alvo antes da codificação |
| Dependências principais | Borda: F5 Distributed Cloud (F5 XC) + Apigee; Auth: IdP OAuth2/OIDC corporativo + SDKs Google Play Integrity / Apple App Attest; Sessão/Cache: Redis; Upload: Object Storage privado + Antivírus | Validar disponibilidade de Redis/KVM compartilhada entre IdP, BFF e Apigee no ambiente-alvo |
| Persistência | Banco transacional relacional (vínculo `user ↔ merchant`, estado de quarentena cadastral/financeira), Redis (sessões BFF, rotação de refresh token e Denylist `jti`), Bucket privado (quarentena de anexos) | Repositórios de gestão cadastral, PIX, recebíveis/antecipação e upload |
| Testes e ferramentas | Backend: JUnit/Jest + JaCoCo/Istanbul (meta ≥ 90%), RestAssured/Supertest; Gateway: Apickli / testes de contrato OpenAPI (`openapi-validate.sh`); Front: RTL/Spectator + axe-core; Segurança: Fortify SAST/SCA + CycloneDX SBOM | `.github/instructions/quality-gates.md`, `.github/instructions/testing-strategy.md` |
| Plataforma e tipo de projeto | Aplicação Web + Mobile + APIs REST multi-tenant de adquirência/merchant expostas na internet via `F5 XC → Apigee → OpenShift/VPC` | Contexto arquitetural informado pelo usuário |
| Metas de performance | Overhead de validação na borda/gateway (VerifyJWT + DPoP + Denylist + Quota) ≤ 15 ms p95; propagação de revogação de sessão/IP (Kill-Switch/EDL) ≤ 60 s; 0 liquidações automáticas durante janela de *Cooling-Off* | Medir via Dynatrace APM/RUM e métricas Apigee |
| Restrições | (1) Fases de curto prazo (1 e 2) não podem depender de nova versão do App Mobile nas lojas; (2) Proibido bypass de rede direto ao Apigee ou Backend; (3) Zero PII/PCI/tokens em logs (`GR-SEC-03`) | Restrição operacional de adoção mobile e `.github/instructions/guardrails.md` |
| Escala e escopo | 4 camadas afetadas: Borda/Infra (`F5 XC`), API Gateway (`Apigee`), Serviços Backend/BFF (`gestao`, `pix`, `prepayments`, `upload`, `auth`) e Clientes (`Web` e `Mobile`) | Escopo end-to-end da solução recomendada |

---

## Verificação de Governança

| Gate / padrão aplicável | Evidência antes do design | Resultado após o design | Ação necessária |
|------------------------|---------------------------|-------------------------|-----------------|
| `GR-SEC-01` — Sem secrets hardcoded | Chaves de assinatura, certificados mTLS e credenciais de cache exigidos na arquitetura | Conforme | Provisionar segredos/certificados exclusivamente via Vault/Secrets Manager e Apigee Encrypted KVM (Fases 1, 2, 3 e 5) |
| `GR-SEC-02` — Zero vulns Fortify C/H/M | Código novo de BFF, filtros de AuthZ, Step-Up e DPoP sujeito a SAST/SCA | Conforme | Executar scan Fortify bloqueante em cada PR e antes de release ( todas as fases de código + Fase Final DoD) |
| `GR-SEC-03` — Sem PII/PCI/tokens em logs | Risco de logar chaves PIX, documentos, tokens ou IPs/dados sensíveis sem mascaramento | Conforme | Mascarar documentos/chaves e registrar apenas hashes/`merchantId`/`jti` nos eventos de segurança (Fase 6) |
| `GR-SEC-04` — AuthN e AuthZ explícitas | Incidente evidenciou tentativas de enumeração cross-tenant, probing `/actuator` e ausência de Step-Up em mutações críticas | Conforme | Aplicar filtro obrigatório `sub ↔ merchantId`, isolar Actuator em porta interna e exigir Step-Up MFA (Fases 1, 2 e 4) |
| `GR-SEC-05` / `GR-SEC-06` — CVEs e SBOM | Inclusão de bibliotecas OAuth2/PKCE, DPoP e SDKs de Attestation | Conforme | Validar dependências contra CVEs e gerar SBOM CycloneDX antes da promoção (Fases 3, 5 e Fase Final DoD) |
| `GR-OPS-01` — OpenAPI 3.0+ obrigatória | Rotas administrativas ou não documentadas acessíveis se o proxy usar roteamento aberto | Conforme | Converter specs OpenAPI em allowlist estrita no Apigee com *catch-all* `404` (Fase 1) |
| `GR-OPS-03` / `GR-OPS-04` — Runbook e Rollback | Resposta manual tardia quando bloqueio em EDL interna não reflete em F5 XC/Apigee | Conforme | Documentar Runbook de contenção ATO, playbooks SOAR e critérios de rollback por feature flag/modo monitor (Fase 6) |
| `GR-OPS-07` — Logging Splunk CIM + Dynatrace | Necessidade de correlacionar eventos de borda, gateway e backend numa mesma sessão | Conforme | Propagar `X-Request-Id` e `traceparent` fim a fim e emitir logs JSON `event.category="security"` (Fase 6) |

---

## Arquitetura da Solução

**Mudança arquitetural**: **Sim** — introduz encadeamento estrito de fronteiras de confiança (`F5 XC → Apigee → BFF/Backend`) via mTLS, Shared Flow corporativo de segurança no Apigee (Allowlist OpenAPI, DPoP, Denylist `jti` e Quota multi-chave), componente **BFF Web** para eliminar tokens no navegador, **Step-Up MFA transacional** com **Quarentena Financeira (*Cooling-Off*)** no domínio, **App Attestation + DPoP** no Mobile e malha fechada de resposta automatizada (**Splunk/SOAR → F5 XC + Apigee + Redis**).

**Arquitetura atual (vulnerabilidades estruturais observadas)**:
- Bloqueios de IP em EDL corporativa não sincronizados automaticamente com a borda pública (`F5 XC` e `Apigee`), permitindo continuidade de tráfego hostil externo.
- Sessões baseadas em *Bearer Tokens* reutilizáveis fora do dispositivo de origem (ex.: token obtido de cliente legítimo reexecutado por scripts `Python-urllib`).
- Ausência de rate limiting granular por identidade (`merchantId`/`sub`) e ausência de Step-Up MFA / janela de quarentena em operações críticas (`update/contacts`, `pix/registerKey`, `automaticPrepayment`, `identity-confirmation` e uploads).
- Superfície exposta a enumeração entre tenants (BOLA/IDOR), brute-force em `forgot-password`/OTP e probing de rotas operacionais (`/actuator`, `/admin`).

**Arquitetura proposta (evolutiva em Curto e Médio Prazo)**:
- **Curto Prazo (Fases 1 e 2 — sem depender de release Mobile)**: bloqueio sincronizado em F5 XC + Apigee, Bot Defense/JA3 contra scripts, Allowlist OpenAPI + Quota por `merchantId` no Apigee, Kill-Switch de sessão (`jti` Denylist), filtro Zero Trust de Ownership (`sub ↔ merchantId`), *Cooling-Off* financeiro de 24h–48h pós-alteração cadastral/PIX e remoção de tokens de `localStorage` no Web.
- **Médio Prazo / Ideal (Fases 3 a 6)**: BFF Web com cookies `HttpOnly`, Step-Up MFA transacional assinado por operação, App Attestation + DPoP (RFC 9449) no Mobile e automação SOAR fim a fim.

| Componente / módulo | Responsabilidade | Alteração planejada | Interfaces / dependências |
|---------------------|------------------|---------------------|---------------------------|
| **F5 Distributed Cloud (F5 XC)** (`infra/f5xc/`) | WAF, Bot Defense, TLS Fingerprint (JA3/JA4), EDL de borda e entrega CDN c/ headers de segurança | Alterado | Recebe HTTPS público; encaminha ao Apigee via mTLS; consome feed EDL/SOAR |
| **Apigee Shared Flow Security** (`apigee/sharedflows/sec-pre-flow/`) | Allowlist OpenAPI, `VerifyJWT`, validação DPoP, consulta Denylist `jti`, `Quota`/`SpikeArrest` por `IP+sub+merchantId` e `JSONThreatProtection` | Novo / Alterado | Chamado no PreFlow de todos os API Proxies públicos; consulta Redis/KVM; mTLS com F5 XC e OpenShift |
| **BFF Web** (`web-bff/`) | Fluxo OAuth2 Auth Code + PKCE, guarda de tokens em Redis e sessão Web via cookie `__Host-session` (`HttpOnly; Secure; SameSite=Strict`) | Novo | Exposto via Apigee para o SPA Web; integra com IdP, Redis e APIs de negócio |
| **Frontend Web SPA** (`web-portal/`) | Interface do lojista sem tokens OAuth em storage acessível a JS; suporte a modal de Step-Up MFA e CSP estrita | Alterado | Consome exclusivamente o BFF via cookies `HttpOnly` + header CSRF |
| **App Mobile** (`mobile-app/`) | Geração de chave não exportável (Keystore/Secure Enclave), assinatura de header `DPoP` por request e coleta de token Play Integrity / App Attest | Alterado | Consome IdP e Apigee com `Authorization: DPoP <token>` + `DPoP: <proof>` |
| **IdP / Auth & Step-Up Service** (`auth-service/`) | Emissão de JWT curto (15 min), Refresh Token Rotation com detecção de reuso, validação de App Attestation, vínculo `cnf.jkt` (DPoP) e emissão de Step-Up Token | Alterado | Persiste sessões/Denylist no Redis; valida atestados com Google/Apple |
| **APIs de Negócio** (`gestao-service/`, `pix-service/`, `prepayment-service/`) | Revalidação Zero Trust do JWT, filtro BOLA (`sub ↔ merchantId`), exigência de Step-Up Token e motor de *Cooling-Off* (quarentena pós-mudança cadastral/PIX) | Alterado | Recebe chamadas via mTLS do Apigee/BFF; publica eventos de auditoria no Splunk |
| **Serviço de Upload Seguro** (`upload-service/`) | Validação de *magic bytes*, cota de upload, gravação isolada em bucket de quarentena e scan antimalware assíncrono | Alterado | Bucket S3 privado de quarentena + motor antivírus antes de liberar a consumidores |
| **Observabilidade & SOAR** (`siem-soar/`) | Correlação Splunk CIM + Dynatrace (`X-Request-Id`/`traceparent`) e playbooks automáticos de bloqueio de sessão e IP | Novo / Alterado | Consome logs de F5 XC, Apigee e Backend; aciona APIs do Redis, F5 XC e Apigee |

**Fluxos e contratos**:
- **Entrada Web**: `Browser --(Cookie HttpOnly + CSRF)--> F5 XC --(mTLS)--> Apigee --(mTLS)--> BFF --(Bearer interno + mTLS)--> Backend API`.
- **Entrada Mobile**: `App Mobile --(DPoP JWT + DPoP Proof)--> F5 XC --(mTLS)--> Apigee (valida JWT + cnf.jkt + Quota) --(mTLS)--> Backend API`.
- **Operações Críticas** (`POST /gestao/v1/user/update/contacts`, `POST /pix/v2/registerKey`, `POST /wsm/prepayments/...`): sem `X-Step-Up-Token` válido (vinculado ao hash da operação), retornam `403` com código padronizado `STEP_UP_REQUIRED`; mesmo após sucesso em alteração cadastral/PIX, o domínio registra flag `cooling_off_until = now + 48h`, retendo antecipações/liquidações automáticas para novo destino.
- **Erros padronizados**: formato único `{ code, message, details, traceId }`, sem stack trace, diferenciando `401`, `403`, `429` (`Retry-After`) e `504` (timeout de gateway em 5s).

**Aspectos transversais**:
- **Auth/AuthZ**: JWT curto (≤ 15 min), Refresh Token Rotation com invalidação de família em caso de reuso, validação obrigatória de ownership (`sub` autorizado para o `merchantId` alvo) em filtro centralizado no backend.
- **Dados sensíveis**: zero PAN/CVV/chaves secretas/PII em logs; documentos enviados vão para bucket privado criptografado (SSE-KMS) sem URL pública direta.
- **Resiliência (`GR-OPS-03` / padrões de integração)**: chamadas do Auth/Upload/Backend para Google/Apple Attestation, Redis e serviços externos configuradas com timeout explícito (≤ 2–5s), retry com backoff exponencial + jitter e circuit breaker; falha de cache de Denylist opera em modo seguro definido por criticidade da rota (leitura vs movimentação financeira).

**Compatibilidade e transição**:
- **Sem big-bang**: Fases 1 e 2 entram sem quebrar o SPA ou o App Mobile em produção.
- **Rollout seguro de Bot Defense, Quota e DPoP**: toda regra bloqueante nova entra primeiro em *Monitor/Shadow Mode* por 48h–72h (validando falsos positivos em telemetria real) antes de virar *Block/Enforce Mode*, exceto bloqueios óbvios (`Python-urllib`, `/actuator`, EDL de IPs confirmados), que entram direto em bloqueio.
- **Convivência Mobile**: durante a janela de atualização nas lojas, o Apigee aceita `Bearer` apenas para versões legadas ainda dentro da janela de suporte (sujeitas às travas rígidas de contexto/ASN e *Cooling-Off* da Fase 2) e exige `DPoP` obrigatório a partir da versão mínima do app até o *sunset* definitivo do `Bearer` puro.

**Decisões e alternativas**:
- **BFF com Cookie `HttpOnly` (escolhida para Web)** vs *DPoP no Browser via WebCrypto + IndexedDB*: BFF elimina completamente a superfície de acesso do JavaScript aos tokens OAuth e simplifica rotação/revogação server-side.
- **Quarentena Financeira (*Cooling-Off*) no Backend na Fase 2 (escolhida)** vs *aguardar apenas o Step-Up MFA na Fase 4*: a trava de negócio no backend entrega proteção financeira imediata em 1 sprint sem depender de telas novas no Web/App.
- **Validação dupla Gateway + Backend (escolhida)** vs *autenticação apenas no Apigee*: respeita Zero Trust e `GR-SEC-04`, impedindo impacto catastrófico em caso de erro de configuração de proxy ou movimentação lateral.

### Diagrama de Arquitetura

```mermaid
flowchart TB
    subgraph Z0["Zona 0 — Internet"]
        WEB["Browser Web<br/>(SPA + Cookie HttpOnly)"]
        MOB["App Mobile<br/>(PKCE + Attestation + DPoP)"]
        BOT["Script Automatizado / Atacante<br/>(Python-urllib, Replay, Probing)"]
    end

    subgraph TB1["Trust Boundary 1 — F5 Distributed Cloud (F5 XC)"]
        EDL["EDL Unificada & IP/ASN Blocklist"]
        WAF["WAF + Bot Defense + TLS JA3/JA4"]
        CDN["Assets Front + Headers CSP/HSTS/SRI"]
        DROP["Drop: /actuator/*, /admin/*, /swagger*"]
    end

    subgraph TB2["Trust Boundary 2 — Apigee API Gateway (mTLS Exclusivo)"]
        OAS["Allowlist OpenAPI (Catch-all 404)"]
        SEC["Shared Flow: VerifyJWT + DPoP + Denylist JTI"]
        QTA["Quota & SpikeArrest (IP + sub + merchantId)"]
    end

    subgraph TB3["Trust Boundary 3 — OpenShift / VPC Privada (mTLS Exclusivo)"]
        BFF["BFF Web (Cookie HttpOnly <-> OAuth2)"]
        IDP["Auth / IdP + Step-Up MFA"]
        REDIS[("Redis Sessão &<br/>Denylist JTI")]
        API["APIs Negócio (Gestão, PIX, Prepayment)<br/>Filtro BOLA (sub x merchantId) + Cooling-Off"]
        UPL["Upload Seguro (Magic Bytes + Antivírus)"]
        ACT["Actuator (:8081 Interno)"]
    end

    subgraph TB4["Trust Boundary 4 — Dados, SIEM e Automação SOAR"]
        DB[("DB Transacional")]
        S3[("Bucket Quarentena")]
        SIEM["Dynatrace + Splunk SIEM (CIM)"]
        SOAR["SOAR: Revoga JTI + Atualiza EDL F5/Apigee"]
    end

    WEB -->|TLS 1.3| EDL
    MOB -->|TLS 1.3 + DPoP| EDL
    BOT -.->|Bloqueado na Borda| EDL

    EDL --> WAF
    WAF --> CDN
    WAF --> DROP
    WAF -->|mTLS| OAS

    OAS --> SEC --> QTA
    SEC <--> REDIS

    QTA -->|mTLS Web| BFF
    BFF --> IDP
    BFF --> API
    QTA -->|mTLS Mobile| API
    QTA -->|mTLS Upload| UPL

    IDP <--> REDIS
    API --> DB
    UPL --> S3

    WAF -.-> SIEM
    QTA -.-> SIEM
    API -.-> SIEM
    SIEM --> SOAR
    SOAR -.-> EDL
    SOAR -.-> REDIS
```

**Delta arquitetural**:
- **Adicionados**: Shared Flow padronizado de segurança/cota por identidade no Apigee, `BFF Web`, cache de revogação rápida (`Denylist JTI`), validação `DPoP + App Attestation`, motor de *Cooling-Off* financeiro pós-alteração cadastral/PIX e loop fechado `SOAR → F5 XC + Apigee + Redis`.
- **Alterados**: proxies Apigee passam de roteamento amplo para allowlist estrita baseada em OpenAPI; APIs de negócio ganham filtro obrigatório de ownership multi-tenant e exigência de Step-Up Token; Actuator deixa de compartilhar a porta HTTP de negócio; SPA Web remove qualquer persistência local de tokens.
- **Removidos**: exposição pública direta (ou sem mTLS) de origens intermediárias, aceitação irrestrita de *User-Agents* de script e tokens de longa duração sem mecanismo de revogação imediata.

---

## Estrutura do Projeto

Como a solução abrange múltiplos repositórios da aplicação-alvo, a estrutura abaixo representa a organização recomendada em cada repositório afetado (além do artefato deste plano no repositório atual):

```text
onefiserv-flow-framework/
└── docs/plans/
    └── feature__vuln-flow_blindagem-seguranca-front-apigee-back-plan_v1.md  # novo — este plano versionado

edge-and-apigee-gateway/                                                     # repo alvo (Infra / Gateway)
├── f5xc/
│   ├── service-policies/edl-and-bot-defense.yaml                            # novo/alterado — EDL + JA3 + block paths
│   └── headers/security-headers-csp-hsts.yaml                               # novo — CSP, HSTS, X-Frame-Options
├── apigee/
│   ├── sharedflows/sec-zero-trust-preflow/                                  # novo — VerifyJWT, DPoP, Denylist, Quota, ThreatProtection
│   └── proxies/{gestao,pix,prepayments,salesforce-upload}/                  # alterado — Conditional Flows OpenAPI + catch-all 404
├── tests/contract/                                                          # novo — testes Apickli/OpenAPI de bloqueio e rate limit
└── docs/adr/0002-apigee-shared-flow-seguranca-e-rate-limit-identidade.md    # novo — ADR Gateway

merchant-backend-services/                                                   # repo alvo (Backend APIs + Auth)
├── src/main/java/.../security/
│   ├── TenantOwnershipFilter.java                                           # novo — valida sub x merchantId (Anti-BOLA)
│   ├── SessionContextAndDenylistFilter.java                                 # novo — checa jti revogado e drift ASN/plataforma
│   └── StepUpAuthenticationAspect.java                                      # novo — exige Step-Up Token em mutações críticas
├── src/main/java/.../domain/antifraud/
│   └── PayoutCoolingOffPolicyService.java                                   # novo — quarentena 24h-48h pós update contato/PIX
├── src/main/java/.../upload/
│   └── FileMagicBytesAndQuarantineValidator.java                            # novo — validação binária e envio p/ scan assíncrono
├── src/main/resources/
│   ├── application.yml                                                      # alterado — management.server.port=8081 isolado
│   └── openapi/                                                             # alterado — contratos 401/403/429 + header Step-Up
├── src/test/java/.../security/                                              # novo — testes unitários e integração (≥ 90%)
└── docs/
    ├── adr/0003-step-up-mfa-transacional-e-cooling-off-financeiro.md        # novo — ADR Step-Up e Cooling-Off
    ├── adr/0004-automacao-soar-edl-f5xc-apigee-revogacao-sessao.md          # novo — ADR Observabilidade/SOAR
    └── runbooks/ato-containment-runbook.md                                  # novo — Runbook operacional (GR-OPS-03)

merchant-web-and-bff/                                                        # repo alvo (Web SPA + BFF)
├── bff/
│   ├── src/auth/pkceSessionController.ts                                    # novo — OAuth2 PKCE + Cookie __Host-session HttpOnly
│   └── src/security/csrfAndProxyMiddleware.ts                               # novo — validação CSRF + injeção Bearer p/ Apigee
├── web/
│   ├── src/services/apiClient.ts                                            # alterado — remove localStorage; usa credentials: 'include'
│   └── src/features/step-up-mfa/                                            # novo — modal de confirmação transacional
└── docs/adr/0001-bff-cookies-httponly-e-dpop-mobile.md                      # novo — ADR BFF + DPoP

merchant-mobile-app/                                                         # repo alvo (Mobile Android/iOS/Flutter)
├── lib/security/
│   ├── app_attestation_service.dart                                         # novo — Play Integrity / App Attest
│   ├── dpop_key_manager.dart                                                # novo — chaves hardware Keystore / Secure Enclave
│   └── dpop_http_interceptor.dart                                           # novo — assina header DPoP por requisição
└── test/security/                                                           # novo — testes unitários dos interceptors/provas
```

**Decisão de estrutura**: separa claramente políticas de borda/gateway (`edge-and-apigee-gateway`), regras de domínio e filtros Zero Trust no servidor (`merchant-backend-services`), camada BFF desacoplada do bundle cliente (`merchant-web-and-bff`) e criptografia vinculada a hardware no aplicativo (`merchant-mobile-app`), permitindo implantar as Fases 1 e 2 imediatamente sem aguardar ciclos de loja mobile.

**Artefatos do plano**: plano persistido na sessão e versionado em `docs/plans/feature__vuln-flow_blindagem-seguranca-front-apigee-back-plan_v1.md` (repo `onefiserv-flow-framework`); ADRs, contratos OpenAPI e Runbook previstos nas respectivas fases nos repositórios-alvo.

---

## Controle de Complexidade

| Complexidade / desvio | Por que é necessário | Alternativa mais simples rejeitada e motivo | ADR / aprovação necessária |
|----------------------|----------------------|--------------------------------------------|----------------------------|
| Introdução de componente **BFF Web** dedicado | Único meio de usar cookies `HttpOnly; Secure; SameSite=Strict` mantendo APIs REST OAuth2 stateless para múltiplos canais | Guardar token em `sessionStorage` no SPA: reduz persistência, mas continua vulnerável a exfiltração imediata caso ocorra XSS | `ADR-0001` + validação `@fiserv-architect` / `@fiserv-security` |
| **DPoP (RFC 9449) + App Attestation** no Mobile | Impede matematicamente que um token capturado seja usado em scripts externos (`Python-urllib`) ou emuladores | Apenas bloquear `User-Agent` no WAF: atacante basta copiar a string de `User-Agent` do Android no script Python | `ADR-0001` + alinhamento com time Mobile e IdP |
| Convivência temporária `Bearer` (legado) + `DPoP` (novo) no Apigee | Usuários mobile não atualizam o app instantaneamente após publicação nas lojas | Corte abrupto exigindo DPoP no dia 1: derrubaria clientes legítimos em versões anteriores do app | Registrar janela de deprecação (máx. 2 releases, conf. `api-standards.md`) na `ADR-0001` |

---

## Fases de Implementação

### Fase 1 — Contenção Imediata na Borda e Gateway (24h a 72h | Curto Prazo — Onda 1)

**Objetivo e critérios de aceite atendidos**: CA-1 (fechamento de bypass e EDL sincronizada em F5 XC/Apigee), CA-2 (bloqueio de clientes automatizados e rotas administrativas), CA-3 (rate limiting granular por identidade no Apigee).
**Pré-requisitos**: nenhum — 100% configuração de borda, Apigee e rede, sem alterar código de Front/App/Backend.

1. Configurar espelhamento imediato da **EDL (External Dynamic List)** de IPs/ASNs hostis na *Service Policy* do **F5 XC** e em política `AccessControl` / KVM do **Apigee** (*paralelo com passo 2*).
2. Ativar no **F5 XC** regras de bloqueio para `User-Agent` de automação (`Python-urllib`, `python-requests`, `curl`, `Go-http-client`, `PostmanRuntime` ou ausente) + **Bot Defense / TLS Fingerprinting (JA3/JA4)** barrando discrepância entre `User-Agent` mobile e pilha TLS de script (*paralelo com passo 1*).
3. Configurar bloqueio explícito na borda e nos API Proxies do **Apigee** para `/actuator/**`, `/admin/**`, `/swagger*`, `/v3/api-docs/**` e `/internal/**`, convertendo o roteamento dos proxies públicos (`gestao`, `pix`, `prepayments`, `salesforce-upload`) em *Conditional Flows* estritos derivados da spec OpenAPI com *Default Flow* retornando `404` (*depende do levantamento das rotas ativas*).
4. Criar e anexar o Shared Flow `sec-zero-trust-preflow` no **Apigee** contendo: `VerifyJWT` (JWKS, `exp`, `iss`, `aud`), `JSONThreatProtection` (limites de profundidade/tamanho de payload) e políticas `SpikeArrest` + `Quota` compostas por `IP + sub + merchantId` extraídos do JWT:
   - Login / `forgot-password` / OTP: máx. 5 req / 15 min por IP e por conta;
   - `user/update/contacts`, `pix/v2/registerKey`, `automaticPrepayment`: máx. 3–5 req / hora por `merchantId`;
   - `anexar-arquivo` / `identity-confirmation/new`: máx. 10 req / hora por `merchantId` + limite estrito de body (*depende do passo 3*).
5. Validar e restringir regras de Firewall / Security Group / Ingress para garantir **mTLS exclusivo** `F5 XC → Apigee` e `Apigee → OpenShift/Backend`, eliminando qualquer acesso direto à origem (*paralelo com passo 4*).

**Arquivos a modificar (nos repositórios de Infra/Gateway)**
- `f5xc/service-policies/edl-and-bot-defense.yaml` — criar/atualizar políticas de EDL, JA3 e bloqueio de paths administrativos
- `apigee/sharedflows/sec-zero-trust-preflow/` — criar Shared Flow com `VerifyJWT`, `ExtractVariables`, `Quota`, `SpikeArrest` e `JSONThreatProtection`
- `apigee/proxies/{gestao,pix,prepayments,salesforce-upload}/proxies/default.xml` — vincular Shared Flow, declarar *Conditional Flows* OpenAPI e *catch-all* `404`

**Verificação**
- Executar suíte de testes de contrato/segurança contra homologação simulando: (a) chamada com `User-Agent: Python-urllib` → `403`; (b) `GET /actuator/env` → `404`/`403`; (c) 6ª chamada seguida a `forgot-password` ou `update/contacts` para o mesmo `merchantId` → `429 Too Many Requests` com header `Retry-After`; (d) tentativa de conexão direta ao IP/load balancer do backend fora do Apigee → conexão recusada/timeout.

---

### Fase 2 — Blindagem Tática no Backend, Sessão e Web (Sprints 1–2 | Curto Prazo — Onda 2)

**Objetivo e critérios de aceite atendidos**: CA-4 (Quarentena Financeira *Cooling-Off* ativa), CA-5 (Kill-Switch de sessão e TTL curto), CA-6 (eliminação de BOLA/IDOR, enumeração e isolamento do Actuator/Upload), CA-7 (remoção de tokens de `localStorage` + CSP no Web).
**Pré-requisitos**: Fase 1 concluída ou em andamento paralelo (independente de release Mobile).

1. Implementar `PayoutCoolingOffPolicyService` no backend de recebíveis/PIX: qualquer alteração em `update/contacts`, `pix/v2/registerKey` ou domicílio bancário grava janela de quarentena (`cooling_off_until = +48h`) para o `merchantId`, bloqueando `automaticPrepayment`/liquidação automática para novo destino, encaminhando para fila antifraude e enviando alerta *out-of-band* para o telefone/e-mail **anterior**.
2. Reduzir TTL do `access_token` no IdP para ≤ 15 min, implementar **Denylist `jti`/`sub`** em Redis/KVM consultada por `SessionContextAndDenylistFilter` (e pelo Apigee), revogar automaticamente todas as sessões ativas em troca de senha/contato e invalidar sessões cujo par `família de plataforma + ASN/país` mude abruptamente (*paralelo com passo 1*).
3. Implementar `TenantOwnershipFilter` nos microsserviços (`gestao`, `pix`, `prepayments`, `upload`) validando obrigatoriamente se o `sub` do JWT possui vínculo ativo com o `merchantId`/`CNPJ` da requisição (`403` + log de segurança em caso de divergência) e padronizar respostas/tempos constantes em `forgot-password`/criação de usuário para impedir enumeração (*paralelo com passo 1*).
4. Isolar o Spring Boot Actuator em porta interna exclusiva (`management.server.port=8081`, expondo apenas `/health/live` e `/health/ready` para probes do OpenShift) e implementar `FileMagicBytesAndQuarantineValidator` no serviço de upload (validação de assinatura binária real PDF/JPEG/PNG, UUID, bucket privado sem permissão de execução e scan antimalware assíncrono).
5. No Frontend Web (`web-portal`), remover imediatamente qualquer leitura/escrita de tokens em `localStorage` (mantendo em memória volátil até a entrada do BFF na Fase 3) e publicar headers `Content-Security-Policy` (sem `unsafe-eval`), `Strict-Transport-Security`, `X-Content-Type-Options: nosniff` e `X-Frame-Options: DENY` na entrega estática/F5 XC.

**Arquivos a modificar (nos repositórios Backend e Web)**
- `src/main/java/.../domain/antifraud/PayoutCoolingOffPolicyService.java` — criar regra de quarentena financeira de 24h–48h e disparo de notificação ao contato antigo
- `src/main/java/.../security/TenantOwnershipFilter.java` — criar validação Zero Trust `sub ↔ merchantId`
- `src/main/java/.../security/SessionContextAndDenylistFilter.java` — validar `jti` revogado e mudança anômala de contexto
- `src/main/java/.../upload/FileMagicBytesAndQuarantineValidator.java` — validar *magic bytes* e fluxo de quarentena S3
- `src/main/resources/application.yml` — isolar `management.server.port`
- `web/src/services/apiClient.ts` e `f5xc/headers/security-headers-csp-hsts.yaml` — eliminar `localStorage` e ativar CSP/HSTS

**Verificação**
- Testes unitários e de integração (`mvn test jacoco:report` / `npm test -- --coverage` com cobertura ≥ 90% no código novo):
  - Alterar contato ou chave PIX e chamar `automaticPrepayment` em seguida → bloqueado pela política de *Cooling-Off* + evento de notificação ao contato anterior emitido;
  - Chamar endpoint de `merchant B` com JWT válido de `merchant A` → `403 Forbidden` (teste negativo anti-BOLA);
  - Incluir `jti` na Denylist e repetir chamada → `401 Unauthorized` imediato;
  - Upload de executável/script renomeado para `.pdf` → `400/422` rejeitado por *magic bytes*;
  - Inspeção automatizada no browser: `window.localStorage` vazio de tokens + header `Content-Security-Policy` presente.

---

### Fase 3 — Arquitetura Ideal Web: BFF + Cookies `HttpOnly` + PKCE (Médio Prazo — Sprints 3–4)

**Objetivo e critérios de aceite atendidos**: CA-7 (zero tokens OAuth expostos ao browser; sessão Web com cookie `HttpOnly` e rotação de refresh token).
**Pré-requisitos**: Fase 2 concluída; ADR-0001 aprovada.

1. Documentar e aprovar `docs/adr/0001-bff-cookies-httponly-e-dpop-mobile.md` e `docs/adr/0002-apigee-shared-flow-seguranca-e-rate-limit-identidade.md`.
2. Implementar no `web-bff` o fluxo **OAuth2 Authorization Code + PKCE** com o IdP, armazenando `access_token` e `refresh_token` criptografados no Redis e emitindo ao browser apenas cookie `__Host-session` (`HttpOnly; Secure; SameSite=Strict; Path=/`) (*depende do passo 1*).
3. Implementar **Refresh Token Rotation** com detecção de reuso: se um refresh token já rotacionado for reapresentado, invalidar toda a família de sessão no Redis e gerar alerta de segurança (*depende do passo 2*).
4. Implementar proteção CSRF (*Double-Submit / Synchronizer Token* + verificação estrita de `Origin`) no `web-bff` e adaptar o `web-portal` para operar com `credentials: 'include'` sem manipulação de header `Authorization` no cliente (*depende do passo 2*).

**Arquivos a modificar**
- `docs/adr/0001-bff-cookies-httponly-e-dpop-mobile.md` e `docs/adr/0002-apigee-shared-flow-seguranca-e-rate-limit-identidade.md` — criar ADRs
- `bff/src/auth/pkceSessionController.ts` e `bff/src/security/csrfAndProxyMiddleware.ts` — implementar BFF, sessão Redis e proteção CSRF
- `web/src/services/apiClient.ts` — migrar chamadas do SPA para o BFF

**Verificação**
- Testes de integração (`Supertest`/Playwright): login completo sem nenhum JWT no DOM/Storage/JS memory acessível; requisição cross-site sem token CSRF → `403`; reuso forçado de refresh token antigo → invalidação completa da sessão (`401`).

---

### Fase 4 — Step-Up MFA Transacional Fim a Fim (Médio Prazo — Sprints 4–5)

**Objetivo e critérios de aceite atendidos**: CA-8 (operações sensíveis exigem prova MFA transacional de uso único vinculada ao payload).
**Pré-requisitos**: Fase 2 concluída (*Cooling-Off* já ativo).

1. Documentar e aprovar `docs/adr/0003-step-up-mfa-transacional-e-cooling-off-financeiro.md` e atualizar contratos OpenAPI (`openapi.yaml`) das rotas críticas com resposta `403 STEP_UP_REQUIRED` e header `X-Step-Up-Token`.
2. Implementar no `auth-service` o endpoint de desafio e emissão de **Step-Up Token** (`acr=step-up`, TTL 120s, uso único controlado via `jti` no Redis, vinculado ao hash SHA-256 da operação/destino — ex.: nova chave PIX ou novo telefone) (*depende do passo 1*).
3. Implementar `StepUpAuthenticationAspect` nos serviços de `gestao`, `pix` e `prepayments` exigindo e consumindo o Step-Up Token antes de efetivar mutações críticas (*depende do passo 2*).
4. Construir o componente visual de desafio Step-Up MFA/Biometria no `web-portal` e no `mobile-app` quando a API retornar `403 STEP_UP_REQUIRED` (*depende dos passos 1 e 2*).

**Arquivos a modificar**
- `docs/adr/0003-step-up-mfa-transacional-e-cooling-off-financeiro.md` — criar ADR
- `src/main/resources/openapi/*.yaml` — documentar contrato `STEP_UP_REQUIRED` (`GR-OPS-01`)
- `src/main/java/.../security/StepUpAuthenticationAspect.java` — validar escopo, hash de transação, TTL e uso único
- `web/src/features/step-up-mfa/` e módulo equivalente no `mobile-app` — fluxo UX de confirmação

**Verificação**
- Testes automatizados de integração: (a) chamada a `POST /pix/v2/registerKey` apenas com sessão normal → `403 STEP_UP_REQUIRED`; (b) chamada com Step-Up Token emitido para outra chave PIX (adulteração de payload) → `403`; (c) replay do mesmo Step-Up Token uma segunda vez → `401/403`; (d) fluxo íntegro → `200/201` mantendo a trava de *Cooling-Off* para novos destinos.

---

### Fase 5 — Arquitetura Ideal Mobile: App Attestation + DPoP RFC 9449 (Médio Prazo — Sprints 5–7)

**Objetivo e critérios de aceite atendidos**: CA-9 (tokens mobile vinculados ao hardware do dispositivo e emitidos somente para app íntegro).
**Pré-requisitos**: Fase 1 (Shared Flow Apigee) e ADR-0001 aprovadas.

1. Integrar `app_attestation_service` no `mobile-app` (Google Play Integrity API no Android + Apple App Attest no iOS) e validar o atestado criptográfico no `auth-service` antes de emitir tokens ou registrar chaves de dispositivo.
2. Implementar `dpop_key_manager` (par de chaves EC/RSA não exportável gerado no Android Keystore / iOS Secure Enclave) e `dpop_http_interceptor` assinando o header `DPoP` (`htm`, `htu`, `iat`, `jti`) em toda requisição HTTP (*depende do passo 1*).
3. Evoluir o `auth-service` para gravar o thumbprint `cnf.jkt` no JWT e evoluir o Shared Flow `sec-zero-trust-preflow` no Apigee para validar assinatura DPoP, correspondência com `cnf.jkt`, janela `iat` curta e unicidade do `jti` (*depende do passo 2*).
4. Executar rollout progressivo: ativar validação DPoP em *Shadow/Monitor Mode* no Apigee → publicar versão do App nas lojas → ativar *Enforce Mode* para versões novas → descontinuar `Bearer` puro no Mobile após janela formal de *sunset* (2 releases).

**Arquivos a modificar**
- `lib/security/app_attestation_service.dart`, `lib/security/dpop_key_manager.dart`, `lib/security/dpop_http_interceptor.dart` — implementação cliente Mobile
- `auth-service/` — validação Play Integrity / App Attest e binding `cnf.jkt`
- `apigee/sharedflows/sec-zero-trust-preflow/` — política de verificação DPoP e controle de modo *monitor/enforce*

**Verificação**
- Testes de segurança e integração: extrair um `access_token` válido emitido para o App Mobile e tentar reutilizá-lo via script `Python-urllib`/`curl` sem a chave privada do hardware → rejeitado no Apigee com `401 Unauthorized`; tentativa de login a partir de APK adulterado/emulador sem integridade → rejeitado pelo `auth-service`.

---

### Fase 6 — Observabilidade Splunk/Dynatrace, Automação SOAR e TechDocs (Contínuo / Sprints 2–6)

**Objetivo e critérios de aceite atendidos**: CA-10 (correlação fim a fim e contenção automática de sessão/IP em ≤ 60s; documentação e runbook completos).
**Pré-requisitos**: logs estruturados das Fases 1 e 2 disponíveis.

1. Padronizar propagação de `X-Request-Id` e `traceparent` (`F5 XC → Apigee → BFF → Backend`) + Dynatrace RUM no Frontend Web/Mobile, emitindo logs JSON single-line compatíveis com Splunk CIM (`event.category="security"`, `event.action`, `merchantId`, hash `jti` — zero PII/PCI conforme `GR-SEC-03` e `GR-OPS-07`).
2. Configurar alertas de *Kill Chain* no Splunk/SIEM e playbooks **SOAR** (`ADR-0004`):
   - Mesmo `jti`/sessão em múltiplos ASNs/`User-Agents` → revoga sessão no Redis automaticamente;
   - Sequência `update/contacts` + (`registerKey` ou `prepayment`) em curta janela → congela liquidação do merchant e alerta fraude;
   - Pico de `401`/`403`/`429` ou probing `/actuator` → publica IP simultaneamente nas EDLs do **F5 XC** e do **Apigee**.
3. Criar Runbook operacional `docs/runbooks/ato-containment-runbook.md` (`GR-OPS-03`) com procedimentos de diagnóstico, bloqueio/desbloqueio falso-positivo, liberação de quarentena e rollback, além de atualizar TechDocs e `catalog-info.yaml`.

**Arquivos a modificar**
- `docs/adr/0004-automacao-soar-edl-f5xc-apigee-revogacao-sessao.md` — criar ADR
- `docs/runbooks/ato-containment-runbook.md` — criar Runbook operacional
- Configurações de logger estruturado nos serviços Backend/BFF + políticas `MessageLogging` no Apigee

**Verificação**
- Executar hook `logging-standards-check.sh` e `openapi-validate.sh` verdes no CI; simular sequência de ataque em homologação e comprovar no Splunk/Dynatrace o trace correlacionado ponta a ponta e a revogação automática de `jti` + inserção em EDL em ≤ 60s, sem qualquer campo PII/PCI exposto nos logs.

---

### Fase Final — Validação DoD ⚠️ OBRIGATÓRIA

1. Concluídas as fases de implementação em cada repositório-alvo, invocar **obrigatoriamente**:
   ```text
   @fiserv-dod Valide o DoD desta tarefa: Blindagem de Segurança Front, Apigee e Back contra ATO
   ```
   Ou usar o botão **✅ Validate DoD** no agente `fiserv-plan`.
2. Aguardar decisão **APROVADO ✅** (cobrindo cobertura ≥ 90%, segurança `@fiserv-security`, resiliência `@fiserv-architect`, OpenAPI, code review `@fiserv-reviewer`, logging `@fiserv-logger` e TechDocs `@fiserv-techdocs`) — sem aprovação, a tarefa não está concluída.
3. Se **BLOQUEADO ❌**: corrigir os itens apontados e re-invocar `@fiserv-dod`.

---

## Rastreabilidade e Estratégia de Testes

| Requisito / critério de aceite | Fase / arquivos | Nível e cenário de teste | Comando / evidência esperada |
|-------------------------------|----------------|-------------------------|-----------------------------|
| **CA-1** Bloqueio de IP/EDL efetivo em F5 XC e Apigee e zero bypass de origem | Fase 1 — `f5xc/`, `apigee/` | Teste de infraestrutura/rede em staging | IP em EDL recebe `403` tanto via F5 XC quanto Apigee; acesso direto ao backend falha |
| **CA-2** Scripts (`Python-urllib`) e rotas `/actuator`/`/admin` bloqueados na borda | Fase 1 — `f5xc/`, `apigee/proxies/` | Teste automatizado de contrato/segurança | `403` para script/JA3 inválido e `404` para rotas fora da spec OpenAPI |
| **CA-3** Rate limit granular por `IP + sub + merchantId` ativo nas rotas críticas | Fase 1 — `sec-zero-trust-preflow` | Teste de carga/abuso controlado em staging | `429 Too Many Requests` + `Retry-After` ao exceder limiar por merchant |
| **CA-4** Quarentena (*Cooling-Off* 24h–48h) impede liquidação/prepayment pós-troca cadastral/PIX | Fase 2 — `PayoutCoolingOffPolicyService` | Unitário + Integração | `mvn test jacoco:report` (≥ 90%) + antecipação retida e alerta enviado ao contato antigo |
| **CA-5** Sessão comprometida revogada em ≤ 60s via Denylist `jti` e TTL ≤ 15 min | Fase 2 — `SessionContextAndDenylistFilter` | Unitário + Integração com Redis/Apigee | Token revogado ou com drift de contexto retorna `401` imediatamente |
| **CA-6** Proteção anti-BOLA (`sub ↔ merchantId`), anti-enumeração e upload seguro | Fase 2 — `TenantOwnershipFilter`, `FileMagicBytesAndQuarantineValidator` | Unitário + Integração (casos positivos e negativos) | Acesso cross-tenant retorna `403`; arquivo forjado rejeitado por *magic bytes* |
| **CA-7** Zero tokens OAuth em `localStorage`/JS via BFF + Cookie `HttpOnly` + CSP | Fases 2 e 3 — `web-bff/`, `web-portal/` | Integração + E2E Playwright + Scan CSP | `npm test -- --coverage` (≥ 90%); storage limpo; cookie `__Host-session` `HttpOnly` |
| **CA-8** Step-Up MFA de uso único exigido para contato, PIX e antecipação | Fase 4 — `StepUpAuthenticationAspect` | Unitário + Integração + Contrato OpenAPI | Sem Step-Up ou com payload divergente → `403 STEP_UP_REQUIRED`; `openapi-validate.sh` verde |
| **CA-9** Token mobile inútil fora do aparelho (DPoP + App Attestation) | Fase 5 — `mobile-app/`, `auth-service/`, `apigee/` | Unitário + E2E de segurança (replay test) | Replay do token mobile via script externo falha com `401` no Apigee |
| **CA-10** Correlação Splunk/Dynatrace sem PII e resposta automática SOAR + Runbook | Fase 6 — loggers, SIEM/SOAR, `docs/runbooks/` | Validação de schema de log + simulação de incidente | `logging-standards-check.sh` verde; zero PII; contenção automática registrada |

---

## Definition of Done (DoD)

| # | Critério | Aplicável? | Como verificar |
|---|----------|------------|----------------|
| 1 | Cobertura ≥ 90% | ✅ nos repos de código (Backend, BFF, Web, Mobile) | `mvn test jacoco:report` / `npm test -- --coverage` / `flutter test --coverage` — delta e global ≥ 90% |
| 2 | Segurança | ✅ sempre (Risco 🔴 Crítico) | `@fiserv-security` — GR-SEC-01..07 + Fortify SAST/SCA zero findings C/H/M + SBOM CycloneDX |
| 3 | Resiliência | ✅ | `@fiserv-architect` — timeouts explícitos (≤ 5s), retry c/ backoff e circuit breaker em IdP, Redis, Attestation e backends |
| 4 | OpenAPI | ✅ | `openapi-validate.sh` verde + 100% de paridade entre spec OpenAPI e *Conditional Flows* do Apigee |
| 5 | Code Review | ✅ sempre (2 aprovações p/ mudança crítica) | `@fiserv-reviewer` — zero `[BLOCKING]` + dupla aprovação humana (`GR-QUA-04`) |
| 6 | Logging Estruturado | ✅ | `@fiserv-logger` — JSON single-line Splunk CIM (`event.category="security"`), `traceId`/`dt.trace_id` e zero PII/PCI |
| 7 | TechDocs | ✅ sempre | `@fiserv-techdocs` — 4 ADRs, `docs/security-hardening/README.md`, Runbook de ATO e `catalog-info.yaml` atualizados |

> ⚠️ **Gate obrigatório**: ao concluir as fases em cada repositório, execute a **Fase Final — Validação DoD** acima ou use o botão **✅ Validate DoD**.
> A tarefa **NÃO está concluída** sem aprovação **APROVADO ✅** do `fiserv-dod`.

---

## TechDocs

**Feature slug**: `security-hardening-ato`
**O que documentar**:
- Topologia `F5 XC → Apigee → BFF/Backend` e matriz de fronteiras de confiança (mTLS, EDL, Bot Defense)
- Catálogo de limites (`Quota`/`SpikeArrest`), regras de *Cooling-Off* financeiro e endpoints sujeitos a Step-Up MFA
- Fluxo de sessão Web (BFF + Cookie `HttpOnly`) e Mobile (App Attestation + DPoP RFC 9449)
- Runbook operacional de resposta a campanhas de ATO (como bloquear/desbloquear `jti`, `merchantId` ou IP e como auditar no Splunk/Dynatrace)

**Arquivo principal**: `docs/security-hardening-ato/README.md` e `docs/runbooks/ato-containment-runbook.md` (nos repositórios-alvo)
**Atualizar também**: `docs/adr/0001..0004-*.md`, `docs/index.md`, `mkdocs.yml` e `catalog-info.yaml`

> Após a implementação: **📄 Generate TechDocs** (botão acima)

---

## Riscos e Guardrails

| Item | Detalhe |
|------|---------|
| Guardrails aplicáveis | `GR-SEC-01`, `GR-SEC-02`, `GR-SEC-03`, `GR-SEC-04`, `GR-SEC-05`, `GR-SEC-06`, `GR-QUA-01`, `GR-QUA-04`, `GR-OPS-01`, `GR-OPS-02`, `GR-OPS-03`, `GR-OPS-04`, `GR-OPS-07` |
| ADR necessário | Sim — 4 ADRs cobrindo BFF/DPoP, Shared Flow Apigee, Step-Up/Cooling-Off e Automação SOAR |
| Escalação | `@fiserv-architect` (já validado no desenho) + `@fiserv-security` + DevSecOps/SOC obrigatórios antes de produção (Risco 🔴 Crítico) |
| SLO impact | Baixo a Médio — mitigado por cache local de JWKS, lookup sub-milissegundo em Redis/KVM e rollout inicial em *Shadow/Monitor Mode* |
| Risco: falso positivo em Bot Defense/JA3 ou Rate Limit bloqueando lojista legítimo | Mitigação: ativar regras novas (exceto `Python-urllib` e `/actuator`) em *Monitor Mode* por 48h–72h com métricas por `merchantId` e chave de bypass controlada no Runbook |
| Risco: indisponibilidade do Redis impactar validação de Denylist `jti` ou BFF | Mitigação: Redis em alta disponibilidade (Cluster/Sentinel), timeout curto (≤ 200ms) + circuit breaker; em falha de cache, permitir leitura não sensível e bloquear apenas mutações financeiras críticas (*fail-closed* seletivo) |
| Risco: clientes mobile em versões antigas sem DPoP | Mitigação: janela de convivência controlada por versão mínima do app no Apigee, mantendo *Cooling-Off* (Fase 2) e Quota rígida para todas as versões até o *sunset* |
| Observação de pre-flight | Hooks de telemetria 1Flow verificados e íntegros (`applicable=true, ok=true`) no repositório atual |

---

## Fluxo SDLC desta Tarefa

```text
fiserv-plan (este plano)
  ↓ 🔒 Security Pre-flight  [OBRIGATÓRIO — risco 🔴 Crítico]
fiserv-security (validação dos contratos, políticas Apigee, BFF e regras anti-BOLA antes/durante implementação)
  ↓ ▶ Start Implementation  (nos repositórios-alvo: Fases 1 e 2 imediatas → Fases 3 a 6 evolutivas)
fiserv-implementation
  ↓ ✅ Validate DoD
fiserv-dod  →  fiserv-tester → fiserv-security → fiserv-architect → fiserv-reviewer → fiserv-logger → fiserv-techdocs
  ↓ 🚀 Release Check
fiserv-release
```

---

## Decisões e Escopo

- **Incluído**: contenção imediata em F5 XC e Apigee (Fase 1), blindagem tática de backend/sessão/*Cooling-Off*/upload/Web sem depender de lojas mobile (Fase 2), arquitetura alvo definitiva com BFF Web (Fase 3), Step-Up MFA transacional (Fase 4), App Attestation + DPoP Mobile (Fase 5) e observabilidade/automação SOAR + ADRs/Runbook (Fase 6).
- **Excluído deliberadamente**: resposta forense/operacional ao caso individual já em andamento no SOC (congelamento manual de conta específica, contato comercial com o lojista afetado) e alterações neste repositório `onefiserv-flow-framework` além do registro deste plano de referência.
- **Suposições**: (1) a aplicação-alvo já possui F5 XC à frente do Apigee e um IdP corporativo compatível com OAuth2/OIDC; (2) os caminhos de pacotes/diretórios dos repositórios-alvo serão mapeados 1:1 para os nomes reais ao abrir cada repositório com o 1Flow; (3) os limiares numéricos de `Quota` e janela de *Cooling-Off* (24h–48h) serão calibrados com Negócio/Prevenção a Fraudes antes de entrar em modo bloqueante.
