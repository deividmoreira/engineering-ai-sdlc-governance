# frontend-angular-app

Template baseline para aplicações frontend Angular com design system FIDS/Fiserv.

## Stack

| Tecnologia | Versão | Propósito |
|------------|--------|-----------|
| Angular | 19+ | Framework |
| TypeScript | 5.4+ | Tipagem estrita |
| PrimeNG | 19+ | Component library base |
| Tailwind CSS | 3.4+ | Utility-first CSS |
| tailwindcss-primeui | latest | Integração Tailwind + PrimeNG |
| SCSS | — | Estilos de componentes |
| Spectator | 18+ | Testing helper |
| Storybook | 8+ | Documentação de componentes |
| `@fiserv/design-system-angular` | latest | Design system corporativo |

## Implementação de referência

O projeto `fiserv-design-system-angular` é a implementação de referência do design system para Angular:
- 36 componentes standalone
- Preset-based theming via `definePreset()` (base → fiserv → component tokens)
- Secondary entry points para tree-shaking
- CSS layers: `global-style, base, tailwind-base, fiserv, utilities, tailwind-utilities`

## Estrutura

```
src/
├── app/
│   ├── components/
│   │   ├── atoms/           # Button, Input, Checkbox
│   │   ├── molecules/       # SearchBar, FormField
│   │   └── organisms/       # Header, Sidebar, DataTable
│   ├── pages/               # Componentes de página (smart)
│   ├── services/            # Serviços injetáveis
│   ├── guards/              # Route guards
│   ├── interceptors/        # HTTP interceptors
│   ├── models/              # Interfaces e types
│   ├── pipes/               # Pipes customizados
│   ├── directives/          # Directives customizadas
│   └── app.config.ts        # Configuração standalone
├── stories/                 # Storybook stories
├── assets/
├── environments/
└── styles.scss              # SCSS global com @layer
openshift/                   # Manifestos OpenShift (Kustomize)
├── deployment.yaml
├── service.yaml
├── route.yaml
└── kustomization.yaml
```

## Design system integration

```typescript
// app.config.ts
import { provideFiservThemeConfig } from '@fiserv/design-system-angular/theme';

export const appConfig: ApplicationConfig = {
  providers: [
    provideRouter(routes),
    provideHttpClient(withInterceptorsFromDi()),
    provideFiservThemeConfig(),  // ← PrimeNG preset, animações, CSS layers
  ],
};
```

```typescript
// Componente consumidor
import { ButtonComponent } from '@fiserv/design-system-angular/components';

@Component({
  standalone: true,
  imports: [ButtonComponent],
  template: `<fsrv-button variant="primary">Salvar</fsrv-button>`,
  changeDetection: ChangeDetectionStrategy.OnPush,
})
export class MyComponent {}
```

## CI/CD (GitLab)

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
    - npx ng build --configuration production
    - npx storybook build -o storybook-static

quality:
  script:
    - npx ng test --watch=false --code-coverage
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
| Angular ESLint a11y | 0 errors |

## Referências

- `.github/instructions/design-system-standards.md`
- `.github/instructions/frontend-standards.md`
- `.github/instructions/accessibility-standards.md`
- `.github/instructions/angular.instructions.md`
- `.github/instructions/design-tokens.instructions.md`
- `.github/instructions/storybook.instructions.md`
- Implementação de referência: `fiserv-design-system-angular`
