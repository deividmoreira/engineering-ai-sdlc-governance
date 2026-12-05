---
name: storybook
description: Instruções para documentação de componentes com Storybook seguindo padrões corporativos.
appliesTo: [React, Angular]
version: 1.0.0
---

# Storybook

Instruções obrigatórias para documentação de componentes via Storybook. Todo componente compartilhado do design system deve ter stories que sirvam como documentação viva, playground interativo e base para visual regression.

## Formato — CSF 3.0

Usar Component Story Format 3.0 com `meta` + `StoryObj`:

### React

```tsx
// Button.stories.tsx
import type { Meta, StoryObj } from '@storybook/react';
import { Button } from './Button';

const meta: Meta<typeof Button> = {
  title: 'Atoms/Button',
  component: Button,
  tags: ['autodocs'],              // ← OBRIGATÓRIO
  argTypes: {
    variant: {
      control: 'select',
      options: ['primary', 'secondary', 'danger', 'success', 'warn', 'contrast'],
      description: 'Variante visual do botão',
    },
    size: {
      control: 'select',
      options: ['sm', 'md', 'lg'],
      description: 'Tamanho do botão',
    },
    disabled: {
      control: 'boolean',
      description: 'Estado desabilitado',
    },
  },
  decorators: [
    (Story) => (
      <FiservProvider>
        <Story />
      </FiservProvider>
    ),
  ],
};

export default meta;
type Story = StoryObj<typeof Button>;
```

### Angular

```typescript
// button.stories.ts
import type { Meta, StoryObj } from '@storybook/angular';
import { ButtonComponent } from './button.component';

const meta: Meta<ButtonComponent> = {
  title: 'Atoms/Button',
  component: ButtonComponent,
  tags: ['autodocs'],
  decorators: [
    applicationConfig({
      providers: [provideFiservThemeConfig()],
    }),
  ],
  argTypes: {
    variant: {
      control: 'select',
      options: ['primary', 'secondary', 'danger'],
    },
  },
};

export default meta;
type Story = StoryObj<ButtonComponent>;
```

## Stories obrigatórias por componente

Todo componente compartilhado deve ter no mínimo 4 stories:

### 1. Default

Estado padrão com props mínimas:

```tsx
export const Default: Story = {
  args: {
    children: 'Button',
  },
};
```

### 2. AllVariants

Demonstra todas as variantes:

```tsx
export const AllVariants: Story = {
  render: () => (
    <div style={{ display: 'flex', gap: '8px', flexWrap: 'wrap' }}>
      {(['primary', 'secondary', 'danger', 'success', 'warn', 'contrast'] as const).map(variant => (
        <Button key={variant} variant={variant}>{variant}</Button>
      ))}
    </div>
  ),
};
```

### 3. Interactive

Com controls habilitados para exploração:

```tsx
export const Interactive: Story = {
  args: {
    children: 'Click me',
    variant: 'primary',
    size: 'md',
    disabled: false,
  },
};
```

### 4. Accessibility

Demonstra keyboard navigation e ARIA:

```tsx
export const Accessibility: Story = {
  args: {
    children: 'Accessible Button',
    'aria-label': 'Botão de ação principal',
  },
  play: async ({ canvasElement }) => {
    const canvas = within(canvasElement);
    const button = canvas.getByRole('button');

    // Verificar que o botão é focusável via teclado
    await userEvent.tab();
    expect(button).toHaveFocus();

    // Verificar ativação por Enter
    await userEvent.keyboard('{Enter}');

    // Verificar ativação por Space
    await userEvent.keyboard(' ');
  },
};
```

## Organização de stories

### Hierarquia de títulos

```
Atoms/Button
Atoms/Input
Atoms/Checkbox
Molecules/SearchBar
Molecules/FormField
Organisms/DataTable
Organisms/Sidebar
Templates/DashboardLayout
```

- Seguir a classificação Atomic Design definida em `.github/instructions/frontend-standards.md`
- Prefixo = nível do Atomic Design
- Sufixo = nome do componente

### Localização de arquivos

Stories podem ser co-locadas com o componente ou em diretório separado:

```
# Opção A — co-locadas (preferida)
components/atoms/Button/
├── Button.tsx
├── Button.test.tsx
└── Button.stories.tsx

# Opção B — diretório separado
stories/
├── atoms/
│   └── Button.stories.tsx
├── molecules/
└── organisms/
```

## Args e controls

### ArgTypes obrigatórios

Todo argType deve ter:
- `control`: tipo de controle (`select`, `boolean`, `text`, `color`, `number`, `object`)
- `description`: propósito da prop (aparece na tab Docs)
- `options`: valores possíveis (para `select`)
- `table.defaultValue`: valor default (se aplicável)

### Categorização de args

```tsx
argTypes: {
  // Agrupados em categorias na tab Controls
  variant: { control: 'select', table: { category: 'Appearance' } },
  size: { control: 'select', table: { category: 'Appearance' } },
  disabled: { control: 'boolean', table: { category: 'State' } },
  onClick: { action: 'clicked', table: { category: 'Events' } },
  'aria-label': { control: 'text', table: { category: 'Accessibility' } },
},
```

## Play functions — interaction tests

Play functions servem como testes de interação dentro do Storybook:

```tsx
export const FormSubmission: Story = {
  play: async ({ canvasElement, step }) => {
    const canvas = within(canvasElement);

    await step('Preencher formulário', async () => {
      await userEvent.type(canvas.getByLabelText('Nome'), 'João Silva');
      await userEvent.type(canvas.getByLabelText('Email'), 'joao@fiserv.com');
    });

    await step('Submeter formulário', async () => {
      await userEvent.click(canvas.getByRole('button', { name: /enviar/i }));
    });

    await step('Verificar feedback', async () => {
      expect(canvas.getByText('Enviado com sucesso')).toBeInTheDocument();
    });
  },
};
```

### Regras para play functions

- Usar `step()` para organizar ações em blocos nomeados
- Usar `within(canvasElement)` (nunca `screen` global)
- Queries semânticas: `getByRole`, `getByLabelText`, `getByText`
- Testar keyboard navigation nos stories de Accessibility
- Testar erro states (validação, loading, empty)

## Decorators

### Theme decorator (obrigatório)

Todo story deve renderizar dentro do provider do design system:

**React**: `FiservProvider` wrapper
**Angular**: `applicationConfig({ providers: [provideFiservThemeConfig()] })`

### Viewport decorator (quando necessário)

```tsx
// Para stories responsivas
parameters: {
  viewport: {
    viewports: {
      mobile: { name: 'Mobile', styles: { width: '375px', height: '667px' } },
      tablet: { name: 'Tablet', styles: { width: '768px', height: '1024px' } },
      desktop: { name: 'Desktop', styles: { width: '1440px', height: '900px' } },
    },
  },
},
```

## Visual regression — Chromatic

### Configuração

- Chromatic (ou Percy) integrado ao CI
- Snapshot de todas as stories em cada PR
- Diff visual revisado antes de merge

### Viewports para snapshots

```tsx
// No meta do story
parameters: {
  chromatic: {
    viewports: [375, 768, 1440],  // Mobile, Tablet, Desktop
  },
},
```

### Stories que não devem ter snapshot

```tsx
export const AnimatedExample: Story = {
  parameters: {
    chromatic: { disableSnapshot: true },  // Animações causam diffs falsos
  },
};
```

## Addons obrigatórios

| Addon | Propósito |
|-------|-----------|
| `@storybook/addon-essentials` | Docs, Controls, Actions, Viewport, Backgrounds |
| `@storybook/addon-a11y` | Verificação de acessibilidade (axe-core) |
| `@storybook/addon-interactions` | Play function debugging |
| `@storybook/test` | Assertions com `expect`, `userEvent`, etc. |
| `@chromatic-com/storybook` | Visual regression (ou Percy equivalent) |

## Deploy

- Storybook buildado e deployado automaticamente em cada branch (CI)
- URL publicada no README do repositório
- Storybook de `main` = documentação oficial do design system

## Referências

- `.github/instructions/design-system-standards.md` — tokens, componentes, theming
- `.github/instructions/accessibility-standards.md` — WCAG 2.1 AA
- `.github/instructions/react.instructions.md` — padrões React
- `.github/instructions/angular.instructions.md` — padrões Angular
