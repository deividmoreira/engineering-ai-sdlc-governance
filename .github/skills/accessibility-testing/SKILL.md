---
name: accessibility-testing
description: Executar e validar testes de acessibilidade WCAG 2.1 AA automatizados e manuais.
category: test
appliesTo: [React, Angular, Flutter]
version: 1.0.0
---

# Objetivo

Garantir que componentes e páginas atendam WCAG 2.1 AA via testes automatizados (axe-core, pa11y) e verificações manuais (keyboard, screen reader), resultando em zero violações A e AA.

# Quando usar

- Ao criar novo componente ou página
- Ao alterar componente existente (verificar regressão de a11y)
- Ao auditar acessibilidade pré-release
- Ao investigar violação reportada por axe-core ou pa11y

# Instruções

1. **Testes automatizados — axe-core** (bloqueante no CI):
   - React: `jest-axe` no teste ou `@axe-core/cli` no CI
   - Angular: `@axe-core/cli` ou Storybook addon a11y
   - Flutter: `accessibility_scanner` ou `Accessibility Inspector`
   - **Meta: 0 violações de nível A e AA**

2. **Verificação de keyboard** — testar manualmente:
   - Tab/Shift+Tab por todos os interativos
   - Enter/Space para ativar botões
   - Escape para fechar modais/drawers
   - Arrow keys para tabs, menus, radio groups
   - Focus visível em todos os focusáveis
   - Focus trap em modais (foco não escapa)
   - Focus restored ao fechar modal

3. **Verificação de contraste**:
   - Texto normal: ≥ 4.5:1
   - Texto grande / UI: ≥ 3:1
   - Ferramenta: Colour Contrast Analyser, DevTools

4. **Verificação com screen reader** (por release):
   - macOS: VoiceOver + Safari
   - Windows: NVDA + Firefox/Chrome
   - Testar fluxos críticos (login, formulários, navegação)

5. **Verificação de zoom**:
   - Layout não quebra a 200% zoom
   - Texto legível, elementos não sobrepostos
   - Scroll horizontal inexistente

6. **Reduced motion**:
   - Ativar `prefers-reduced-motion: reduce` no browser
   - Verificar que animações são desativadas

# Checklist de verificação

- [ ] axe-core: 0 violações A + AA
- [ ] Tab order segue ordem visual de leitura
- [ ] Focus visível em todos os interativos
- [ ] Focus trap funciona em modais/drawers
- [ ] Focus restored ao fechar modal
- [ ] Enter/Space ativam botões e links
- [ ] Escape fecha modais, dropdowns, popovers
- [ ] Contraste texto ≥ 4.5:1, UI ≥ 3:1
- [ ] Zoom 200% não quebra layout
- [ ] `prefers-reduced-motion` respeitado
- [ ] Teste com screen reader nos fluxos críticos (por release)

# Exemplos

## React — jest-axe

```tsx
import { axe, toHaveNoViolations } from 'jest-axe';

expect.extend(toHaveNoViolations);

it('deve ser acessível', async () => {
  const { container } = render(<SearchBar onSearch={vi.fn()} />);
  const results = await axe(container);
  expect(results).toHaveNoViolations();
});
```

## CI — axe-core CLI

```yaml
accessibility-check:
  stage: quality
  image: node:20
  script:
    - npm ci
    - npx storybook build -o storybook-static
    - npx @axe-core/cli http://localhost:6006 --exit
  rules:
    - if: $CI_PIPELINE_SOURCE == "merge_request_event"
```

## Angular — Storybook a11y addon

```typescript
// .storybook/preview.ts
import { a11yPlugin } from '@storybook/addon-a11y';
// O addon é habilitado globalmente, verifica cada story automaticamente
```

## Flutter — accessibility guideline

```dart
testWidgets('FsrvButton atende guidelines de tap target', (tester) async {
  await tester.pumpWidget(
    MaterialApp(home: Scaffold(body: FsrvButton(label: 'OK', onPressed: () {}))),
  );
  expect(tester, meetsGuideline(androidTapTargetGuideline));
  expect(tester, meetsGuideline(iOSTapTargetGuideline));
});
```

# Escalation

- Violação de contraste que conflita com identidade visual: escalar para Design + Accessibility Lead
- Componente de terceiros inacessível: abrir issue no upstream, documentar workaround
- Fluxo que não pode ser tornado acessível (ex: canvas interativo): documentar exceção + alternativa acessível

# Referências

- `.github/instructions/accessibility-standards.md` — requisitos WCAG 2.1 AA completos
- `.github/instructions/accessibility.instructions.md` — guia de implementação
- `.github/instructions/design-system-standards.md` — tokens de foco e contraste
