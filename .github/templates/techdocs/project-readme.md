# README do projeto

### README.md raiz do projeto

O `README.md` deve ser adaptado à stack detectada. Use badges shields.io com as versões reais lidas do manifesto.

````markdown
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

<!-- Oracle PL/SQL -->
![Oracle](https://img.shields.io/badge/Oracle-F80000?logo=oracle&logoColor=fff)
![PL/SQL](https://img.shields.io/badge/PL%2FSQL-336791?logo=oracle&logoColor=fff)
![SQLcl](https://img.shields.io/badge/SQLcl-F80000?logo=oracle&logoColor=fff)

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

# Oracle PL/SQL — Deploy dos packages
sqlplus {user}/{password}@{tns_alias} @deploy.sql

# Ou via SQLcl
sql {user}/{password}@{connection_string} @deploy.sql

# Ou via Liquibase
liquibase --changelog-file=changelog/db.changelog-master.xml update
```

## Variáveis de ambiente

| Variável | Descrição | Obrigatória | Default |
|----------|-----------|-------------|---------|
| `VAR_NAME` | Descrição | Sim | — |

## Endpoints principais

| Método | Path | Descrição | Auth |
|--------|------|-----------|------|
| GET | /health | Health check | — |

## Packages PL/SQL (se aplicável)

> Inventário completo: [docs/packages/README.md](./docs/packages/README.md)

| Package | Descrição | Procedures | Functions |
|---------|-----------|------------|-----------|
| `BW_PAYMENT_PROC` | Processamento de pagamentos | 5 | 3 |
| `BW_CLIENT_SERVICE_MAINTENANCE` | Gestão de clientes | 4 | 2 |

## Documentação

- [TechDocs Index](./docs/index.md)
- [Arquitetura](./docs/architecture/README.md)
- [Packages PL/SQL](./docs/packages/README.md) ← (se stack PL/SQL)
````
