# Guia de Uso — Automação de Testes API com Cucumber

Este guia é destinado aos usuários finais que desejam usar o pacote `engineering-ai-sdlc-governance-installer` para instalar e configurar a automação de testes Cucumber em seus repositórios.

---

## 📦 Instalação Rápida

### Pré-requisitos

- **Node.js 18+** instalado em sua máquina
- **npm** ou **yarn** disponível no terminal
- Acesso ao Nexus corporativo (registro privado)

### Passo 1: Instalar o Pacote NPM

No seu repositório de testes, instale o pacote globalmente ou como devDependency:

```bash
# Instalação global (recomendado para múltiplos projetos)
npm install -g engineering-ai-sdlc-governance-installer

# OU instalação local (apenas para este projeto)
npm install --save-dev engineering-ai-sdlc-governance-installer
```

Para instalar do nexus:

```bash
npm install --save-dev engineering-ai-sdlc-governance-installer@0.1.0 --registry=https://nexus-ci.onefiserv.net/repository/npm-apm0012025/
```

Se quiser global:

```bash
npm install -g engineering-ai-sdlc-governance-installer@0.1.0 --registry=https://nexus-ci.onefiserv.net/repository/npm-apm0012025/

### Passo 2: Inicializar o Preset Cucumber

Execute o comando para copiar os assets de automação Cucumber:

```bash
npx sdlc-governance init --cucumber
```

Isto irá criar a seguinte estrutura em seu projeto:

```
.github/
├── agents/
│   └── fiserv-cucumber-automator.agent.md    # Agente de automação
└── skills/
    └── cucumber-step-implementor/
        ├── SKILL.md                          # Documentação técnica
        └── step-definitions/                 # Catálogo de steps disponíveis
```

### Passo 3: Verificar a Instalação

Confirme que os arquivos foram copiados corretamente:

```bash
# Validar que os arquivos existem
ls -la .github/agents/fiserv-cucumber-automator.agent.md
ls -la .github/skills/cucumber-step-implementor/
```

Se todos os arquivos estão presentes, a instalação foi bem-sucedida! ✅

---

## 🚀 Começando a Usar

### O que é o Agente de Cucumber?

O **`fiserv-cucumber-automator`** é um agente de IA assistida (GitHub Copilot) que:

- 🎯 **Implementa automaticamente** os steps Gherkin de seus cenários de teste
- ✅ **Valida** que os steps estão compatíveis com a API real (OpenAPI/Swagger)
- 📝 **Marca dados de negócio ausentes** para confirmação pelo QA
- 🔒 **Garante consistência** usando apenas steps corporativos padronizados
- 📊 **Rastreia todas as decisões técnicas** documentando o mapeamento

### Fluxo Básico de Uso

```
1. Prepare sua feature  ──→  cenário Gherkin vazio ou incompleto
2. Invoque o agente    ──→  @fiserv-cucumber-automator
3. Forneça contexto    ──→  OpenAPI/Swagger + seu cenário
4. Receba cenário      ──→  com steps implementados automaticamente
5. Revise e aprove     ──→  verifique dados do negócio
6. Rode na CI/CD       ──→  execute no seu pipeline de testes
```

---

## 🎓 Exemplos de Uso

### Exemplo 1: Automatizar um Cenário Simples

**Seu cenário de entrada:**

```gherkin
Scenario: Criar uma nova transação de pagamento
  Given uma transação de pagamento válida
  When eu envio a requisição de criação
  Then a transação deve ser criada com sucesso
```

**O que você faz:**

1. Abra o GitHub Copilot em seu VS Code
2. Acione o comando `@fiserv-cucumber-automator`
3. Cole o cenário acima
4. Cole também a spec OpenAPI da sua API de pagamento
5. Envie

**O que você recebe:**

```gherkin
Scenario: Criar uma nova transação de pagamento
  Given request payload
    """
    {
      "merchantId": "##merchantId##",
      "amount": 100.50,
      "currency": "BRL",
      "description": "Pagamento de teste"
    }
    """
  And header "Content-Type" = "application/json"
  And header "Authorization" = "Bearer {{authToken}}"
  When submit POST "https://api.example.com/v1/transactions"
  Then status is 201
  And property "$.transactionId" in json response body is not null
  And property "$.status" in json response body is equal to "PENDING"
```

**O que significam os `##campos##`:**

Os campos marcados com `##` são **dados de negócio obrigatórios** que o agente não conseguiu inferir. Você deve:

1. Pedir ao QA o valor correto (ex: qual é um `merchantId` válido para testes?)
2. Substituir `##merchantId##` pelo valor real
3. Repetir para todos os campos marcados

### Exemplo 2: Automatizar a Partir de um Arquivo .feature

Se você já tem cenários escritos em arquivo:

**Seu comando:**

```bash
@fiserv-cucumber-automator

Implemente o cenário com TestCaseKey=LBT-T1524 do arquivo:
src/test/resources/features/payment.feature

Spec da API:
[colar aqui o OpenAPI YAML/JSON ou enviar arquivo]
```

**O agente irá:**

1. Localizar automaticamente o cenário com `@TestCaseKey=LBT-T1524` no arquivo
2. Extrair o bloco completo (tags + Scenario + steps)
3. Implementar os steps usando a spec
4. Retornar o cenário pronto para usar

### Exemplo 3: Usar Payload Externalizado

Para cenários com payloads complexos (> 20 linhas):

**Seu payload em `src/test/resources/payload/complex-transaction.json`:**

```json
{
  "merchantId": "000000091088516",
  "terminalId": "12345678",
  "transactionType": "DEBIT",
  "amount": 150.75,
  "installments": 3,
  "acquirerReference": "ABC123456",
  "cardData": {
    "cardHolder": "João Silva",
    "cardNumber": "4532****1111",
    "expiryMonth": 12,
    "expiryYear": 2025,
    "cvv": "###"
  },
  "billingAddress": {
    "street": "Rua das Flores",
    "number": "123",
    "city": "São Paulo",
    "state": "SP",
    "zipCode": "01234567"
  }
}
```

**Seu cenário:**

```gherkin
Scenario: Processar transação complexa com múltiplas parcelas
  Given request payload from resources "payload/complex-transaction.json"
  And header "Content-Type" = "application/json"
  When submit POST "https://api.example.com/v1/transactions/complex"
  Then status is 200
  And property "$.transactionId" in json response body is not null
```

---

## 📋 Estrutura de Projeto Recomendada

Para que a automação funcione de forma ótima, organize seu projeto assim:

```
seu-repositorio/
├── .github/                          ← Instalado pelo init
│   ├── agents/
│   │   └── fiserv-cucumber-automator.agent.md
│   └── skills/
│       └── cucumber-step-implementor/
│
├── src/test/resources/
│   ├── features/                     ← Seus arquivos .feature
│   │   ├── payment.feature
│   │   ├── schedule.feature
│   │   └── ...
│   │
│   └── payload/                      ← Payloads reutilizáveis
│       ├── complex-transaction.json
│       ├── valid-schedule.json
│       └── ...
│
├── src/test/java/
│   ├── steps/
│   │   └── YourStepDefinitions.java  ← Suas step definitions
│   └── config/
│       └── RestAssuredConfig.java    ← Configuração de base URI
│
├── pom.xml                           ← Se usar Maven
├── application.yml                   ← Configuração de ambiente
└── README.md
```

---

## 🛠️ Workflow Passo a Passo

### Passo 1: Preparar o Cenário

Escreva seu cenário Gherkin em linguagem simples:

```gherkin
@TestCaseKey=LBT-T1000
Scenario: Consultar saldo da conta
  Given uma conta bancária válida
  When eu solicito o saldo
  Then devo receber o saldo atual
  And o saldo deve ser maior que zero
```

**Não se preocupe com detalhes técnicos neste ponto!**

### Passo 2: Preparar a Spec da API

Tenha à mão:

- 📄 **OpenAPI/Swagger YAML ou JSON** da sua API
- 🔑 **Exemplo de request/response** do endpoint
- 🔐 **Informação de autenticação** (como fazer login, qual header usar)

Exemplo mínimo de OpenAPI:

```yaml
openapi: 3.0.0
info:
  title: Banking API
  version: 1.0.0
paths:
  /v1/accounts/{accountId}/balance:
    get:
      operationId: getBalance
      parameters:
        - name: accountId
          in: path
          required: true
          schema:
            type: string
      responses:
        '200':
          description: Balance retrieved
          content:
            application/json:
              schema:
                type: object
                properties:
                  accountId:
                    type: string
                  balance:
                    type: number
                  currency:
                    type: string
```

### Passo 3: Invocar o Agente

No GitHub Copilot (VS Code), use:

```
@fiserv-cucumber-automator

Implemente os steps para este cenário:

@TestCaseKey=LBT-T1000
Scenario: Consultar saldo da conta
  Given uma conta bancária válida
  When eu solicito o saldo
  Then devo receber o saldo atual
  And o saldo deve ser maior que zero

OpenAPI da API:
[colar especificação aqui]

Arquivo de configuração:
base_url: https://api-uat.example.com
auth_token: Bearer {{token}}
```

### Passo 4: Revisar o Resultado

O agente irá retornar algo como:

```gherkin
@TestCaseKey=LBT-T1000
Scenario: Consultar saldo da conta
  Given base uri "https://api-uat.example.com"
  And header "Authorization" = "Bearer ##authToken##"
  And path param "accountId" = "##accountId##"
  When submit GET "https://api-uat.example.com/v1/accounts/{accountId}/balance"
  Then status is 200
  And property "$.accountId" in json response body is not null
  And property "$.balance" in json response body is not null
  And property value "$.balance" in json response body is greater than 0
```

### Passo 5: Confirmar Dados com o QA

Identifique os campos marcados com `##`:

- `##authToken##` → Pedir ao QA: Qual token de teste usar?
- `##accountId##` → Pedir ao QA: Qual ID de conta usar para testes?

Após confirmação, **substitua os valores** de forma segura (use variáveis de ambiente ou secrets se forem sensíveis).

### Passo 6: Executar os Testes

```bash
# Se usar Maven + Cucumber
mvn test

# Se usar Gradle
gradle test

# Se usar npm/jest + Cucumber
npm test
```

Esperado:

```
✅ Feature: payment.feature
  ✅ Scenario: Criar uma nova transação de pagamento ... PASSED
  ✅ Scenario: Consultar saldo da conta ... PASSED

2 scenarios (2 passed)
6 steps (6 passed)
Execution time: 2.34s
```

---

## 📚 Catálogo de Steps Disponíveis

Estes são **todos os steps** que você pode usar em seus cenários. O agente usa **apenas** estes:

### 1. Configuração de Base (Opcional)

```gherkin
# Definir base URL e path (alternativa ao submit com URL completa)
Given base uri "https://api.example.com"
And base path "/v1/transactions"
```

### 2. Headers (Obrigatório para JSON)

```gherkin
# Sempre adicione este header para APIs JSON
And header "Content-Type" = "application/json"

# Para autenticação
And header "Authorization" = "Bearer seu-token-aqui"

# Qualquer outro header
And header "X-Correlation-ID" = "12345"
```

### 3. Parâmetros

```gherkin
# Query parameters (após ?)
And query param "merchantId" = "000000091088516"

# Path parameters ({id})
And path param "accountId" = "CONTA001"
```

### 4. Request Payload

```gherkin
# Payload inline (pequeno, ≤ 20 linhas)
Given request payload
  """
  {
    "amount": 100.50,
    "currency": "BRL"
  }
  """

# Payload de arquivo externo (grande ou reutilizável)
Given request payload from resources "payload/complex-transaction.json"
```

### 5. Executar Requisição (Obrigatório)

```gherkin
# Forma preferencial — submete com URL completa
When submit GET "https://api.example.com/v1/accounts/123"
When submit POST "https://api.example.com/v1/transactions"
When submit PUT "https://api.example.com/v1/transactions/123"
When submit DELETE "https://api.example.com/v1/transactions/123"

# Forma alternativa — usa base_uri + base_path já configurados
When submit GET
```

### 6. Validações (Assertions)

```gherkin
# SEMPRE verifique o status HTTP primeiro
Then status is 200
Then status is 400
Then status is 404

# Validar que um campo existe e não é null
And property "$.transactionId" in json response body is not null

# Validar valor exato (string)
And property "$.status" in json response body is equal to "APPROVED"

# Validar valor exato (número)
And property value "$.amount" in json response body is equal to 100
And property value "$.statusCode" in json response body is equal to 200

# Validar que um campo é null
And property "$.errorMessage" in json response body is null

# Validar schema completo
And response body matches json schema in resources "schema/transaction-response.json"
```

### 7. Utilitários Avançados

```gherkin
# Capturar valor da response para usar no próximo passo
When save value "$.transactionId" from response to "transactionId"

# Usar o valor capturado em outro step (com #{})
And path param "id" = "#{transactionId}"
```

---

## ⚠️ Armadilhas Comuns

### ❌ Erro: Usar steps que não existem

```gherkin
# ❌ ERRADO — este step não existe no catálogo
When I send a POST request with body

# ✅ CORRETO — use um dos steps disponíveis
When submit POST "https://api.example.com/v1/resource"
```

### ❌ Erro: Não validar o status HTTP

```gherkin
# ❌ ERRADO — falta validação de status
When submit POST "https://api.example.com/v1/transactions"
And property "$.transactionId" in json response body is not null

# ✅ CORRETO — status sempre vem primeiro
When submit POST "https://api.example.com/v1/transactions"
Then status is 200
And property "$.transactionId" in json response body is not null
```

### ❌ Erro: Não marcar dados de negócio ausentes

```gherkin
# ❌ ERRADO — dados fictícios
And path param "merchantId" = "000000091088516"

# ✅ CORRETO — marcar para o QA confirmar
And path param "merchantId" = "##merchantId##"

# Depois de confirmação do QA:
And path param "merchantId" = "000000091088516"
```

### ❌ Erro: Payload inline muito grande

```gherkin
# ❌ ERRADO — payload com 50+ linhas inline
Given request payload
  """
  { muitos campos aqui... }
  """

# ✅ CORRETO — externalizar em arquivo
Given request payload from resources "payload/large-payload.json"
```

---

## 🔍 Troubleshooting

### Problema: "Agente não encontrado" ao invocar `@fiserv-cucumber-automator`

**Causa:** Os arquivos do agente não foram instalados corretamente.

**Solução:**

```bash
# 1. Verifique que o arquivo existe
ls -la .github/agents/fiserv-cucumber-automator.agent.md

# 2. Se não existir, execute novamente
npx sdlc-governance init --cucumber

# 3. Reinicie o VS Code
```

### Problema: Cenários executam mas os passos falham

**Causa:** O endpoint, método ou header está incorreto.

**Solução:**

1. Copie o cenário gerado
2. Compare com um teste funcional existente no seu projeto
3. Verifique na spec OpenAPI se o endpoint está correto
4. Valide manualmente com `curl` ou Postman:

```bash
curl -X POST https://api.example.com/v1/transactions \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer seu-token" \
  -d '{"amount":100,"currency":"BRL"}'
```

5. Se funcionar, atualize o cenário com os dados corretos

### Problema: "Dados de negócio não fornecidos" — muitos `##campos##`

**Causa:** A spec OpenAPI ou seu contexto está incompleto.

**Solução:**

1. Forneça exemplos concretos de request/response na spec:

```yaml
paths:
  /v1/transactions:
    post:
      requestBody:
        content:
          application/json:
            example:
              merchantId: "000000091088516"
              amount: 100.50
              currency: "BRL"
      responses:
        '200':
          content:
            application/json:
              example:
                transactionId: "TXN123456"
                status: "APPROVED"
```

2. Ou forneça um arquivo `application.yml` com valores de teste:

```yaml
api:
  merchants:
    default: "000000091088516"
  test-accounts:
    account-1: "CONTA001"
```

### Problema: Steps são criados mas não fazem o que esperava

**Causa:** A feature foi interpretada diferentemente.

**Solução:**

1. Seja **mais específico** na feature:

```gherkin
# ❌ Vago
When eu envio a requisição
And a resposta é válida

# ✅ Específico
When submit POST "https://api.example.com/v1/transactions"
Then status is 201
And property "$.transactionId" in json response body is not null
```

2. **Sempre inclua** a spec OpenAPI com seu pedido ao agente
3. Se tiver uma Postman Collection, envie também

---

## 📖 Documentação Adicional

Dentro do seu repositório, após instalar, você terá:

```bash
# Documentação técnica completa do agente
cat .github/agents/fiserv-cucumber-automator.agent.md

# Documentação da skill de steps
cat .github/skills/cucumber-step-implementor/SKILL.md
```

---

## 🎯 Próximos Passos

Depois de instalar e usar o agente de Cucumber:

1. ✅ **Automatize seus cenários** usando `@fiserv-cucumber-automator`
2. 📝 **Documente sua API** em OpenAPI/Swagger
3. 🧪 **Integre com CI/CD** — rode os testes em cada PR
4. 📊 **Monitore cobertura** — garanta que cenários cobrem casos de negócio
5. 🔄 **Refatore regularmente** — mantenha cenários legíveis e atualizados

---

## 📞 Suporte

Se encontrar problemas:

1. Consulte a seção [Troubleshooting](#-troubleshooting) deste guia
2. Verifique a documentação técnica em `.github/agents/fiserv-cucumber-automator.agent.md`
3. Verifique o catálogo de steps em `.github/skills/cucumber-step-implementor/SKILL.md`
4. Contacte o time de Engineering para questões de governança

---

**Versão:** 1.0.0  
**Última atualização:** 2026-06-18  
**Escopo:** @workspace  
