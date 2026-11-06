---
name: web-e2e-playwright-cypress
description: Automatizar testes E2E web em Playwright ou Cypress a partir de um BDD funcional aprovado, preservando o runner nativo do repositório QA (sem impor Cucumber), com seleção de resultados observáveis e isolamento de dados.
category: test
appliesTo: [TypeScript, JavaScript]
version: 1.0.0
---

# Objetivo

Implementar automação E2E web com Playwright ou Cypress a partir de um cenário BDD funcional já aprovado (`BDD Ready`), vinculando cada teste ao ID do cenário de origem sem duplicar a especificação de negócio dentro do repositório de automação.

# Quando usar

- Ao automatizar um cenário aprovado cujo repositório QA usa Playwright ou Cypress nativo (sem Cucumber)
- Ao revisar testes E2E existentes quanto a fragilidade (seletores frágeis, sleeps fixos, dependência entre testes)
- Ao decidir se um cenário deve ser E2E ou se um nível de teste mais barato (API/contrato) já é suficiente

# Instruções

## 1. Vínculo com o BDD funcional

- Não converta o Gherkin em uma segunda especificação dentro do runner — vincule o teste ao ID do cenário de origem (nome do teste, tag ou comentário) para rastreabilidade.
- Não adicione um adapter Cucumber a um runner nativo apenas porque a especificação está em Gherkin — essa decisão exige alinhamento explícito do time, não é padrão automático.
- Reaproveite Page Objects, fixtures e helpers de autenticação já existentes no repositório; não recrie infraestrutura que já existe.

## 2. Seletores e estabilidade

- Priorize seletores por papéis/acessibilidade (`getByRole`, `getByLabel`, `getByTestId`) sobre XPath/CSS de estrutura visúal.
- Nunca use `sleep`/`wait` fixo para sincronização — aguarde condições explícitas (elemento visível, resposta de rede, estado de UI).
- Prefira asserções de resultado observável pelo usuário (texto, estado visual, navegação) às verificações de implementação interna.

## 3. Isolamento e dados

- Cada teste prepara e limpa seu próprio dado — nenhum teste depende do resultado de outro.
- Use dados sintéticos (Faker) conforme `.github/skills/test-data-strategy/SKILL.md`; nunca dado de produção.
- Habilite execução em paralelo apenas quando o isolamento de dados/estado for comprovado seguro.

## 4. Seleção do nível de teste

Priorize o nível mais barato que ainda valida o comportamento do requisito:
- Contrato/API quando o comportamento não depende de renderização — reaproveitar `fiserv-cucumber-automator`/`contract-test-checker`.
- E2E reservado a jornadas críticas de negócio ou interações que só podem ser validadas na UI.

## 5. Evidências e diagnóstico

- Publique screenshot/trace/vídeo de falha sanitizados (sem dado sensível) como artifact de CI.
- Rerun de diagnóstico nunca deve **ocultar** a falha inicial — registre a falha original antes de qualquer nova tentativa.
- Sem ambiente/browser disponível para executar, registre o cenário como **não executado**, nunca como aprovado.

# Checklist de verificação

- [ ] Teste vinculado ao ID do cenário BDD de origem
- [ ] Seletores acessíveis/estáveis, sem XPath frágil
- [ ] Sem `sleep` fixo — espera por condição
- [ ] Dados isolados e limpos por teste
- [ ] Nível de teste escolhido pelo risco, não por padrão automático de "tudo E2E"
- [ ] Evidências sanitizadas publicadas em caso de falha
- [ ] Falha inicial visível mesmo após rerun de diagnóstico

# Exemplos

## Bom: seletor acessível e espera por condição (Playwright)

```ts
// REQ-882-01
test("cliente cancela pedido pendente", async ({ page }) => {
  await page.goto("/pedidos/123");
  await page.getByRole("button", { name: "Cancelar pedido" }).click();
  await expect(page.getByText("Pedido cancelado com sucesso")).toBeVisible();
});
```

## Ruim: seletor frágil e espera fixa

```ts
test("teste 1", async ({ page }) => {
  await page.goto("/pedidos/123");
  await page.click("#root > div > div:nth-child(3) > button");
  await page.waitForTimeout(5000);
  expect(await page.locator("div.status").innerText()).toBe("3");
});
```

# Escalation

- Cenário exige e2e mas ambiente/browser não está disponível → registrar não executado, escalar para infraestrutura de testes
- Suite com flakiness recorrente → colocar em quarentena com dono e prazo, nunca ignorar silenciosamente
- Divergência entre BDD e comportamento observado na UI → reportar como pendência/defeito, nunca ajustar a asserção para bater com o bug

# Referências

- `.github/skills/bdd-specification/SKILL.md`
- `.github/skills/test-data-strategy/SKILL.md`
- `.github/skills/frontend-test-generator/SKILL.md` (testes de componente, nível distinto de E2E)
- `.github/skills/accessibility-testing/SKILL.md`
