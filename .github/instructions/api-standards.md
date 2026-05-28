# API Standards

## Contrato OpenAPI — obrigatório

- Toda API REST deve ter spec OpenAPI 3.0+ (YAML ou JSON)
- Spec deve refletir 100% dos endpoints implementados
- Spec deve ser versionada junto com o código (contract-first ou code-first com geração automática)
- Validação de spec no pipeline via hook `openapi-validate.sh`
- Referência: `.github/instructions/guardrails.md` (GR-OPS-01)

## Versionamento

- Versionamento via path prefix: `/v1/`, `/v2/`
- Major version increment: breaking changes (remoção de campo, mudança de tipo, remoção de endpoint)
- Versão anterior deve ser mantida por no mínimo 2 releases após deprecation
- Header `Deprecation` e `Sunset` para endpoints em descontinuação

## Códigos HTTP padronizados

| Código | Uso |
|--------|-----|
| 200 | Sucesso (GET, PUT, PATCH) |
| 201 | Recurso criado (POST) |
| 204 | Sucesso sem conteúdo (DELETE) |
| 400 | Bad request — erro de validação do cliente |
| 401 | Não autenticado — token ausente ou inválido |
| 403 | Não autorizado — sem permissão para o recurso |
| 404 | Recurso não encontrado |
| 409 | Conflito — estado inconsistente (ex: recurso já existe) |
| 422 | Entidade não processável — validação de negócio |
| 429 | Rate limit excedido |
| 500 | Erro interno do servidor |
| 503 | Serviço indisponível (manutenção, overload) |

## Estrutura padrão de erro

```json
{
  "code": "VALIDATION_ERROR",
  "message": "Campo 'email' é obrigatório",
  "details": [
    {
      "field": "email",
      "reason": "must not be blank"
    }
  ],
  "traceId": "abc-123-def-456"
}
```

- `code`: código de erro legível por máquina (UPPER_SNAKE_CASE)
- `message`: mensagem legível por humano (português ou inglês conforme contexto)
- `details`: lista opcional de detalhes granulares (validação de campos, sub-erros)
- `traceId`: ID de correlação para rastreamento em logs e observabilidade
- **Nunca** incluir stack trace, nome de classe ou detalhes internos na resposta de erro

## Idempotência

- Operações PUT e DELETE devem ser idempotentes por design
- Operações POST que criam recursos devem suportar header `Idempotency-Key` quando aplicável
- Retornar o mesmo resultado para requisições duplicadas com mesmo `Idempotency-Key`

## Paginação

- Padrão: offset-based (`?page=1&size=20`) ou cursor-based (`?cursor=abc123&size=20`)
- Tamanho máximo por página: 100 itens
- Tamanho default: 20 itens
- Response deve incluir metadados: `totalElements`, `totalPages`, `page`, `size`

## Rate limiting

- Rate limiting obrigatório em APIs públicas e APIs internas com alto volume
- Headers de resposta obrigatórios: `X-RateLimit-Limit`, `X-RateLimit-Remaining`, `X-RateLimit-Reset`
- Retornar 429 quando limite excedido, com header `Retry-After`

## Timeouts e retries

- Timeout explícito para toda chamada externa (default recomendado: 5 segundos)
- Retries com backoff exponencial e jitter
- Circuit breaker para dependências com taxa de erro > 50%
- Não retornar timeout do backend como 500 — usar 504 Gateway Timeout

## Filtros e busca

- Padrão de query parameters: `?field=value&field2=value2`
- Ordenação: `?sort=field,asc` ou `?sort=field,desc`
- Filtros complexos via query parameter — não usar body em GET
- Documentar filtros disponíveis na spec OpenAPI

## Headers obrigatórios

| Header | Direção | Propósito |
|--------|---------|-----------|
| `Content-Type` | Request/Response | Tipo de conteúdo (application/json) |
| `Accept` | Request | Formato esperado de resposta |
| `Authorization` | Request | Token de autenticação (Bearer) |
| `X-Request-Id` | Request/Response | ID de correlação para tracing |
| `X-RateLimit-*` | Response | Informações de rate limiting |

## Naming conventions

- Endpoints em kebab-case: `/api/v1/user-accounts`
- Resources no plural: `/users`, `/orders`, `/payments`
- Sub-resources aninhados: `/users/{userId}/orders`
- Máximo 3 níveis de aninhamento
- Verbos HTTP para ações — não usar verbos na URL (ex: ❌ `/getUsers`, ✅ `GET /users`)

## Spec OpenAPI mínima

```yaml
openapi: 3.0.3
info:
  title: Nome do Serviço API
  version: 1.0.0
  description: Descrição do propósito da API
paths:
  /v1/resource:
    get:
      summary: Lista recursos
      operationId: listResources
      parameters:
        - name: page
          in: query
          schema:
            type: integer
            default: 1
        - name: size
          in: query
          schema:
            type: integer
            default: 20
            maximum: 100
      responses:
        '200':
          description: Lista de recursos
          content:
            application/json:
              schema:
                $ref: '#/components/schemas/ResourcePage'
        '401':
          $ref: '#/components/responses/Unauthorized'
        '500':
          $ref: '#/components/responses/InternalError'
components:
  schemas:
    ErrorResponse:
      type: object
      properties:
        code:
          type: string
        message:
          type: string
        details:
          type: array
          items:
            type: object
        traceId:
          type: string
```

## Referências

- `.github/instructions/quality-gates.md` — gates de documentação de API
- `.github/instructions/guardrails.md` — GR-OPS-01 (OpenAPI obrigatória)
- `.github/skills/api-contract-review/SKILL.md` — review de contratos de API
- `.github/skills/openapi-design/SKILL.md` — design de APIs com OpenAPI
- `.github/instructions/openapi.instructions.md` — instruções de uso OpenAPI
