---
name: web-e2e-selenium-cucumber
description: Automatizar testes E2E web com Selenium + Cucumber a partir de um BDD funcional aprovado, mantendo o Gherkin funcional como única fonte de negócio e os step definitions como camada técnica encapsulada.
category: test
appliesTo: [Java, JavaScript, Multi-stack]
version: 1.0.0
---

# Objetivo

Implementar step definitions Selenium para cenários Gherkin já aprovados no gate `BDD Ready`, mantendo a feature funcional como única fonte de negócio e encapsulando detalhes técnicos (WebDriver, Page Objects) nos bindings.

# Quando usar

- Ao automatizar um cenário aprovado em um repositório QA que já usa Selenium + Cucumber
- Ao revisar step definitions quanto a acoplamento excessivo com a UI ou duplicação de regra de negócio
- Ao decidir a estratégia de espera/sincronização do WebDriver

# Instruções

## 1. Fonte única de negócio

- A feature funcional (Gherkin aprovado) permanece executável — os step definitions **implementam** o step, nunca reescrevem o texto do cenário para se adequar à implementação.
- Detalhes técnicos (localizadores, waits, navegação) ficam encapsulados no step definition e em Page Objects — nunca vazam para o texto do `Given/When/Then`.

## 2. Page Objects e localizadores

- Reaproveite Page Objects existentes; crie novos apenas quando a página/fluxo ainda não tem um.
- Priorize `id`, `data-testid`/`data-test`, ou `name` estável; evite XPath baseado em posição/estrutura visúal frágil.
- Centralize localizadores no Page Object — nunca inline no step definition.

## 3. Sincronização

- Use `WebDriverWait`/espera explícita por condição (elemento clicável, visível, texto presente) — nunca `Thread.sleep` fixo.
- Configure timeout explícito e mensagens de falha que identifiquem o elemento esperado.

## 4. Isolamento e dados

- Cada cenário prepara e limpa seu próprio dado (`Before`/`After` hooks do Cucumber); nenhum cenário depende da ordem de execução de outro.
- Dados sintéticos conforme `.github/skills/test-data-strategy/SKILL.md`.

## 5. Seleção do nível de teste

- Reserve E2E via browser para jornadas onde o comportamento só é observável na UI; prefira testes de API/contrato quando suficientes.

# Checklist de verificação

- [ ] Step definitions implementam o texto existente, sem reescrever a feature
- [ ] Localizadores centralizados em Page Objects, estáveis (não posicionais)
- [ ] Espera explícita por condição, sem `Thread.sleep` fixo
- [ ] Hooks de setup/cleanup garantem isolamento entre cenários
- [ ] Evidência de falha (screenshot/log) publicada sanitizada

# Exemplos

## Bom: step definition fino, Page Object centralizando localizador

```java
@When("o cliente solicita o cancelamento do pedido")
public void solicitaCancelamento() {
    pedidoPage.clicarCancelar();
}
```

## Ruim: localizador e espera fixa inline no step

```java
@When("o cliente solicita o cancelamento do pedido")
public void solicitaCancelamento() throws InterruptedException {
    driver.findElement(By.xpath("//div[3]/button")).click();
    Thread.sleep(5000);
}
```

# Escalation

- Divergência entre BDD e comportamento observado na UI → reportar como pendência/defeito, nunca ajustar o cenário
- Flakiness recorrente por sincronização → revisar estratégia de espera antes de aumentar timeout indiscriminadamente

# Referências

- `.github/skills/bdd-specification/SKILL.md`
- `.github/skills/cucumber-step-implementor/SKILL.md` (equivalente para API REST corporativa)
- `.github/skills/test-data-strategy/SKILL.md`
