---
name: component-api-review
description: Revisar APIs de componentes para consistência cross-framework e composabilidade.
category: design
appliesTo: [React, Angular, Flutter]
version: 1.0.0
---

# Objetivo

Garantir que componentes do design system tenham APIs consistentes entre frameworks, sigam as regras de composição e atendam requisitos de acessibilidade.

# Quando usar

- Ao criar novo componente no design system
- Ao adicionar/alterar props/inputs de componente existente
- Ao portar componente de um framework para outro
- Ao fazer breaking change em component API

# Instruções

1. **Validar naming** — componente segue padrão de nomes:
   - React: PascalCase (`Button`, `StatusChip`). Prefixo `Fsrv` para design system
   - Angular: selector `fsrv-{kebab-case}` (`fsrv-button`, `fsrv-status-chip`)
   - Flutter: PascalCase com prefixo `Fsrv` (`FsrvButton`, `FsrvStatusChip`)

2. **Revisar props/inputs** — verificar cada propriedade:
   - TypeScript: interface explícita (não `type` alias, nunca `any`)
   - Props obrigatórias vs opcionais claramente definidas
   - Valores default documentados
   - Usar union types para variantes (`'primary' | 'secondary' | 'danger'`)
   - Nunca aceitar `string` genérico quando há opcões finitas

3. **Validar variantes** — prop `variant` quando aplicável:
   - Valores padrão: `primary`, `secondary`, `info`, `success`, `warn`, `danger`, `contrast`
   - Mesmos valores em todos os frameworks

4. **Validar tamanhos** — prop `size` quando aplicável:
   - Valores padrão: `sm`, `md`, `lg`
   - Mesmos valores em todos os frameworks

5. **Composição e slots** — verificar suporte a composição:
   - React: `children` prop com tipo `React.ReactNode`
   - Angular: `<ng-content>` com seletores para slots
   - Flutter: child/children widgets

6. **Eventos/callbacks** — verificar naming:
   - React: prefixo `on` (`onClick`, `onChange`, `onSubmit`)
   - Angular: sufixo descritivo (`(click)`, `(valueChange)`, `(submit)`)
   - Flutter: prefixo `on` (`onPressed`, `onChanged`, `onSubmitted`)

7. **Acessibilidade** — verificar props de a11y:
   - `aria-label` / `ariaLabel` aceito como prop
   - `role` configurável quando aplicável
   - `disabled` / `aria-disabled` suportados
   - `id` passível de override (para `aria-labelledby`)

8. **Paridade cross-framework** — mesma component API (adaptada ao idioma do framework)

# Checklist de verificação

- [ ] Nome do componente segue convenção do framework
- [ ] Props/inputs usam TypeScript interfaces (nunca `any`)
- [ ] Variantes usam union type (`'primary' | 'secondary' | ...`)
- [ ] Tamanhos usam union type (`'sm' | 'md' | 'lg'`)
- [ ] Suporte a composição (children/ng-content/child)
- [ ] Eventos seguem naming convention do framework
- [ ] Props de acessibilidade disponíveis (aria-label, role, disabled)
- [ ] API equivalente nos frameworks implementados
- [ ] Valores default documentados

# Exemplos

## Bom: API consistente entre frameworks

```tsx
// React
interface ButtonProps {
  variant?: 'primary' | 'secondary' | 'danger';
  size?: 'sm' | 'md' | 'lg';
  disabled?: boolean;
  children: React.ReactNode;
  onClick?: () => void;
  'aria-label'?: string;
}
```

```typescript
// Angular
@Component({ selector: 'fsrv-button' })
export class ButtonComponent {
  readonly variant = input<'primary' | 'secondary' | 'danger'>('primary');
  readonly size = input<'sm' | 'md' | 'lg'>('md');
  readonly disabled = input(false);
  readonly clicked = output<void>();
}
// Template: <ng-content />
```

```dart
// Flutter
class FsrvButton extends StatelessWidget {
  const FsrvButton({
    super.key,
    required this.child,
    this.variant = FsrvButtonVariant.primary,
    this.size = FsrvButtonSize.md,
    this.disabled = false,
    this.onPressed,
    this.semanticsLabel,
  });
}
```

## Ruim: API inconsistente, sem tipagem

```tsx
// React — props genéricas, sem tipagem
export function Button(props: any) { ... }

// Angular — naming inconsistente
@Input() type: string;      // deveria ser 'variant'
@Input() btnSize: string;   // deveria ser 'size', tipo union
```

# Escalation

- Componente com > 15 props: avaliar decomposição com Design Lead
- Breaking change em componente usado em > 5 projetos: exigir ADR + migration guide
- Conflito de API entre frameworks: escalar para Design System Lead

# Referências

- `.github/instructions/design-system-standards.md` — regras de API de componentes
- `.github/instructions/frontend-standards.md` — atomic design, composição
- `.github/instructions/accessibility-standards.md` — requisitos de a11y por componente
