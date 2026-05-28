# Python Instructions

Use estas instruções quando a mudança tocar código Python.

## Objetivo

Padronizar decisões e respostas do agente para aplicações Python 3.11+.

## Diretrizes

### Versão e tipo
- Python 3.11+ obrigatório (3.12 recomendado)
- Type hints obrigatórios em funções públicas (PEP 484, PEP 604)
- Usar `from __future__ import annotations` para forward references
- Validação de tipos em runtime: Pydantic para models e configuração

### Estrutura de projeto
- Layout `src/` recomendado (`src/nome_do_servico/`)
- Entry point: `src/nome_do_servico/main.py`
- Configuração via variáveis de ambiente — `pydantic-settings` para tipagem
- Dependency management: Poetry ou pip com `requirements.txt` + `requirements-dev.txt`
- Lock file obrigatório (`poetry.lock` ou `pip-compile`)

### Formatação e linting
- Formatter: Black (ou Ruff format)
- Linter: Ruff (substitui flake8, isort, pydocstyle)
- Type checker: mypy com `strict = true`
- Configuração em `pyproject.toml` (não em arquivos separados)
- Lint check obrigatório no CI (bloqueante)

### Async patterns
- Usar `asyncio` com `async/await` para I/O-bound
- Framework: FastAPI (async) ou Flask (sync)
- Evitar `time.sleep()` em código async — usar `asyncio.sleep()`
- `asyncio.gather()` para operações paralelas
- Database: usar drivers async (asyncpg, aiomysql) quando usando FastAPI

### Error handling
- Criar exceções de domínio (`class PaymentNotFoundError(Exception)`)
- Handler global no framework (FastAPI exception_handler, Flask errorhandler)
- Nunca catch genérico `except Exception` sem re-raise
- Nunca `pass` em except — pelo menos logar
- Estrutura de erro padrão: `{code, message, details, trace_id}`

### Segurança
- Input validation: Pydantic models para request/response
- SQL: sempre parameterized queries (SQLAlchemy, psycopg2)
- Dependências: `pip audit` ou `safety check` no CI
- Secrets via variáveis de ambiente — nunca hardcoded
- CORS configurado explicitamente (FastAPI: `CORSMiddleware`)

### Testes
- Framework: pytest + pytest-mock + pytest-cov
- Cobertura: coverage.py ≥ 90%
- Fixtures para setup de dados e dependências
- Naming: `test_should_[behavior]_when_[condition]`
- Dados de teste: Faker — nunca dados reais
- Testcontainers para banco real em integração
- httpx-mock ou responses para mocks HTTP

### Logging
- Logger: **`structlog`** (recomendado) ou `logging` com JSON formatter
- **Formato JSON single-line** em produção (compatível Splunk Universal Forwarder)
- Campos obrigatórios Splunk CIM: `timestamp` (ISO 8601 UTC), `level`, `service`, `environment`, `trace_id`, `span_id`, `dt.trace_id`, `message`
- Campos recomendados: `event.category`, `event.action`, `request_id`, `user_id` (hash)
- Nunca `print()` em produção — usar logger configurado
- Nunca logar dados sensíveis

### Logging — Splunk/Dynatrace
- structlog processors: `TimeStamper(fmt="iso", utc=True)`, `JSONRenderer()`, custom processor para campos Splunk CIM e Dynatrace context
- `contextvars` (Python 3.7+) para propagar `trace_id`, `dt.trace_id` e `span_id` em chamadas assíncronas
- Middleware FastAPI/Flask que extrai `traceparent` header (W3C Trace Context do OneAgent) e popula contextvars
- `opentelemetry-api` + `opentelemetry-sdk` com Dynatrace OTLP exporter para distributed tracing
- Sanitizar input antes de logar — remover `\n`, `\r` e caracteres de controle (CWE-117)
- Tamanho máximo por evento: 10 KB
- Referência completa: `.github/instructions/observability.md` seções Splunk, Dynatrace e Correlação

### Performance
- Profiling antes de otimizar — não otimizar prematuramente
- Connection pooling para banco (SQLAlchemy pool, asyncpg pool)
- Cache: `functools.lru_cache` para computações puras, Redis para distribuído
- Lazy loading para imports pesados
- Generators para processamento de dados grandes

### Dependency management
- Pinned versions no lock file
- Separar dev dependencies
- `pip audit` / `safety check` no CI
- Atualizar dependências com CVEs dentro do SLA

## Standards aplicáveis
- `.github/instructions/api-standards.md` — padrões de API REST e OpenAPI
- `.github/instructions/secure-coding.md` — práticas de segurança
- `.github/instructions/testing-strategy.md` — estratégia de testes (pytest, coverage.py)
- `.github/instructions/observability.md` — logging e métricas
- `.github/instructions/quality-gates.md` — metas de qualidade
