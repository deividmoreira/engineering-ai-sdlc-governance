# Arquitetura e ADR

### Arquitetura (`docs/architecture/README.md`)

Documento **sempre criado** (ou atualizado). Adapte as camadas à stack do projeto.

````markdown
# Arquitetura — {Nome do Projeto}

## Visão geral

{Breve descrição do estilo arquitetural: monolito modular, microsserviços, event-driven, database-centric (PL/SQL), etc.}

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

### Variante PL/SQL (quando stack = Oracle PL/SQL)

```mermaid
graph TD
    subgraph "Oracle Database"
        subgraph "Package Layer"
            PKG_BIZ["Packages de Negócio<br/>(src/package_spec + body)"]
            PKG_UTIL["Packages Utilitários"]
            PKG_AUDIT["Packages de Auditoria"]
        end
        subgraph "Data Layer"
            TABLES[("Tabelas")]
            VIEWS["Views"]
            SEQUENCES["Sequences"]
        end
    end

    APP(["Aplicação / API"])
    JOBS["Scheduler / Jobs"]
    DBLINK["DB Links Externos"]

    APP -->|"SQL / PL/SQL Call"| PKG_BIZ
    JOBS -->|"Execução agendada"| PKG_BIZ
    PKG_BIZ --> PKG_UTIL
    PKG_BIZ --> PKG_AUDIT
    PKG_BIZ --> TABLES
    PKG_BIZ --> VIEWS
    PKG_BIZ --> SEQUENCES
    PKG_BIZ -->|"DB Link"| DBLINK
```

## Camadas e responsabilidades

| Camada | Localização | Responsabilidade |
|--------|-------------|------------------|
| API | `{pasta}` | Receber requisições, validar input |
| Negócio | `{pasta}` | Orquestrar lógica de domínio |
| Dados | `{pasta}` | Persistência / acesso a dados |

### Para PL/SQL:

| Camada | Localização | Responsabilidade |
|--------|-------------|------------------|
| Spec (Interface) | `src/package_spec/` | Declarar contratos públicos dos packages |
| Body (Implementação) | `src/package_body/` | Implementar lógica de negócio |
| Tipos | `src/types/` | Definir estruturas de dados compartilhadas |
| DDL | `src/tables/` | Estrutura das tabelas |
| Changelog | `changelog/` | Versionamento de mudanças (Liquibase/Flyway) |

## Decisões arquiteturais

- [ADRs](../adr/)

## Changelog

- `YYYY-MM-DD` — criação inicial
````

### ADR (`docs/adr/NNNN-titulo.md`)

Só criar ADR se o plano detectou decisão arquitetural explícita (nova lib, mudança de padrão, trade-off relevante).

```markdown
# ADR-NNNN: {Título}

**Status**: Aceito | Em revisão | Depreciado

**Data**: YYYY-MM-DD

**Autor**: {time/squad}

## Contexto
{Problema ou força que levou à decisão}

## Decisão
{O que foi decidido e por quê}

## Alternativas consideradas
| Opção | Prós | Contras |
|-------|------|---------|
| Opção A | ... | ... |
| Opção B | ... | ... |

## Consequências
- **Positivas**: ...
- **Negativas / Riscos**: ...

## Referências
- [Link]()
```
