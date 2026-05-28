---
name: react-component-standards
description: Validar componentes React quanto a padrões corporativos, hooks e integração com design system.
category: build
appliesTo: [React]
version: 1.0.0
---

# Objetivo

Garantir que componentes React sigam os padrões corporativos de código, usem corretamente hooks, consumam design tokens e atendam requisitos de qualidade.

# Quando usar

- Ao criar novo componente React
- Ao refatorar componente existente
- Ao revisar PR com código React
- Ao integrar componente com design system

# Instruções

1. **Verificar functional component** — nunca class component. Export nomeado (não default)
2. **Props** — verificar TypeScript interface (não `type`), sem `any`, required vs optional claras
3. **Hooks** — validar uso correto:
   - `useState` para estado local simples
   - `useReducer` para estado complexo
   - `useEffect` somente para sincronização com sistemas externos
   - Custom hooks com prefixo `use` para lógica reutilizável
4. **Design tokens** — verificar consumo:
   - CSS custom properties (`var(--fiserv-*)`) ou Tailwind utilities
   - Nunca hardcoded hex, px para propriedades tokenizáveis
   - Componentes do design system importados de secondary entry points
5. **Performance** — verificar:
   - `React.memo` somente com profiling medido
   - Imports nomeados (tree-shakeable)
   - Code splitting para componentes/rotas pesadas
6. **Testes** — verificar:
   - React Testing Library com queries semânticas (`getByRole`, `getByLabelText`)
   - Padrão AAA (Arrange-Act-Assert)
   - Testes de comportamento, não de implementação
7. **Acessibilidade** — verificar:
   - HTML semântico (button, a, nav)
   - ARIA attributes quando necessário
   - Keyboard interactivity testada

# Checklist de verificação

- [ ] Functional component com export nomeado
- [ ] Props com TypeScript interface (sem `any`)
- [ ] Hooks usados corretamente (sem useEffect para derivações)
- [ ] Design tokens consumidos via CSS vars ou Tailwind (sem hardcode)
- [ ] Imports de secondary entry points (tree-shakeable)
- [ ] Testes com React Testing Library (queries semânticas)
- [ ] HTML semântico e ARIA adequado
- [ ] Storybook story existe (se componente compartilhado)

# Exemplos

## Bom: componente seguindo todos os padrões

```tsx
import { Button } from '@fiserv/design-system-react/components';

interface UserCardProps {
  user: User;
  onEdit?: (userId: string) => void;
}

export function UserCard({ user, onEdit }: UserCardProps) {
  return (
    <article className="bg-surface-200 p-4 rounded-md shadow-sm">
      <h3 className="text-lg font-semibold text-grey-800">{user.name}</h3>
      <p className="text-sm text-grey-600">{user.email}</p>
      {onEdit && (
        <Button variant="secondary" size="sm" onClick={() => onEdit(user.id)}>
          Editar
        </Button>
      )}
    </article>
  );
}
```

## Ruim: class component, hardcoded, any

```tsx
export default class UserCard extends React.Component<any> {
  render() {
    return (
      <div style={{ backgroundColor: '#F6F6F6', padding: '16px' }}>
        <div onClick={this.props.onEdit}>{this.props.user.name}</div>
      </div>
    );
  }
}
```

# Escalation

- Componente com > 200 linhas: avaliar decomposição
- Dependência de biblioteca não aprovada: consultar catálogo de dependências
- Pattern não coberto pelos padrões: consultar Design System Lead

# Referências

- `.github/instructions/react.instructions.md` — padrões React detalhados
- `.github/instructions/frontend-standards.md` — quality gates, CSS architecture
- `.github/instructions/design-system-standards.md` — tokens, componentes
