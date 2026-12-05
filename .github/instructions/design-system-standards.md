# Design System Standards

Padrão corporativo para design systems baseado no **FIDS (Fiserv Integrated Design System)** e no **Fiserv Brand Standards**. Todo projeto frontend (React, Angular, Flutter) deve seguir estes padrões para garantir consistência visual, acessibilidade e paridade cross-framework.

---

## Arquitetura de design tokens

### Modelo de camadas

O design system segue uma arquitetura de **3 camadas de tokens**, do genérico ao específico:

```
┌─────────────────────────────────┐
│       Component Tokens          │  ← Tokens por componente (button, input, table...)
│     (ex: button.primary.bg)     │
├─────────────────────────────────┤
│         Brand Tokens            │  ← Override da marca (Fiserv, Alliances...)
│  (ex: primary-500 = #FF6600)   │
├─────────────────────────────────┤
│          Base Tokens            │  ← Fundação: cores neutras, tipografia, espaçamento
│  (ex: grey-500, spacing-md)    │
└─────────────────────────────────┘
```

**Implementação de referência**: `fiserv-design-system-angular`
- Base tokens: `src/config/base-preset.ts`
- Brand tokens: `src/config/fiserv-preset.ts` (usa `definePreset()` sobre base)
- Component tokens: `src/config/components/*.ts` (tipados via PrimeNG design tokens)

### Convenção de nomenclatura de tokens

Formato: `{categoria}-{propriedade}-{variante}-{estado}`

| Segmento | Exemplos | Obrigatório |
|----------|----------|-------------|
| Categoria | `color`, `spacing`, `font`, `border`, `shadow`, `z` | Sim |
| Propriedade | `primary`, `surface`, `text`, `size`, `weight`, `radius` | Sim |
| Variante | `100`–`900`, `sm`, `md`, `lg`, `xl` | Quando aplicável |
| Estado | `hover`, `active`, `disabled`, `focus` | Quando aplicável |

**Exemplos válidos**:
- `color-primary-500`, `color-grey-300`, `color-danger-600`
- `spacing-xs`, `spacing-md`, `spacing-xl`
- `font-size-sm`, `font-weight-bold`
- `border-radius-lg`, `shadow-overlay-modal`

**Proibido**:
- Nomes genéricos sem categoria: `primary`, `large`, `main-color`
- Valores hardcoded no lugar de tokens: `#FF6600`, `16px`, `8px`
- Nomes em idioma diferente de inglês: `cor-primaria`, `tamanho-grande`

---

## Paleta de cores — FIDS / Fiserv Brand

### Escala de cinza (Neutros)

| Token | Valor | Uso |
|-------|-------|-----|
| `color-grey-100` | `#FFFFFF` | Background principal |
| `color-grey-200` | `#F6F6F6` | Background secundário, cards |
| `color-grey-300` | `#E8E8E8` | Bordas leves, dividers |
| `color-grey-400` | `#DBDBDB` | Bordas, inputs desabilitados |
| `color-grey-500` | `#AEAEAE` | Texto placeholder, ícones inativos |
| `color-grey-600` | `#666666` | Texto secundário |
| `color-grey-700` | `#333333` | Texto primário |
| `color-grey-800` | `#000000` | Texto de ênfase máxima |

### Cores semânticas (6 famílias × 9 tints)

Cada família possui tints de `100` (mais claro) a `800` (mais escuro). Valores-chave:

| Família | 100 | 200 | 500 | 600 | 700 | 800 | Uso semântico |
|---------|-----|-----|-----|-----|-----|-----|---------------|
| **Blue** | `#EAF3F9` | `#D5E8F4` | `#6699CC` | `#2E8BC9` | `#256FA1` | `#2B5681` | Informação, links |
| **Purple** | `#FAEDF9` | `#F5DDF2` | `#CF86C6` | `#CF53C0` | `#822E78` | `#4F1C49` | Destaques, badges |
| **Green** | `#EBFAF2` | `#D8F5E5` | `#8AE5B1` | `#3DCC7B` | `#219653` | `#166337` | Sucesso, confirmações |
| **Yellow** | `#FFF9E7` | `#FEF3CF` | `#FFDB66` | `#FCC40F` | `#C99D0C` | `#7D6207` | Alertas, avisos |
| **Red** | `#FFEEEE` | `#FFDEDE` | `#FF8C8C` | `#FE5A59` | `#CC4747` | `#802D2D` | Erro, perigo, destrutivas |
| **Orange (Brand)** | Gerado | Gerado | Gerado | `#FF6600` | Gerado | Gerado | Cor primária da marca Fiserv |

### Cor primária da marca

- **Fiserv Brand Orange**: `#FF6600`
- Shades gerados automaticamente via `generateColorShades()` no fiserv-preset
- Deve ser usada como `color-primary-*` em todos os frameworks
- Extensibilidade: outras marcas (ex: Alliances) podem sobrescrever o preset brand sem alterar base ou component tokens

---

## Tipografia

### Font stack

| Contexto | Fonte principal | Fallback |
|----------|----------------|----------|
| Interface (UI) | Inter | -apple-system, BlinkMacSystemFont, Segoe UI, Roboto, sans-serif |
| Código (monospace) | JetBrains Mono | Fira Code, Consolas, monospace |

### Escala tipográfica

| Token | Tamanho | Line-height | Uso |
|-------|---------|-------------|-----|
| `font-size-xs` | 12px | 1.5 | Captions, labels auxiliares |
| `font-size-sm` | 14px | 1.5 | Texto secundário, helpers |
| `font-size-md` | 16px | 1.5 | Texto padrão (body), form fields |
| `font-size-lg` | 18px | 1.4 | Subtítulos, ênfase |
| `font-size-xl` | 20px | 1.3 | Headings H4 |
| `font-size-2xl` | 24px | 1.3 | Headings H3 |
| `font-size-3xl` | 30px | 1.2 | Headings H2 |
| `font-size-4xl` | 36px | 1.2 | Headings H1 |

### Pesos

| Token | Valor | Uso |
|-------|-------|-----|
| `font-weight-regular` | 400 | Texto normal |
| `font-weight-medium` | 500 | Labels, emphasis |
| `font-weight-semibold` | 600 | Subtítulos |
| `font-weight-bold` | 700 | Headings |

---

## Espaçamento

Grid base de **4px**. Todos os espaçamentos são múltiplos:

| Token | Valor | Uso |
|-------|-------|-----|
| `spacing-none` | 0 | Sem espaçamento |
| `spacing-xs` | 4px | Gaps internos, padding mínimo |
| `spacing-sm` | 8px | Padding compacto, gaps entre ícone e texto |
| `spacing-md` | 16px | Padding padrão, gaps entre elementos |
| `spacing-lg` | 24px | Seções internas |
| `spacing-xl` | 32px | Seções externas, padding de modais |
| `spacing-2xl` | 48px | Separação de blocos |
| `spacing-3xl` | 64px | Separação de seções de página |

---

## Border radius

| Token | Valor | Uso |
|-------|-------|-----|
| `border-radius-none` | 0 | Sem arredondamento |
| `border-radius-xs` | 2px | Badges, tags |
| `border-radius-sm` | 4px | Inputs, botões compactos |
| `border-radius-md` | 6px | Cards, botões padrão |
| `border-radius-lg` | 8px | Modais, dropdowns |
| `border-radius-xl` | 12px | Tooltips, chips |
| `border-radius-full` | 9999px | Avatares circulares |

---

## Sombras (Elevation)

| Token | Uso |
|-------|-----|
| `shadow-none` | Sem sombra |
| `shadow-sm` | Cards, elevação leve |
| `shadow-md` | Dropdowns, popovers (padding 16px) |
| `shadow-lg` | Modais, dialogs (padding 32px) |
| `shadow-xl` | Elementos flutuantes de destaque |

---

## Breakpoints (Responsive)

| Token | Valor | Uso |
|-------|-------|-----|
| `breakpoint-xs` | 320px | Mobile small |
| `breakpoint-sm` | 576px | Mobile large |
| `breakpoint-md` | 768px | Tablet |
| `breakpoint-lg` | 1024px | Desktop |
| `breakpoint-xl` | 1440px | Desktop wide |

Abordagem: **mobile-first** — estilos base são para mobile, media queries adicionam complexidade para telas maiores.

---

## Transições e animações

| Token | Valor | Uso |
|-------|-------|-----|
| `transition-duration-fast` | 150ms | Hovers, toggles |
| `transition-duration-normal` | 200ms | Transições padrão |
| `transition-duration-slow` | 300ms | Modais, drawers |
| `transition-easing` | ease-in-out | Curva padrão |

- Respeitar `prefers-reduced-motion`: desativar animações quando o usuário prefere movimento reduzido

---

## Governança de componentes

### Inventário mínimo de componentes por framework

Todo design system framework (React, Angular, Flutter) deve implementar no mínimo os seguintes 20 componentes core:

| Categoria | Componentes |
|-----------|------------|
| **Form** | Button, Input Text, Select, Checkbox, Radiobutton, Textarea, Datepicker, Password |
| **Display** | Table, Chip, Divider, Icon, Tooltip, Panel |
| **Navigation** | Tabs, Sidebar Menu, Back Button |
| **Feedback** | Dialog/Modal, Toast, Loading |

### API de componentes — regras

1. **Naming**: PascalCase para componentes (`FsrvButton`), kebab-case para prefixo de selector (`fsrv-button`)
2. **Props/Inputs**: TypeScript interfaces explícitas, sem `any`. Propriedades obrigatórias vs opcionais claras
3. **Eventos**: Prefixo `on` em React (`onClick`), sufixo `Change`/`Click` em Angular (`(valueChange)`), callbacks nomeados em Flutter (`onPressed`)
4. **Slots/Children**: Suporte a composição (children em React, `ng-content` em Angular, child/children widgets em Flutter)
5. **Variantes**: Usar prop `variant` (não classes CSS diretamente). Valores: `primary`, `secondary`, `info`, `success`, `warn`, `danger`, `contrast`
6. **Tamanhos**: Usar prop `size`. Valores: `sm`, `md`, `lg`
7. **Acessibilidade**: Toda prop de acessibilidade (`aria-label`, `role`, etc.) deve ser passível de override pelo consumidor

### CSS Layer ordering (Web — React/Angular)

```css
@layer global-style, base, tailwind-base, fiserv, utilities, tailwind-utilities;
```

- `global-style`: Reset global, fontes, variáveis CSS
- `base`: Tokens primitivos (base-preset)
- `tailwind-base`: Base do Tailwind
- `fiserv`: Estilos de componentes do design system (maior prioridade que Tailwind base)
- `utilities`: Utilidades do design system
- `tailwind-utilities`: Utilidades do Tailwind (máxima prioridade para overrides)

### Prefixo CSS

- CSS variables: `--fiserv-{token}` (ex: `--fiserv-color-primary-500`)
- Classes CSS: `fiserv-{component}` (evitar conflito com PrimeNG core)

---

## Theming e extensibilidade

### Modelo de presets

```
BasePreset (tokens agnósticos de marca)
    └── FiservPreset (override com #FF6600 + cor primária)
    └── AlliancesPreset (override com outra marca)
```

- **Criação de novo preset**: Estender base com `definePreset(BasePreset, { primitive: { ... } })`
- **Nunca alterar BasePreset diretamente** para customizações de marca
- **Variáveis de ambiente**: Preset selecionado via configuração do provider, não em build time

### Dark mode

- **Status atual**: Desabilitado (`darkModeSelector: ''` no Fiserv preset)
- **Preparação**: Todos os tokens devem ter equivalente semântico (não `white`/`black`, mas `surface`/`on-surface`) para futura habilitação
- **Quando habilitar**: Somente com aprovação de Design + Engineering Enablement

---

## Storybook

### Requisitos obrigatórios

1. **Toda componente compartilhada** deve ter Storybook stories (React, Angular)
2. **Formato**: CSF 3.0 (Component Story Format) com `meta` + `StoryObj`
3. **Stories mínimas por componente**:
   - Default (estado padrão)
   - Todas as variantes (`primary`, `secondary`, `danger`, etc.)
   - Interactive (com controls/knobs)
   - Accessibility (demonstração de keyboard navigation e ARIA)
4. **Autodocs**: Todo componente deve ter `tags: ['autodocs']` no meta
5. **Visual regression**: Snapshots Chromatic/Percy para todas as stories
6. **Flutter**: Usa golden tests (não Storybook). Catálogo de widgets via Widgetbook ou equivalente

### Deploy

- Storybook deve ser deployado automaticamente no CI para cada branch
- URL do Storybook publicada no README do repositório

---

## Versionamento do design system

### Semver para tokens e componentes

| Tipo de mudança | Versão | Exemplo |
|----------------|--------|---------|
| Novo token ou componente | Minor | 1.1.0 |
| Fix de token ou componente | Patch | 1.1.1 |
| Remoção de token ou componente | Major | 2.0.0 |
| Renomeação de token | Major | 2.0.0 |
| Alteração de valor default | Minor (se compatível), Major (se breaking) | — |

### Obrigações em breaking changes

- Migration guide documentado em `MIGRATION.md`
- Período de deprecação mínimo de 1 release (ex: v1.x marca como `@deprecated`, v2.0 remove)
- Comunicação via changelog e canal de engineering

---

## Paridade cross-framework

### Regras de paridade

| Aspecto | Obrigatório | Verificação |
|---------|-------------|-------------|
| Mesmo conjunto de tokens (nomes e valores) | Sim | Code review + skill `design-token-review` |
| Mesma paleta de cores | Sim | Automatizada (comparação de JSON/preset) |
| Mesmos breakpoints | Sim | Code review |
| Mesmas variantes de componente | Sim | Checklist de release |
| Mesmos estados interativos | Sim | Visual regression cross-framework |
| Mesma API de props (adaptada ao idioma do framework) | Sim | Code review + skill `component-api-review` |

### Processo de release cross-framework

1. Alteração aprovada em 1 framework
2. Tickets criados para os demais frameworks
3. Todos os frameworks atualizados antes de release major
4. Visual regression comparativo entre frameworks

---

## Referências

- `.github/instructions/frontend-standards.md` — standards de código frontend
- `.github/instructions/accessibility-standards.md` — WCAG 2.1 AA
- `.github/instructions/design-tokens.instructions.md` — guia de consumo de tokens
- `.github/instructions/storybook.instructions.md` — guia de documentação Storybook
- `.github/instructions/guardrails.md` — guardrails GR-FDS
