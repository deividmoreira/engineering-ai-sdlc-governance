# Política de Uso de Inteligência Artificial

Regras técnicas e operacionais para uso de ferramentas de IA no desenvolvimento de software. Complementa `governance/ai-governance.md` com especificações por stack e contexto de uso.

---

## Escopo

Esta política aplica-se a todos os desenvolvedores, tech leads e engenheiros de plataforma que utilizam ferramentas de IA assistidas por LLM para escrever, revisar ou refatorar código nos repositórios da organização.

---

## Ferramentas aprovadas e configuração recomendada

### GitHub Copilot + Copilot Chat

```json
// .vscode/settings.json — configuração corporativa recomendada
{
  "github.copilot.enable": {
    "*": true,
    "*.env": false,
    "*.pem": false,
    "*.key": false,
    "*.p12": false,
    "*.pfx": false
  },
  "github.copilot.chat.localeOverride": "pt-BR"
}
```

**Extensões a evitar em repositórios corporativos**:
- Extensões de AI não listadas no catálogo (`governance/ai-governance.md`) devem ser desabilitadas em workspaces de produto
- Usar `.vscode/extensions.json` com `unwantedRecommendations` para ferramentas não aprovadas

---

## Regras por stack

### Java / Spring Boot

```java
// ✅ Uso correto: pedir ajuda com boilerplate
// "Gere um Spring Boot controller REST para recurso Payment com CRUD básico"

// ✅ Uso correto: explicar código complexo
// "Explique esta lógica de retry com exponential backoff"

// 🚫 Proibido: pedir código com dados de produção
// "Esse é o schema do nosso banco de prod, gere queries..."

// ⚠️ Restrito (L2): auth/authz — sempre revisar com security agent
@PreAuthorize("hasRole('PAYMENT_WRITER')") // validar se role está correto
public ResponseEntity<Payment> createPayment(@RequestBody PaymentDTO dto) { ... }
```

### TypeScript / React / Angular

```typescript
// ✅ Uso correto: componentes, hooks, testes
// "Gere um custom hook useDebounce com TypeScript"

// ✅ Uso correto: refactor com padrões do DS
// "Refatore para usar FiservButton em vez de <button> nativo"

// 🚫 Proibido: tokens hardcoded no código gerado
// Verificar: AI tende a gerar #FF6600 em vez de var(--fiserv-color-brand-600)
// O design-token-check.sh captura isso no pre-commit

// ⚠️ Verificar sempre: imports não-necessários adicionados pelo AI
import { something } from 'heavy-lib' // AI pode adicionar deps custosas — checar bundle size
```

### Python / FastAPI

```python
# ✅ Uso correto: endpoints, schemas Pydantic, testes
# "Gere um endpoint FastAPI para POST /payments com validação Pydantic"

# 🚫 Proibido: logging com dados sensíveis gerado pelo AI
# AI ocasionalmente gera: logger.info(f"Processing payment for card {card_number}")
# Revisar com skill logging-sensitive-data-check

# ⚠️ Verificar: SQL gerado pelo AI — checar por injection e parâmetros
# Preferir ORM (SQLAlchemy) — pedir ao AI que use ORM, não SQL raw
```

### Flutter / Dart

```dart
// ✅ Uso correto: widgets, providers Riverpod, testes
// "Gere um StatelessWidget FiservCard seguindo o padrão de composição Flutter"

// 🚫 Proibido: Color() literal gerado pelo AI
// AI tende a gerar: Color(0xFFFF6600) em vez de FiservColors.brand600
// O design-token-check.sh detecta Color(0x... em Dart

// ✅ Exigir do AI: uso de FiservTheme e constantes de token
// "Use FiservSpacing.md e FiservRadius.lg em vez de valores literais"
```

---

## Processo de revisão para nível L2 (código sensível)

Para mudanças de nível L2 (autenticação, infraestrutura, pipelines, lógica financeira):

### Checklist obrigatório antes do MR

```
[ ] Revisei cada linha do código AI linha a linha (não apenas "parece certo")
[ ] Entendo o que o código faz — executei mentalmente o fluxo completo
[ ] Rodei os testes: nenhum falhou nem passou trivialmente por mock errado
[ ] Verifiquei que não há secrets/tokens hardcoded
[ ] Se auth/authz: consultei skill api-authz-review e agent security
[ ] Se infra/pipeline: consultei Platform Engineering
[ ] Se lógica financeira: 2 revisores humanos senior confirmados
[ ] Não há novas dependências adicionadas silenciosamente pelo AI
```

### Formato de PR para código AI-assistido (nível L2)

Adicionar na descrição do MR:
```markdown
## AI Assistance

- Ferramenta utilizada: [GitHub Copilot / Copilot Chat]
- Nível de criticidade do código: [L2 — Sensível]
- O que foi gerado por AI vs. escrito manualmente: [breve descrição]
- Revisão realizada: [✅ revisei linha a linha]
- Checklist L2: [✅ completo — ver acima]
```

---

## Auditoria e compliance

### O que o hook `ci-hooks/ai-tool-check.sh` verifica

- Extensões de AI não aprovadas instaladas (via extensions.json do workspace)
- Dependências de AI no `package.json` devDependencies fora do catálogo
- Arquivos de configuração de AI tools não aprovadas no repositório (`.cursor/`, `.aider/`, etc.)

### Logs e rastreabilidade

- Violations do `ai-tool-check.sh` são registradas nos logs do CI pipeline
- Bypass do hook (`--no-verify`) é auditado pelo Git server e contabilizado na métrica `hook_bypass_rate` (meta ≤ 2%)
- Metrics coletadas por `ci-hooks/collect-metrics.sh` incluem dados de compliance de AI

---

## Treinamento e onboarding

Novos desenvolvedores devem:

1. Ler `governance/ai-governance.md` e este documento
2. Completar o módulo de AI safety da empresa (link no wiki interno)
3. Configurar as extensões aprovadas conforme seção de configuração acima
4. Primeiro MR com código AI-assistido deve ser revisado por developed sênior + incluir checklist L1/L2

**Office hours**: Engineering Enablement — 1ª sexta-feira do mês, 14h — dúvidas sobre uso de AI

---

## Versionamento desta política

Esta política é revisada semestralmente ou imediatamente após:
- Mudança de catálogo de ferramentas aprovadas
- Novo incidente de segurança relacionado ao uso de AI
- Mudança regulatória relevante (PCI DSS, LGPD)

---

## Referências

- `governance/ai-governance.md` — política completa: princípios, catálogo, casos de uso
- `.github/instructions/guardrails.md` — GR-AI-01 a GR-AI-04 (regras invioláveis)
- `governance/metrics-framework.md` — métricas de uso de AI
- `.github/skills/ai-assisted-development/` — skill de desenvolvimento com AI
- `ci-hooks/ai-tool-check.sh` — hook de verificação de ferramentas
- `.github/instructions/secure-coding.md` — práticas de codificação segura
- `governance/exception-process.md` — processo para ferramentas fora do catálogo
