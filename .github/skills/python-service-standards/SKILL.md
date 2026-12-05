---
name: python-service-standards
description: Aplicar padrões corporativos para serviços Python.
category: build
appliesTo: [Python]
version: 1.0.0
---

# Objetivo

Aplicar padrões corporativos para serviços Python 3.11+ garantindo tipagem, estrutura consistente e testabilidade.

# Quando usar

- Na implementação ou revisão de serviços Python (FastAPI, Flask)
- Ao criar endpoints, services ou repositórios
- Ao configurar Pydantic models, async patterns ou logging
- Ao revisar dependency management ou linting

# Instruções

1. Verifique Python 3.11+ com type hints em funções públicas
2. Confirme uso de Pydantic para validação de request/response
3. Valide arquitetura em camadas: Routes → Services → Repositories
4. Verifique error handling global no framework (exception_handler)
5. Confirme estrutura de erro padrão: `{code, message, details, trace_id}`
6. Valide logging estruturado (structlog) em JSON sem dados sensíveis
7. Verifique testes com pytest + pytest-cov, cobertura ≥ 90%
8. Confirme Ruff + Black configurados e lint no CI
9. Valide mypy com `strict = true`
10. Verifique lock file presente (poetry.lock ou pip-compile)

# Checklist de verificação

- [ ] Python 3.11+ com type hints
- [ ] Pydantic para models de request/response
- [ ] Validação automática de input
- [ ] Error handling global com estrutura padrão
- [ ] Logging JSON sem dados sensíveis
- [ ] Testes com cobertura ≥ 90%
- [ ] Ruff + Black configurados
- [ ] mypy strict habilitado
- [ ] Lock file commitado
- [ ] `pip audit` no CI
- [ ] Configuração em `pyproject.toml`

# Exemplos

## Bom: endpoint FastAPI com Pydantic
```python
@router.post("/v1/payments", response_model=PaymentResponse, status_code=201)
async def create_payment(request: PaymentRequest) -> PaymentResponse:
    result = await payment_service.process(request)
    return PaymentResponse.from_domain(result)
```

## Ruim: endpoint sem tipagem e sem validação
```python
@app.route('/payment', methods=['POST'])
def create_payment():
    data = request.get_json()  # Sem validação!
    result = db.execute(f"INSERT INTO payments VALUES ('{data['amount']}')")  # SQL injection!
    return jsonify(result)
```

# Escalation

- Sem type hints: [SUGGESTION] — adicionar progressivamente
- SQL injection: [BLOCKING]
- Sem testes: [BLOCKING]
- Sem validação de input: [BLOCKING]

# Referências

- `.github/instructions/python.instructions.md`
- `.github/instructions/api-standards.md`
- `.github/instructions/testing-strategy.md`
- `.github/instructions/quality-gates.md`
