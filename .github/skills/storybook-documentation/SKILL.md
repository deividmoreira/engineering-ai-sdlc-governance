---
name: storybook-documentation
description: Validar documentação de componentes via Storybook (CSF 3.0, autodocs, play functions).
category: build
appliesTo: [React, Angular]
version: 1.0.0
---

# Objetivo

Garantir que todo componente compartilhado tenha documentação Storybook completa com stories obrigatórias, autodocs, controls interativos e testes de interação via play functions.

# Quando usar

- Ao criar novo componente sem stories
- Ao atualizar componente existente (verificar se stories refletem as mudanças)
- Ao revisar PR com componentes sem cobertura de Storybook
- Ao auditar documentação do design system

# Instruções

1. **Formato CSF 3.0** — verificar uso de `meta` + `StoryObj`:
   - `const meta: Meta<Component>` com `title`, `component`, `tags`
   - `export default meta`
   - Cada story como `export const NomeDaStory: Story = { ... }`
2. **Autodocs** — verificar tag obrigatória:
   - `tags: ['autodocs']` presente no meta
3. **Stories mínimas** — verificar 4 stories obrigatórias:
   - `Default` — estado padrão com props mínimas
   - `AllVariants` — demonstra todas as variantes (primary, secondary, etc.)
   - `Interactive` — com controls habilitados para exploração
   - `Accessibility` — demonstra keyboard e ARIA, com play function
4. **ArgTypes** — verificar configuração de controls:
   - `control`: tipo adequado (`select`, `boolean`, `text`)
   - `description`: propósito da prop
   - `options`: valores para selects
   - Categorização: `table.category` agrupando por Appearance, State, Events, Accessibility
5. **Decorators** — verificar provider do design system:
   - React: `FiservProvider` wrapper
   - Angular: `applicationConfig({ providers: [provideFiservThemeConfig()] })`
6. **Play functions** — para stories de interação:
   - `within(canvasElement)` (nunca `screen`)
   - Queries semânticas (`getByRole`, `getByLabelText`)
   - `step()` para organizar ações
7. **Organização** — título segue Atomic Design:
   - `Atoms/Button`, `Molecules/SearchBar`, `Organisms/DataTable`

# Checklist de verificação

- [ ] Formato CSF 3.0 com `meta` + `StoryObj`
- [ ] `tags: ['autodocs']` presente
- [ ] Story `Default` existe
- [ ] Story `AllVariants` demonstra todas as variantes
- [ ] Story `Interactive` tem controls habilitados
- [ ] Story `Accessibility` com play function testando keyboard
- [ ] ArgTypes com description e control type
- [ ] Decorator com provider do design system
- [ ] Título organizado por Atomic Design level
- [ ] Visual regression configurado (chromatic viewports)

# Exemplos

## Bom: stories completas com play function

```tsx
const meta: Meta<typeof StatusChip> = {
  title: 'Atoms/StatusChip',
  component: StatusChip,
  tags: ['autodocs'],
  argTypes: {
    status: {
      control: 'select',
      options: ['active', 'inactive', 'pending'],
      description: 'Status exibido no chip',
      table: { category: 'Appearance' },
    },
  },
  decorators: [(Story) => <FiservProvider><Story /></FiservProvider>],
};

export const Default: Story = { args: { status: 'active' } };
export const AllVariants: Story = {
  render: () => (
    <div className="flex gap-2">
      <StatusChip status="active" />
      <StatusChip status="inactive" />
      <StatusChip status="pending" />
    </div>
  ),
};
export const Interactive: Story = { args: { status: 'active' } };
export const Accessibility: Story = {
  args: { status: 'active' },
  play: async ({ canvasElement }) => {
    const canvas = within(canvasElement);
    const chip = canvas.getByRole('status');
    expect(chip).toHaveAccessibleName();
  },
};
```

## Ruim: sem autodocs, sem variantes, sem play function

```tsx
export default { title: 'StatusChip', component: StatusChip };
export const Default = () => <StatusChip status="active" />;
```

# Escalation

- Componente sem stories há > 1 sprint: bloqueante para próximo release
- Dificuldade em criar play function para componente complexo: consultar testing team

# Referências

- `.github/instructions/storybook.instructions.md` — guia detalhado de Storybook
- `.github/instructions/design-system-standards.md` — requisitos de Storybook
- `.github/instructions/accessibility-standards.md` — keyboard patterns por componente
