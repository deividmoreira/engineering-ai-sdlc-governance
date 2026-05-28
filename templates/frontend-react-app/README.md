# frontend-react-app

Template baseline para aplicações frontend React com design system FIDS/Fiserv.

## Stack

| Tecnologia | Versão | Propósito |
|------------|--------|-----------|
| React | 18+ | UI library |
| TypeScript | 5.0+ | Tipagem estrita (`strict: true`) |
| Vite | 5+ | Build tool |
| Zustand | 4+ | State management global |
| React Hook Form | 7+ | Formulários |
| TanStack Query | 5+ | Data fetching e cache |
| React Testing Library | 14+ | Testes de componentes |
| Storybook | 8+ | Documentação de componentes |
| Tailwind CSS | 3.4+ | Utility-first CSS |
| `@fiserv/design-system-react` | latest | Design system corporativo |

## Estrutura

```
src/
├── components/
│   ├── atoms/           # Button, Input, Icon, Label
│   ├── molecules/       # SearchBar, FormField, StatusChip
│   └── organisms/       # Header, Sidebar, DataTable
├── pages/               # Componentes de página (rotas)
├── hooks/               # Custom hooks reutilizáveis
├── services/            # Chamadas API
├── stores/              # Zustand stores
├── tokens/              # Overrides de tokens locais (se necessário)
├── i18n/                # Arquivos de tradução
├── routes/
│   └── router.tsx       # React Router
├── stories/             # Storybook stories (ou co-locadas)
├── __tests__/           # Testes (ou co-locados)
└── App.tsx              # Componente raiz com FiservProvider
```

## Design system integration

```tsx
// App.tsx
import { FiservProvider } from '@fiserv/design-system-react';

export function App() {
  return (
    <FiservProvider>
      <RouterProvider router={router} />
    </FiservProvider>
  );
}
```

## CI/CD (GitLab)

Pipeline com os seguintes stages:

```yaml
stages:
  - validate
  - build
  - quality
  - publish

validate:
  script:
    - bash ci-hooks/design-token-check.sh
    - bash ci-hooks/storybook-check.sh

build:
  script:
    - npm ci
    - npm run build
    - npx storybook build -o storybook-static

quality:
  script:
    - npm run test -- --coverage
    - bash ci-hooks/accessibility-check.sh
    - bash ci-hooks/frontend-performance-check.sh
    - npx chromatic --project-token=$CHROMATIC_TOKEN

publish:
  script:
    - npm publish
```

## Hooks incluídos

| Hook | Gate |
|------|------|
| `ci-hooks/design-token-check.sh` | Pre-PR — detecta valores hardcoded |
| `ci-hooks/accessibility-check.sh` | CI — axe-core 0 violações AA |
| `ci-hooks/storybook-check.sh` | Pre-PR — cobertura de stories |
| `ci-hooks/frontend-performance-check.sh` | CI — bundle ≤200KB, Lighthouse ≥90 |

## Quality gates

| Gate | Meta |
|------|------|
| Cobertura de testes | ≥ 90% |
| Lighthouse Performance | ≥ 90 |
| Lighthouse Accessibility | ≥ 90 |
| axe-core | 0 violations (AA) |
| Bundle size (gzip) | ≤ 200KB |
| Storybook | 100% componentes compartilhados |
| TypeScript strict | Habilitado |
| ESLint (jsx-a11y) | 0 errors |

## Referências

- `.github/instructions/design-system-standards.md`
- `.github/instructions/frontend-standards.md`
- `.github/instructions/accessibility-standards.md`
- `.github/instructions/react.instructions.md`
- `.github/instructions/design-tokens.instructions.md`
- `.github/instructions/storybook.instructions.md`
