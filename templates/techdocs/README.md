# Templates: TechDocs (README, Feature Doc, Arquitetura, Index, catalog-info.yml)

## O que é este template

Conjunto de templates usados pelo agente `fiserv-techdocs` para gerar/atualizar documentação técnica estruturada. Extraído do corpo do agente para reduzir a carga condicional de contexto quando `@fiserv-techdocs` está ativo — o agente referencia este arquivo em vez de embutir os templates inline.

Para o template de ADR, ver [templates/adr/README.md](../adr/README.md) — não duplicado aqui.

---

## Arquivo: `readme-projeto-template.md`

```markdown
![ReadMe](https://img.shields.io/badge/ReadMe-018EF5?logo=readme&logoColor=fff)

# {Nome do Projeto}

{Descrição objetiva do que o projeto faz — máximo 3 linhas}

## Tecnologias

{Badges gerados dinamicamente conforme stack detectada — exemplos abaixo}

<!-- Java/Maven -->
![Java 21](https://img.shields.io/badge/Java%2021-%23ED8B00.svg?logo=openjdk&logoColor=white)
![Spring Boot](https://img.shields.io/badge/Spring%20Boot%203-6DB33F?logo=springboot&logoColor=fff)
![Maven](https://img.shields.io/badge/Maven-c5203a)

<!-- Node.js/TypeScript -->
![Node.js](https://img.shields.io/badge/Node.js-339933?logo=nodedotjs&logoColor=fff)
![TypeScript](https://img.shields.io/badge/TypeScript-3178C6?logo=typescript&logoColor=fff)

<!-- Python -->
![Python](https://img.shields.io/badge/Python-3776AB?logo=python&logoColor=fff)
![FastAPI](https://img.shields.io/badge/FastAPI-009688?logo=fastapi&logoColor=fff)

<!-- Go -->
![Go](https://img.shields.io/badge/Go-00ADD8?logo=go&logoColor=fff)

<!-- .NET -->
![.NET](https://img.shields.io/badge/.NET-512BD4?logo=dotnet&logoColor=fff)
![C#](https://img.shields.io/badge/C%23-239120?logo=csharp&logoColor=fff)

<!-- Dart/Flutter -->
![Flutter](https://img.shields.io/badge/Flutter-02569B?logo=flutter&logoColor=fff)
![Dart](https://img.shields.io/badge/Dart-0175C2?logo=dart&logoColor=fff)

## Arquitetura

{Breve descrição da arquitetura — máximo 3 frases}

```mermaid
graph TD
    Client(["Cliente / Frontend"])
    API["API / Backend"]
    DB[("Banco de Dados")]
    External["Serviço Externo"]

    Client -->|HTTP / WS| API
    API -->|Persistência| DB
    API -->|REST / gRPC| External
```

> Diagrama detalhado: [docs/architecture/README.md](./docs/architecture/README.md)

## Pré-requisitos

| Ferramenta | Versão mínima |
|-----------|--------------|
| {runtime detectado} | {versão} |
| {build tool detectado} | {versão} |

## Como executar localmente

{Comandos adaptados à stack detectada}

```bash
# Java/Maven
mvn clean package -DskipTests && mvn spring-boot:run

# Node.js
npm install && npm run dev

# Python
pip install -r requirements.txt && python -m uvicorn main:app --reload

# Go
go mod download && go run ./cmd/...

# .NET
dotnet restore && dotnet run

# Flutter
flutter pub get && flutter run
```

## Variáveis de ambiente

| Variável | Descrição | Obrigatória | Default |
|----------|-----------|-------------|---------|
| `VAR_NAME` | Descrição | Sim | — |

## Endpoints principais

| Método | Path | Descrição | Auth |
|--------|------|-----------|------|
| GET | /health | Health check | — |

## Documentação

- [TechDocs Index](./docs/index.md)
- [Arquitetura](./docs/architecture/README.md)
```

---

## Arquivo: `techdoc-feature-template.md` (`docs/{slug}/README.md`)

```markdown
# {Nome da Feature}

## Propósito
[O que faz, qual problema resolve, qual domínio atende]

## Como funciona
[Fluxo técnico em prosa — sem código, com referências a arquivos e funções-chave]

## Arquitetura

> ⚠️ **Esta seção é obrigatória.** Inclua ao menos um diagrama Mermaid representando o fluxo principal.

### Diagrama de componentes

```mermaid
graph TD
    A["Componente A"] --> B["Componente B"]
    B --> C[("Banco / Fila")]
    B --> D["Serviço Externo"]
```

### Diagrama de sequência (fluxo principal)

```mermaid
sequenceDiagram
    actor User
    participant API
    participant Service
    participant Repository
    participant External

    User->>API: POST /api/...
    API->>Service: process(request)
    Service->>Repository: save(entity)
    Service->>External: call(data)
    External-->>Service: response
    Service-->>API: result
    API-->>User: 201 Created
```

## Endpoints REST novos ou alterados
| Método | Path | Descrição | Auth | Response |
|--------|------|-----------|------|----------|
| POST | /api/... | ... | Bearer | 201 / 400 |

## Regras de negócio

> Se este Component pertence a um APM com `docs/context/` (link no `AGENTS.md` do repositório), **não crie um novo ID aqui**: liste as RN afetadas por esta feature e aponte para a jornada correspondente — a definição completa fica no contexto do APM (atualizado via `fiserv-context-discovery`, `Foco: regras`). Sem APM associado, use o cartão abaixo com IDs locais da feature. Formato completo: `.github/skills/business-rules-extraction/SKILL.md`.

| RN | Nome | Tipo | Criticidade | Confiança | Rastreabilidade técnica |
|---|---|---|---|---|---|
| RN-{NNN} | {nome} | {tipo} | {criticidade} | `[C\|I\|X\|O]` | `{Classe}#{método} — {arquivo}:{linha}` |

### Em linguagem de negócio
{1 a 3 frases por regra nova/alterada, sem jargão técnico}

### Condições e resultado
| Condição | Resultado | Código/mensagem |
|---|---|---|
| {condição} | {resultado} | {código/mensagem, se houver} |

## Variáveis de ambiente
| Variável | Descrição | Obrigatória | Default |
|----------|-----------|-------------|---------|
| `VAR_NAME` | ... | Sim | — |

## Dependências externas
[Serviços, bancos, filas, APIs externas usadas por esta feature]

## Estrutura de dados principal
[Entidades / tabelas / schemas criados ou alterados — descrever campos críticos]

## Observabilidade
- **Logs**: [eventos emitidos, padrão GR-OPS-07 quando aplicável]
- **Health impact**: [afeta algum health check?]
- **SLO risk**: [baixo / médio / alto]

## Runbook
### Problema: {Sintoma comum}
**Causa provável**: ...
**Diagnose**: ...
**Remediação**: ...

## ADRs relacionadas
- [ADR-NNNN: Título](../../adr/NNNN-titulo.md)

## Changelog
- `YYYY-MM-DD` — [versão] — criação / alteração
```

---

## Arquivo: `arquitetura-doc-template.md` (`docs/architecture/README.md`)

Documento **sempre criado** (ou atualizado). Adapte as camadas à stack do projeto.

```markdown
# Arquitetura — {Nome do Projeto}

## Visão geral

{Breve descrição do estilo arquitetural: monolito modular, microsserviços, event-driven, etc.}

## Diagrama de componentes (C4 — nível 2)

```mermaid
graph TD
    subgraph "Sistema {Nome}"
        API["API Layer"]
        SVC["Service / Business Layer"]
        REPO["Data / Persistence Layer"]
    end

    Client(["Frontend / Consumer"])
    DB[("Banco de Dados")]
    EXT["Serviços Externos"]

    Client -->|"REST / gRPC / WS"| API
    API --> SVC
    SVC --> REPO
    REPO --> DB
    SVC --> EXT
```

## Camadas e responsabilidades

| Camada | Localização | Responsabilidade |
|--------|-------------|------------------|
| API | `{pasta}` | Receber requisições, validar input |
| Negócio | `{pasta}` | Orquestrar lógica de domínio |
| Dados | `{pasta}` | Persistência / acesso a dados |

## Decisões arquiteturais

- [ADRs](../adr/)

## Changelog

- `YYYY-MM-DD` — criação inicial
```

---

## Arquivo: `index-template.md` (`docs/index.md`)

```markdown
# TechDocs Index

| Feature | Slug | Data | Autor |
|---------|------|------|-------|
| [Nome da Feature](./slug/README.md) | `slug` | YYYY-MM-DD | AI SDLC |
```

### Bloco "Como ler as regras de negócio" — apenas quando o repositório tem `docs/context/journeys/`

Incluir em `docs/index.md`, acima ou abaixo da tabela de features, **sem alterar o conteúdo de `docs/context/`** — apenas linkar:

```markdown
## Como ler as regras de negócio

Este TechDocs documenta o comportamento de negócio em duas camadas:
- **Resumo executivo** no início de cada [jornada](context/journeys.md) — leitura sem jargão técnico.
- **Rastreabilidade técnica** (`arquivo:linha`) dentro de cada regra, para quem vai alterar o código.

Legenda de confiança: `[C]` confirmada (≥2 fontes) · `[I]` inferida (apenas código) · `[X]` conflitante (fontes divergem) · `[O]` órfã (sem requisito correspondente).

- [Jornadas](context/journeys.md) — índice de fluxos ponta a ponta
- [Catálogo de regras de negócio](context/business-rules.md) — índice por tipo, criticidade e bandeira
- [Regras críticas (financeiras/regulatórias)](context/business-rules.md#regras-criticas-financeirasregulatorias)
```

### Navegação de jornadas/regras no `mkdocs.yml` — apenas quando o repositório tem `docs/context/journeys/`

Adicionar (ou atualizar) a seção `nav` do `mkdocs.yml` do repositório do APM:

```yaml
nav:
  - "Contexto":
      - "Visão e Fronteiras": context/overview.md
      - "Jornadas":
          - "Índice de jornadas": context/journeys.md
          - "JRN-001 — {título do H1}": context/journeys/JRN-001-{slug}.md
          - "JRN-002 — {título do H1}": context/journeys/JRN-002-{slug}.md
          # ...uma subentrada por arquivo em docs/context/journeys/, em ordem crescente de JRN
      - "Regras de negócio (catálogo)": context/business-rules.md
      # ...demais entradas existentes de Domínios/Integrações/Dados/Glossário/Decisões/Dúvidas
```

Cada jornada aparece como item próprio abaixo de "Jornadas" — nunca apenas o índice. Jornada nova = nova subentrada acrescentada ao grupo, sem reordenar as existentes.

---

## Templates: `catalog-info.yml` (Backstage)

O arquivo deve ter sempre esta ordem de entidades: `System` → `Component` → `API` → `Resource(s)`.

### Template: System

```yaml
# =======================================================================
# SYSTEM — {Nome do Domínio}
# =======================================================================
---
apiVersion: backstage.io/v1alpha1
kind: System
metadata:
  name: {apm-id ou slug do domínio}
  title: {Título legível}
  description: |
    {Descrição do que este sistema representa no domínio de negócio.}
  annotations:
    backstage.io/source-location: url:{gitlab-url}/-/blob/main/catalog-info.yml
  tags:
    - {stack}        # ex: java, nodejs, python, go, dotnet, flutter
    - {framework}    # ex: spring-boot, express, fastapi, gin, aspnet
    - {domínio}      # ex: payments, sdlc, auth, notifications
spec:
  owner: {squad ou grupo}
  domain: {domínio de negócio}
```

### Template: Component

```yaml
# =======================================================================
# COMPONENT — {Nome do Serviço}
# =======================================================================
---
apiVersion: backstage.io/v1alpha1
kind: Component
metadata:
  name: {slug do componente}         # ex: payment-service
  title: {Título legível}
  description: |
    {Descrição técnica do componente. Stack, propósito, capacidades principais.}
  annotations:
    # --- TechDocs ---
    backstage.io/techdocs-ref: url:{gitlab-url-raiz-sem-tree}
    # --- Código-fonte ---
    backstage.io/source-location: url:{gitlab-url}/-/blob/main/catalog-info.yml
    # --- GitLab ---
    gitlab.com/project-slug: {gitlab-namespace/projeto}
    backstage.io/view-url: {gitlab-url}
    backstage.io/edit-url: {gitlab-url}/-/edit/main/catalog-info.yml
    # --- Kubernetes / OpenShift (se aplicável) ---
    backstage.io/kubernetes-id: {slug}
    backstage.io/kubernetes-namespace: {namespace}
    backstage.io/kubernetes-label-selector: app={slug}
    # --- Metadados da aplicação ---
    app.version: "{versão lida do manifesto}"
    # Java/Maven:
    maven/group-id: {groupId}
    maven/artifact-id: {artifactId}
    # Node.js:
    # npm/package-name: {name do package.json}
    # Python:
    # python/package-name: {name do pyproject.toml}
  labels:
    app: {slug}
    stack: {stack}         # java | nodejs | python | go | dotnet | dart
    framework: {framework}
    apm: {apm-id}
  tags:
    - {stack}
    - {framework}
    - {domínio}
    - {outros relevantes}
  links:
    - url: {url-producao}
      title: Aplicação (Produção)
      icon: web
    - url: {url-health}
      title: Health Check
      icon: dashboard
    - url: {url-gitlab}
      title: Repositório GitLab
      icon: code
    - url: {url-pipeline}
      title: CI/CD Pipeline
      icon: pipeline
    - url: {url-changelog}
      title: Changelog
      icon: docs
spec:
  type: service         # service | website | library | documentation
  lifecycle: production # experimental | development | staging | production | deprecated
  owner: {squad}
  system: {system-name}
  providesApis:
    - {api-name}        # remover se não houver API pública
  dependsOn:
    - Resource:{recurso-1}
    - Resource:{recurso-2}
    # Formato: Resource:{nome} | Component:{nome} | API:{nome}
```

### Template: API

```yaml
# =======================================================================
# API — {Nome da API}
# =======================================================================
---
apiVersion: backstage.io/v1alpha1
kind: API
metadata:
  name: {slug-da-api}
  title: {Título legível}
  description: |
    {Descrição da API: número de endpoints, grupos, autenticação, base path.}
  annotations:
    backstage.io/source-location: url:{gitlab-url}/-/blob/main/catalog-info.yml
    gitlab.com/project-slug: {gitlab-namespace/projeto}
  tags:
    - rest            # rest | grpc | graphql | asyncapi | soap
    - openapi
    - {auth-type}     # jwt | oauth2 | api-key | none
  links:
    - url: {url-openapi-json}
      title: OpenAPI JSON — Produção
      icon: api
    - url: {url-swagger}
      title: Swagger UI — Produção
      icon: catalog
spec:
  type: openapi       # openapi | grpc | graphql | asyncapi | soap
  lifecycle: production
  owner: {squad}
  system: {system-name}
  definition:
    $text: {url-openapi-json}
    # Alternativa inline para APIs sem URL pública:
    # $yaml: specs/{arquivo}.yaml
```

### Template: Resource (dependência externa)

```yaml
# =======================================================================
# RESOURCE — {Nome do Recurso}
# =======================================================================
---
apiVersion: backstage.io/v1alpha1
kind: Resource
metadata:
  name: {slug-do-recurso}
  title: {Título legível}
  description: |
    {O que é este recurso e como é usado pelo componente.
    Inclua: host/endpoint, autenticação, tabelas/tópicos principais.}
  tags:
    - {tipo}          # database | message-broker | ai-service | storage | cache | service
    - {tecnologia}    # oracle | postgres | mysql | kafka | rabbitmq | redis | s3 | etc.
spec:
  type: {tipo}        # database | message-broker | ai-service | storage | cache | service | knowledge-base
  lifecycle: production
  owner: {squad ou equipe externa}
  system: {system-name}   # omitir se o recurso for compartilhado entre sistemas
```
