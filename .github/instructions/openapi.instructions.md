# OpenAPI Instructions

Use estas instruções quando a mudança tocar specs OpenAPI, documentação de API ou design de contratos.

## Objetivo

Padronizar decisões e respostas do agente para criação e manutenção de specs OpenAPI 3.0+.

## Diretrizes

### Spec obrigatória
- Toda API REST deve ter spec OpenAPI 3.0+ (YAML preferido)
- Spec localizada em `src/main/resources/openapi/` (Java) ou `docs/api/` (Node.js/Python)
- Validada no pipeline via hook `openapi-validate.sh`
- Referência: `.github/instructions/guardrails.md` (GR-OPS-01)

### Abordagem
- **Contract-first** recomendado: spec escrita antes do código, código gerado a partir dela
- **Code-first** aceito: spec gerada a partir de anotações no código (SpringDoc, FastAPI auto-docs)
- Em ambos os casos: spec deve estar versionada no repositório e refletir 100% dos endpoints

### Estrutura da spec
- `info`: title, version, description obrigatórios
- `paths`: todos os endpoints com summary, operationId, parameters, requestBody, responses
- `components/schemas`: reuso de schemas via `$ref`
- `components/responses`: respostas comuns (401, 403, 500) definidas uma vez
- `security`: esquema de autenticação declarado globalmente

### Boas práticas
- Um operationId único e descritivo por endpoint (usado para code generation)
- Exemplos (`example` ou `examples`) para request e response de endpoints críticos
- Descrições claras em português ou inglês (consistente no projeto)
- Schemas com `required` explícito — não deixar campos opcionais por padrão
- Usar `enum` para valores fixos (status, tipos)
- `format` para tipos: `date-time`, `email`, `uuid`, etc.

### Versionamento
- Version no `info.version` alinhado com a versão da API
- Breaking changes exigem nova major version (v1 → v2)
- Deprecation via atributo `deprecated: true` com descrição do substituto

### Validação
- Sintaxe: validar com `spectral` ou `swagger-cli validate`
- Semântica: verificar que todos os schemas estão referenciados
- Backward compatibility: comparar com versão anterior (`oasdiff`)
- CI: hook `openapi-validate.sh` bloqueia merge se spec inválida

### Padrão de erro
- Referenciar `ErrorResponse` schema padrão (ref: `.github/instructions/api-standards.md`)
- Toda resposta de erro com `code`, `message`, `details`, `traceId`
- Códigos de erro documentados na spec

### Code generation
- Java (Spring Boot): springdoc-openapi ou openapi-generator-maven-plugin
- Java (Quarkus): smallrye-open-api
- Node.js: openapi-typescript para tipos, express-openapi-validator para validação
- Python: FastAPI gera spec automaticamente a partir de Pydantic models

## Standards aplicáveis
- `.github/instructions/api-standards.md` — padrões de API REST completos
- `.github/instructions/guardrails.md` — GR-OPS-01 (OpenAPI obrigatória)
- `.github/instructions/documentation-standards.md` — OpenAPI como documentação viva
- `.github/skills/openapi-design/SKILL.md` — skill de design OpenAPI
- `.github/skills/api-contract-review/SKILL.md` — review de contratos
