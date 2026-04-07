---
name: react
description: Instruções para desenvolvimento React seguindo padrões corporativos e design system FIDS.
appliesTo: [React]
version: 1.0.0
---

# React

Instruções obrigatórias para projetos React. Todo código React deve seguir estas convenções para garantir consistência, qualidade e integração com o design system FIDS/Fiserv.

## Stack padrão

| Ferramenta | Versão mínima | Propósito |
|------------|---------------|-----------|
| React | 18+ | UI library |
| TypeScript | 5.0+ | Tipagem estrita (`strict: true`) |
| Vite | 5+ | Build tool |
| Zustand | 4+ | State management global |
| React Hook Form | 7+ | Formulários |
| TanStack Query | 5+ | Data fetching e cache |
| React Testing Library | 14+ | Testes de componentes |
| Storybook | 8+ | Documentação de componentes |
| Tailwind CSS | 3.4+ | Utility-first CSS |

## Componentes

### Regras obrigatórias

1. **Functional components only** — nunca class components
2. **TypeScript**: interfaces para props (não `type alias`), sem `any`
3. **Export nomeado** (não default): `export function Button() {}`, não `export default function Button`
4. **Co-location**: componente, teste, story e styles no mesmo diretório

```tsx
// ✅ Correto
interface ButtonProps {
  variant?: 'primary' | 'secondary' | 'danger';
  size?: 'sm' | 'md' | 'lg';
  disabled?: boolean;
  children: React.ReactNode;
  onClick?: () => void;
}

export function Button({ variant = 'primary', size = 'md', disabled = false, children, onClick }: ButtonProps) {
  return (
    <button
      className={cn('fsrv-button', `fsrv-button--${variant}`, `fsrv-button--${size}`)}
      disabled={disabled}
      onClick={onClick}
    >
      {children}
    </button>
  );
}
```

```tsx
// ❌ Proibido
export default function Button(props: any) { ... }
```

### Props

- Propriedades obrigatórias: sem valor default
- Propriedades opcionais: com `?` e valor default na desestruturação
- `children`: usar `React.ReactNode` (não `JSX.Element`)
- Callbacks: prefixo `on` — `onClick`, `onChange`, `onSubmit`
- Render props: sufixo `render` — `renderHeader`, `renderItem`
- Nunca prop drilling > 2 níveis — usar context ou state manager

## Hooks

### Custom hooks

- Prefixo `use`: `useAuth`, `useDebounce`, `useDesignTokens`
- Extrair lógica reutilizável em hooks — nunca duplicar lógica entre componentes
- Hooks devem ter responsabilidade única
- Retornar objetos nomeados (não arrays) quando > 2 valores

### Regras de hooks nativos

| Hook | Quando usar | Quando evitar |
|------|------------|---------------|
| `useState` | Estado local simples | Estado derivável, estado compartilhado |
| `useReducer` | Estado complexo com múltiplas transições | Estado simples |
| `useEffect` | Sincronizar com sistemas externos (APIs, DOM) | Computar dados derivados, responder a eventos |
| `useMemo` | Cálculos caros com medição comprovada | "Otimização" prematura |
| `useCallback` | Callbacks passados a componentes memoizados | Uso genérico sem necessidade medida |
| `useRef` | Referências DOM, valores mutáveis sem re-render | Estado que deve triggar re-render |
| `useContext` | Valor compartilhado em subárvore pequena | Estado global (usar Zustand) |

## Design system integration

### Provider

```tsx
// App.tsx — configuração raiz
import { FiservProvider } from '@fiserv/design-system-react';

export function App() {
  return (
    <FiservProvider>
      <RouterProvider router={router} />
    </FiservProvider>
  );
}
```

### Consumo de tokens

```tsx
// ✅ Correto — usar tokens via CSS custom properties ou Tailwind
<div className="bg-[var(--fiserv-color-primary-500)] p-4 rounded-md">
  <span className="text-[var(--fiserv-color-grey-100)]">Texto</span>
</div>

// ✅ Correto — usar componentes do design system
import { Button } from '@fiserv/design-system-react/components';
<Button variant="primary" size="md">Salvar</Button>

// ❌ Proibido — hardcoded values
<div style={{ backgroundColor: '#FF6600', padding: '16px' }}>
```

## Testes

### React Testing Library

- Queries por ordem de prioridade: `getByRole` > `getByLabelText` > `getByText` > `getByTestId`
- `getByTestId` somente quando não há alternativa semântica
- Testar comportamento, não implementação
- Não testar detalhes internos de state

```tsx
// ✅ Correto
it('deve desabilitar o botão quando loading', () => {
  render(<SubmitButton loading />);
  expect(screen.getByRole('button', { name: /enviar/i })).toBeDisabled();
});

// ❌ Errado
it('deve setar state loading', () => {
  const { result } = renderHook(() => useSubmit());
  expect(result.current.loading).toBe(true);
});
```

### Estrutura de testes

- Padrão AAA (Arrange-Act-Assert)
- Nomear: `deve [comportamento esperado] quando [condição]`
- Mocking: `vi.mock()` para módulos, `vi.fn()` para funções
- Async: `waitFor`, `findByRole`, nunca `sleep()`

## Performance

- `React.memo()` somente com profiling medido — nunca por default
- `React.lazy()` + `Suspense` para rotas e componentes pesados
- Imports nomeados: `import { Button } from '@fiserv/design-system-react/components'` (não barrel)
- Prefetch: `<link rel="prefetch">` para rotas prováveis
- Lista longa: virtualização com `@tanstack/react-virtual`

## Estrutura de projeto

```
src/
├── components/
│   ├── atoms/
│   │   ├── Button/
│   │   │   ├── Button.tsx
│   │   │   ├── Button.test.tsx
│   │   │   └── Button.stories.tsx
│   ├── molecules/
│   └── organisms/
├── pages/
├── hooks/
├── services/
├── stores/              # Zustand stores
├── tokens/              # Overrides locais de tokens (se necessário)
├── i18n/
├── routes/
│   └── router.tsx
└── App.tsx
```

## Referências

- `standards/frontend-standards.md`
- `standards/design-system-standards.md`
- `standards/accessibility-standards.md`
- `instructions/design-tokens.instructions.md`
- `instructions/storybook.instructions.md`
