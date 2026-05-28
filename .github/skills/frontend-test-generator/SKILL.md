---
name: frontend-test-generator
description: Gerar testes de componentes frontend usando React Testing Library, Angular TestBed ou Flutter widget tests.
category: test
appliesTo: [React, Angular, Flutter]
version: 1.0.0
---

# Objetivo

Gerar testes automatizados de alta qualidade para componentes frontend, usando as bibliotecas de teste padrão de cada framework, com foco em comportamento, acessibilidade e cobertura.

# Quando usar

- Ao criar novo componente frontend sem testes
- Ao adicionar funcionalidade a componente existente
- Ao validar cobertura de testes de componente
- Ao corrigir bug e garantir teste de regressão

# Instruções

1. **Identificar cenários de teste** — para cada componente, cobrir:
   - Estado padrão (render correto com props mínimas)
   - Todas as variantes visuais (primary, secondary, disabled, etc.)
   - Interações do usuário (click, type, select, keyboard)
   - Estados de erro (validação, loading, empty)
   - Edge cases (props undefined, lista vazia, texto longo)
   - Acessibilidade (keyboard navigation, ARIA states)

2. **Selecionar framework de teste**:
   - React: React Testing Library (`@testing-library/react`)
   - Angular: Spectator (preferido) ou TestBed
   - Flutter: `flutter_test` (widget tests)

3. **Queries semânticas (web)** — ordem de prioridade:
   - `getByRole` > `getByLabelText` > `getByPlaceholderText` > `getByText` > `getByTestId`
   - `getByTestId` somente como último recurso

4. **Padrão AAA** — Arrange, Act, Assert:
   ```
   // Arrange — preparar o cenário
   // Act — executar a ação
   // Assert — verificar o resultado
   ```

5. **Naming** — `deve [comportamento] quando [condição]`:
   - ✅ `deve desabilitar o botão quando loading é true`
   - ❌ `testa botão`, `botão funciona`

6. **Mock strategy**:
   - React: `vi.mock()` para módulos, `vi.fn()` para callbacks
   - Angular: Spectator `createMock()` ou `ng-mocks`
   - Flutter: `MockClass` com `mocktail`

7. **Testes de acessibilidade** — incluir pelo menos 1 teste a11y por componente:
   - React: `expect(container).toHaveNoViolations()` (jest-axe)
   - Angular: verificar ARIA attributes e keyboard
   - Flutter: `expect(tester, meetsGuideline(androidTapTargetGuideline))`

# Checklist de verificação

- [ ] Teste de render padrão (props mínimas)
- [ ] Teste de cada variante visual
- [ ] Teste de interação (click, type, keyboard)
- [ ] Teste de estado de erro / loading / empty
- [ ] Teste de acessibilidade (role, aria, keyboard)
- [ ] Padrão AAA seguido
- [ ] Naming descritivo com `deve ... quando ...`
- [ ] Queries semânticas (getByRole preferido sobre getByTestId)
- [ ] Mocks adequados (serviços, APIs)
- [ ] Sem dependência de implementação interna

# Exemplos

## React — React Testing Library

```tsx
import { render, screen } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { SearchBar } from './SearchBar';

describe('SearchBar', () => {
  it('deve chamar onSearch quando usuário digita e pressiona Enter', async () => {
    // Arrange
    const onSearch = vi.fn();
    render(<SearchBar onSearch={onSearch} />);
    const input = screen.getByRole('searchbox', { name: /buscar/i });

    // Act
    await userEvent.type(input, 'teste{Enter}');

    // Assert
    expect(onSearch).toHaveBeenCalledWith('teste');
  });

  it('deve desabilitar input quando disabled', () => {
    render(<SearchBar disabled onSearch={vi.fn()} />);
    expect(screen.getByRole('searchbox')).toBeDisabled();
  });
});
```

## Angular — Spectator

```typescript
describe('StatusChipComponent', () => {
  let spectator: Spectator<StatusChipComponent>;
  const createComponent = createComponentFactory({
    component: StatusChipComponent,
  });

  it('deve exibir label do status ativo', () => {
    spectator = createComponent({ props: { status: 'active' } });
    expect(spectator.query('[data-status]')).toHaveText('Active');
  });

  it('deve ter aria-label quando status muda', () => {
    spectator = createComponent({ props: { status: 'error' } });
    expect(spectator.query('[role="status"]')).toHaveAttribute('aria-label', 'Error');
  });
});
```

## Flutter — Widget tests

```dart
testWidgets('deve exibir label do botão', (tester) async {
  await tester.pumpWidget(
    MaterialApp(home: Scaffold(body: FsrvButton(label: 'Salvar', onPressed: () {}))),
  );
  expect(find.text('Salvar'), findsOneWidget);
});

testWidgets('deve chamar onPressed ao tap', (tester) async {
  var pressed = false;
  await tester.pumpWidget(
    MaterialApp(home: Scaffold(body: FsrvButton(label: 'OK', onPressed: () => pressed = true))),
  );
  await tester.tap(find.text('OK'));
  expect(pressed, isTrue);
});
```

# Escalation

- Componente sem teste possível (dependência de browser API, canvas, WebGL): documentar e propor mock strategy
- Cobertura < 90% com todos os cenários cobertos: revisar se há lógica que deve ser extraída

# Referências

- `.github/instructions/testing.instructions.md` — padrões de testes multi-stack
- `.github/instructions/testing-strategy.md` — pirâmide de testes
- `.github/instructions/frontend-standards.md` — quality gates frontend
