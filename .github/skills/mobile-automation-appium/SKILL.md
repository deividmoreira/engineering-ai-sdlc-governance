---
name: mobile-automation-appium
description: Automatizar testes mobile com Appium a partir de um BDD funcional aprovado, usando accessibility IDs estáveis, isolamento de estado do app e evidências por dispositivo/plataforma.
category: test
appliesTo: [Java, JavaScript, Python, Multi-stack]
version: 1.0.0
---

# Objetivo

Implementar automação mobile (Android/iOS) com Appium a partir de um cenário BDD funcional aprovado, com identificação estável de elementos e evidência explícita da plataforma/dispositivo/versão do app testado.

# Quando usar

- Ao automatizar um cenário aprovado em repositório QA que usa Appium
- Ao revisar testes mobile quanto a fragilidade de localizadores ou dependência de estado entre testes
- Ao decidir a matriz de dispositivos/versões de SO a cobrir

# Instruções

## 1. Identificação de elementos

- Priorize `accessibility id` / `resource-id` estável sobre XPath de estrutura de tela.
- Nunca gere um localizador sem evidência real da árvore de acessibilidade/inspetor do app — não adivinhe IDs.

## 2. Sincronização e estabilidade

- Use espera explícita por condição (elemento presente/clicável) — nunca `sleep` fixo.
- Trate diferenças de comportamento entre Android e iOS explicitamente (locators e capabilities distintos), nunca assuma paridade automática.

## 3. Isolamento e dados

- Cada cenário reinicia o app/sessão ou limpa o estado necessário antes de rodar; nenhum teste depende do estado deixado por outro.
- Dados sintéticos conforme `.github/skills/test-data-strategy/SKILL.md`.

## 4. Identificação de versão testada

- Registre explicitamente plataforma, versão de SO, dispositivo/emulador e versão do app (build) usados na execução — sem essa evidência, o resultado não pode ser tratado como validado contra o build correto.

## 5. Evidências e diagnóstico

- Publique screenshot/log sanitizado de falha como artifact.
- Sem dispositivo/emulador disponível para a plataforma exigida, registre como **não executado**, nunca como aprovado.

# Checklist de verificação

- [ ] Localizadores baseados em accessibility id/resource-id reais (não adivinhados)
- [ ] Espera explícita por condição, sem `sleep` fixo
- [ ] Isolamento de estado do app entre cenários
- [ ] Plataforma/dispositivo/versão do app registrados na evidência
- [ ] Diferenças Android/iOS tratadas explicitamente, não presumidas equivalentes

# Exemplos

## Bom: accessibility id estável e espera explícita

```java
wait.until(ExpectedConditions.elementToBeClickable(
    AppiumBy.accessibilityId("botao_cancelar_pedido")));
driver.findElement(AppiumBy.accessibilityId("botao_cancelar_pedido")).click();
```

## Ruim: XPath posicional e sleep fixo

```java
Thread.sleep(4000);
driver.findElement(By.xpath("//android.widget.FrameLayout[3]/android.widget.Button")).click();
```

# Escalation

- Dispositivo/emulador da plataforma exigida indisponível → registrar não executado, escalar para infraestrutura de testes
- Comportamento diverge entre Android e iOS sem previsão no requisito → registrar pendência, não decidir sozinho qual é o esperado

# Referências

- `.github/skills/bdd-specification/SKILL.md`
- `.github/skills/test-data-strategy/SKILL.md`
- `.github/skills/accessibility-testing/SKILL.md`
