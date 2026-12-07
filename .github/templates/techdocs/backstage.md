# Catálogo Backstage

## Backstage — Atualização do `catalog-info.yml`

**Esta etapa é obrigatória** sempre que houver mudança em: versão do projeto, dependências externas, endpoints/APIs, lifecycle, ou tecnologias usadas.

### Regras de atualização do catalog-info.yml

| O que mudou no código | O que atualizar no catalog-info.yml |
|-----------------------|-------------------------------------|
| Versão bumped (`pom.xml`, `package.json`, etc.) | `annotations["app.version"]` no Component |
| Nova dependência externa (banco, API, broker, serviço) | Adicionar novo bloco `Resource` + adicionar em `spec.dependsOn` do Component |
| Dependência externa removida | Remover bloco `Resource` correspondente + remover de `spec.dependsOn` |
| Novo grupo de endpoints REST | Atualizar `description` no `API` kind + atualizar `spec.definition` se necessário |
| Nova tecnologia/framework adicionado | Adicionar tag no `Component` e no `System` |
| Mudança de lifecycle (dev → staging → production) | Atualizar `spec.lifecycle` em Component e API |
| Novo serviço criado (projeto novo) | Criar entradas completas: System + Component + API + Resources |
| Mudança de owner / squad | Atualizar `spec.owner` em todas as entidades |
| **Novo package PL/SQL criado** | Adicionar tag `plsql`, atualizar `description` do Component com contagem de packages |
| **Novo DB Link utilizado** | Adicionar bloco `Resource` type `database` com descrição do DB Link |
| **Nova tabela/objeto criado** | Atualizar `description` do Resource database com inventário atualizado |
| **Novo consumo de API de outro Component do mesmo System** (Feign/HTTP/gRPC client) | Adicionar `spec.consumesApis` no Component consumidor referenciando a API provedora |
| **Endpoint novo, alterado ou removido que é consumido por outro Component do domínio** | Atualizar `docs/endpoints/README.md` do Component provedor (matriz endpoint × consumidores × dependências) — ver seção "Mapeamento de endpoints para análise de impacto" |

### Estrutura canônica do `catalog-info.yml`

O arquivo deve ter sempre esta ordem de entidades:

```
1. System        — agrupa todos os componentes do domínio
2. Component     — o serviço/aplicação em si
3. API           — contrato(s) público(s) do serviço (se houver)
4. Resource(s)   — dependências externas (um bloco por dependência)
```

#### Template: System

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
    - {stack}        # ex: java, nodejs, python, go, dotnet, flutter, plsql
    - {framework}    # ex: spring-boot, express, fastapi, gin, aspnet, oracle-db
    - {domínio}      # ex: payments, sdlc, auth, notifications
spec:
  owner: {squad ou grupo}
  domain: {domínio de negócio}
```

#### Template: Component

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
    # Para PL/SQL, incluir:
    # Contém {N} packages Oracle PL/SQL organizados em src/package_spec/ e src/package_body/.
    # Schema: {SCHEMA_NAME}. Packages principais: PKG_X, PKG_Y, PKG_Z.
  annotations:
    # --- TechDocs ---
    # Sempre aponta para a branch default (main/master); nunca qualificar com a branch de feature atual (ver seção de consistência de branch acima)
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
    # Oracle PL/SQL:
    oracle/schema: {SCHEMA_NAME}
    oracle/package-count: "{N}"
  labels:
    app: {slug}
    stack: {stack}         # java | nodejs | python | go | dotnet | dart | plsql
    framework: {framework}
    apm: {apm-id}
  tags:
    - {stack}
    - {framework}
    - {domínio}
    - {outros relevantes}
    # Para PL/SQL:
    - plsql
    - oracle
    - database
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
  type: service         # service | website | library | documentation | database-package
  lifecycle: production # experimental | development | staging | production | deprecated
  owner: {squad}
  system: {system-name}
  providesApis:
    - {api-name}        # remover se não houver API pública
  consumesApis:
    - {api-name-de-outro-component}   # toda API de outro Component do mesmo System chamada via Feign/HTTP/gRPC — remover se não houver consumo interno; habilita a aba "Consumers" da API provedora no Backstage
  dependsOn:
    - Resource:{recurso-1}
    - Resource:{recurso-2}
    # Formato: Resource:{nome} | Component:{nome} | API:{nome}
```

#### Template: API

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

#### Template: Resource (dependência externa)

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
    # Para Oracle Database:
    # Oracle Database {versão}. Schema: {SCHEMA}.
    # Tabelas principais: {lista}. Sequences: {lista}.
    # DB Links: {lista, se houver}.
  tags:
    - {tipo}          # database | message-broker | ai-service | storage | cache | service
    - {tecnologia}    # oracle | postgres | mysql | kafka | rabbitmq | redis | s3 | etc.
spec:
  type: {tipo}        # database | message-broker | ai-service | storage | cache | service | knowledge-base
  lifecycle: production
  owner: {squad ou equipe externa}
  system: {system-name}   # omitir se o recurso for compartilhado entre sistemas
```

### Como detectar e atualizar o `catalog-info.yml`

1. **Verificar se o arquivo existe** na raiz do projeto
   - Se não existir: criar do zero usando os templates acima, detectando a stack pelo manifesto
   - Se existir: ler e atualizar apenas as seções afetadas pela mudança

2. **Não recriar o arquivo inteiro** se já existir — atualizar cirurgicamente os campos afetados

3. **Validar estrutura** antes de salvar:
   - Todo `Component.spec.dependsOn` referencia um `Resource` ou `Component` existente no arquivo
   - Todo `Component.spec.providesApis` referencia uma `API` existente no arquivo
   - `apiVersion` deve ser `backstage.io/v1alpha1` em todas as entidades
   - `kind` deve ser exatamente: `System`, `Component`, `API`, ou `Resource`
   - `metadata.name` deve ser kebab-case (minúsculas, separado por `-`)
   - `spec.lifecycle` deve ser um de: `experimental`, `development`, `staging`, `production`, `deprecated`
   - `spec.owner` deve ser preenchido em todas as entidades

4. **Nunca remover entidades existentes** sem confirmação explícita do usuário
