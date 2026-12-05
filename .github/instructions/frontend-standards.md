# Frontend Standards

Padrões obrigatórios de código, arquitetura e qualidade para todos os projetos frontend (React, Angular, Flutter). Complementa `.github/instructions/design-system-standards.md` com foco em implementação.

---

## Arquitetura de componentes

### Atomic Design

Todos os projetos frontend devem organizar componentes seguindo Atomic Design:

| Nível | Definição | Exemplos |
|-------|-----------|----------|
| **Atoms** | Elementos indivisíveis do UI | Button, Input, Icon, Label, Chip |
| **Molecules** | Combinação de átomos com função específica | SearchBar (Input + Button), FormField (Label + Input + ValidationMessage) |
| **Organisms** | Seções completas de interface | Header, Sidebar, DataTable com filtros, Form completo |
| **Templates** | Layouts de página sem dados reais | DashboardLayout, AuthLayout, ListDetailLayout |
| **Pages** | Templates com dados e lógica de negócio | DashboardPage, UserListPage, LoginPage |

### Composição sobre herança

- Componentes devem ser compostos, não estendidos via herança de classe
- Angular: `ng-content` para projeção de conteúdo
- React: `children` prop e render props
- Flutter: Widget composition tree

### Single Responsibility

- 1 componente = 1 responsabilidade
- Componentes com > 200 linhas devem ser avaliados para decomposição
- Smart (container) vs Dumb (presentational) separation obrigatória

---

## State management

| Framework | Estado local | Estado global | Proibido |
|-----------|-------------|---------------|----------|
| **React** | `useState`, `useReducer` | Zustand (preferido), Redux Toolkit | Prop drilling > 2 níveis |
| **Angular** | Signals (Angular 17+) | Signals + Services, NgRx (se necessário) | Two-way binding sem controle |
| **Flutter** | `StatefulWidget` (simples), `ValueNotifier` | Riverpod (preferido), BLoC | `setState` para estado compartilhado |

### Regras gerais

- Estado do servidor: usar bibliotecas de data fetching (TanStack Query / React Query, Angular HttpClient + cache, Riverpod AsyncValue)
- Estado de formulário: usar bibliotecas dedicadas (React Hook Form, Angular Reactive Forms, flutter_form_builder)
- Nunca armazenar estado derivável — computar a partir do estado base
- Side effects isolados do render/build

---

## Performance — budgets obrigatórios

### Core Web Vitals (metas)

| Métrica | Meta | Enforcement |
|---------|------|-------------|
| **LCP** (Largest Contentful Paint) | ≤ 2.5s | Lighthouse CI |
| **FID** (First Input Delay) | ≤ 100ms | Lighthouse CI |
| **CLS** (Cumulative Layout Shift) | ≤ 0.1 | Lighthouse CI |
| **TTFB** (Time to First Byte) | ≤ 800ms | Monitoramento |

### Bundle size

| Tipo | Budget máximo | Enforcement |
|------|---------------|-------------|
| Initial bundle (gzipped) | ≤ 200KB | `frontend-performance-check.sh` |
| Lazy-loaded chunk | ≤ 100KB | Code review |
| Imagem individual | ≤ 200KB | Lint |
| Total de assets estáticos | ≤ 2MB | CI |

### Lighthouse scores (CI)

| Categoria | Score mínimo |
|-----------|-------------|
| Performance | ≥ 90 |
| Accessibility | ≥ 90 |
| Best Practices | ≥ 90 |
| SEO (quando aplicável) | ≥ 80 |

### Estratégias de performance

- **Code splitting**: Lazy loading de rotas e componentes pesados
- **Tree shaking**: Imports nomeados, nunca barrel exports com side effects
- **Imagens**: Formato WebP/AVIF, lazy loading (`loading="lazy"`), `srcset` para responsividade
- **Fonts**: `font-display: swap`, preload de fontes críticas, subset de caracteres
- **Cache**: Service Worker para assets estáticos, CDN com cache headers

---

## CSS e estilos

### Arquitetura CSS

- **Tailwind CSS** como utility framework padrão (web)
- **SCSS** para estilos de componentes do design system
- **CSS Layers** (`@layer`) obrigatório para controlar cascata
- **CSS custom properties** para todos os tokens (`var(--fiserv-*)`)

### Regras obrigatórias

| Regra | Justificativa |
|-------|---------------|
| Nunca `!important` em valores de token | Quebra a cascata de theming |
| Nunca inline styles para propriedades tokenizáveis | Impede override via preset |
| Nunca hardcode hex/rgb — usar token | Garantir consistência e theme-ability |
| Units: `rem` para font-size, `px` para borders/shadows | rem escala com preferência do usuário |
| Classes utilitárias Tailwind > CSS custom para layouts | Menos código, mais consistência |
| Scoped styles em componentes (CSS Modules, `:host`, `ViewEncapsulation`) | Evitar vazamento de estilos |

### Flutter — equivalente

- Todos os valores visuais devem vir de `ThemeData` ou extensões `FiservTheme`
- Nunca hardcode de `Color()`, `EdgeInsets()`, `TextStyle()` com valores literais
- Usar `Theme.of(context).colorScheme` e extensões tipadas

---

## Responsive design

### Abordagem mobile-first

- Estilos base são para mobile (< 576px)
- Media queries adicionam complexidade para telas maiores
- Breakpoints definidos em `.github/instructions/design-system-standards.md`

### Regras

- Touch targets: mínimo **44×44px** (WCAG 2.5.5)
- Tipografia fluida (clamp) entre `font-size-sm` e `font-size-lg` em viewports móveis
- Nenhum scroll horizontal em qualquer breakpoint
- Tabelas: colapsável para cards em mobile ou scroll horizontal contido
- Imagens: 100% da largura do container, `object-fit: cover/contain`

---

## Error handling (UI)

### Padrões obrigatórios

| Cenário | Padrão | Componente |
|---------|--------|-----------|
| Erro de rede/API | Retry com backoff + mensagem amigável | ErrorBoundary (React), ErrorHandler (Angular), error widget (Flutter) |
| Erro de validação | Inline por campo + resumo no topo | ValidationMessage, FormField |
| Página não encontrada | 404 page com navegação | NotFound page |
| Erro inesperado | Tela de erro genérica com opção de reportar | UnexpectedError |
| Estado vazio | Ilustração + call to action | EmptyState / NoResults |
| Loading | Skeleton ou spinner, nunca tela em branco | Loading, Skeleton |

### Mensagens de erro

- Linguagem clara, sem jargão técnico (orientada ao usuário)
- Indicar o que aconteceu + o que o usuário pode fazer
- Nunca expor stack traces, IDs internos ou detalhes de implementação
- Registrar erro detalhado nos logs (backend), não no UI

---

## Internacionalização (i18n)

### Regras

- Nenhum texto hardcoded em componentes — usar chaves de tradução
- Datas, números e moedas formatados com `Intl` API (web) ou `intl` package (Flutter)
- Layout preparado para RTL (right-to-left) mesmo que não ativo
- Strings que mudam de tamanho entre idiomas: usar layout flexível, nunca largura fixa
- Pluralização: usar ICU message format, nunca concatenação manual

---

## Estrutura de projeto

### Web (React / Angular)

```
src/
├── components/         # Componentes compartilhados (atoms, molecules, organisms)
│   ├── atoms/
│   ├── molecules/
│   └── organisms/
├── pages/              # Páginas (rotas)
├── hooks/ (React)      # Custom hooks
├── services/           # Chamadas API, integrações
├── stores/ (React)     # State stores (Zustand)
├── tokens/             # Design tokens locais (se overrides)
├── utils/              # Funções utilitárias puras
├── i18n/               # Arquivos de tradução
├── stories/            # Storybook stories (ou co-locadas)
└── __tests__/          # Testes (ou co-locados)
```

### Flutter

```
lib/
├── widgets/            # Widgets reutilizáveis
│   ├── atoms/
│   ├── molecules/
│   └── organisms/
├── screens/            # Telas (rotas)
├── providers/          # Riverpod providers
├── services/           # Chamadas API
├── theme/              # ThemeData + extensões
├── l10n/               # Localização
├── models/             # Data classes
└── utils/              # Funções utilitárias
test/
├── widget/             # Widget tests
├── golden/             # Golden tests (visual regression)
└── integration/        # Integration tests
```

---

## Quality gates — frontend-específicos

| Gate | Meta | Enforcement |
|------|------|-------------|
| Cobertura de testes | ≥ 90% | CI — bloqueante |
| Lighthouse Performance | ≥ 90 | `frontend-performance-check.sh` — bloqueante |
| Lighthouse Accessibility | ≥ 90 | `frontend-performance-check.sh` — bloqueante |
| axe-core violations (A + AA) | 0 | `accessibility-check.sh` — bloqueante |
| Bundle size (initial, gzipped) | ≤ 200KB | `frontend-performance-check.sh` — bloqueante |
| Storybook coverage | 100% componentes compartilhados | `storybook-check.sh` — bloqueante |
| Visual regression diffs | 0 não-revisados | Chromatic/Percy — bloqueante |
| TypeScript strict mode | Habilitado | tsconfig — bloqueante |
| `any` no TypeScript | 0 ocorrências (novo código) | ESLint `@typescript-eslint/no-explicit-any` |
| `!important` em tokens | 0 ocorrências | Stylelint — bloqueante |

---

## Referências

- `.github/instructions/design-system-standards.md` — design tokens, componentes, theming
- `.github/instructions/accessibility-standards.md` — WCAG 2.1 AA
- `.github/instructions/quality-gates.md` — quality gates gerais
- `.github/instructions/testing-strategy.md` — estratégia de testes
- `.github/instructions/guardrails.md` — guardrails GR-FDS
