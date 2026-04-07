---
name: angular
description: Instruções para desenvolvimento Angular seguindo padrões corporativos e design system FIDS.
appliesTo: [Angular]
version: 1.0.0
---

# Angular

Instruções obrigatórias para projetos Angular. Alinhadas com a implementação de referência `fiserv-design-system-angular` (Angular 19 + PrimeNG 19 + Tailwind 3.4).

## Stack padrão

| Ferramenta | Versão mínima | Propósito |
|------------|---------------|-----------|
| Angular | 19+ | Framework |
| TypeScript | 5.4+ | Tipagem estrita |
| PrimeNG | 19+ | Component library base |
| Tailwind CSS | 3.4+ | Utility-first CSS |
| tailwindcss-primeui | — | Integração Tailwind + PrimeNG tokens |
| SCSS | — | Estilos de componentes |
| Spectator | 18+ | Testing helper |
| Storybook | 8+ | Documentação de componentes |
| ngx-mask | — | Input masks |

## Componentes

### Regras obrigatórias

1. **Standalone components only** — nunca NgModules para componentes novos
2. **Signals** para estado local (Angular 17+) — preferir sobre RxJS para state reativo simples
3. **Selector prefix**: `fsrv-` (ex: `fsrv-button`, `fsrv-sidebar-menu`)
4. **ChangeDetection**: `OnPush` obrigatório
5. **ViewEncapsulation**: `Emulated` (default) — nunca `None` em componentes do design system

```typescript
// ✅ Correto
@Component({
  selector: 'fsrv-status-chip',
  standalone: true,
  imports: [CommonModule],
  templateUrl: './status-chip.component.html',
  styleUrl: './status-chip.component.scss',
  changeDetection: ChangeDetectionStrategy.OnPush,
})
export class StatusChipComponent {
  readonly status = input.required<'active' | 'inactive' | 'pending'>();
  readonly label = input<string>();

  protected readonly displayLabel = computed(() =>
    this.label() ?? this.status().charAt(0).toUpperCase() + this.status().slice(1)
  );
}
```

```typescript
// ❌ Proibido
@NgModule({ declarations: [StatusChipComponent], ... })
export class StatusChipModule {}
```

### Inputs e Outputs

- **Signals**: `input()`, `input.required()`, `output()` (Angular 17+)
- **Legacy**: `@Input()`, `@Output()` ainda aceitos em código existente, mas novos componentes devem usar signal-based
- **Naming**: camelCase para inputs, sufixo `Change` para outputs de two-way binding (`valueChange`)
- **Content projection**: `<ng-content>` com seletores para slots múltiplos

### Smart vs Dumb

| Tipo | Responsabilidade | Exemplo |
|------|-----------------|---------|
| **Smart (Container)** | Buscar dados, gerenciar estado, orquestrar | `UserListPage`, `DashboardContainer` |
| **Dumb (Presentational)** | Render UI com base em inputs, emitir eventos | `UserCard`, `DataTable`, `StatusChip` |

- Dumb components: sem injeção de serviços, sem side effects, puro input→output
- Smart components: injetam serviços, gerenciam subscriptions, orquestram dumb components

## Design system integration

### Provider — configuração raiz

```typescript
// app.config.ts
import { provideFiservThemeConfig } from '@fiserv/design-system-angular/theme';

export const appConfig: ApplicationConfig = {
  providers: [
    provideRouter(routes),
    provideHttpClient(withInterceptorsFromDi()),
    provideFiservThemeConfig(),  // ← Configura PrimeNG preset, animações, CSS layers
  ],
};
```

O `provideFiservThemeConfig()` configura automaticamente:
- PrimeNG preset `FiservPreset` com prefix `fiserv`
- CSS layers: `global-style, base, tailwind-base, fiserv, utilities, tailwind-utilities`
- Animações async
- MessageService e DialogService

### Consumo de componentes

```typescript
// ✅ Correto — importar de secondary entry points (tree-shakeable)
import { ButtonComponent } from '@fiserv/design-system-angular/components';

@Component({
  standalone: true,
  imports: [ButtonComponent],
  template: `<fsrv-button variant="primary" size="md">Salvar</fsrv-button>`,
})
export class MyPageComponent {}
```

```typescript
// ❌ Proibido — importar de barrel (não tree-shakeable)
import { ButtonComponent } from '@fiserv/design-system-angular';
```

### SCSS e tokens

```scss
// ✅ Correto — usar CSS variables do preset
.custom-section {
  background-color: var(--fiserv-color-primary-500);
  padding: var(--fiserv-spacing-md);
  border-radius: var(--fiserv-border-radius-md);
}

// ✅ Correto — usar Tailwind utilities
// template: class="bg-primary-500 p-4 rounded-md"

// ❌ Proibido
.custom-section {
  background-color: #FF6600;
  padding: 16px;
}
```

### CSS layer para estilos customizados

```scss
@layer fiserv {
  .my-custom-component {
    // estilos entre base e utilities
  }
}
```

## State management

### Signals (preferido para estado local e reativo)

```typescript
// ✅ Correto
export class FilterComponent {
  readonly searchTerm = signal('');
  readonly selectedCategory = signal<string | null>(null);

  readonly filteredItems = computed(() =>
    this.items().filter(item =>
      item.name.includes(this.searchTerm()) &&
      (!this.selectedCategory() || item.category === this.selectedCategory())
    )
  );
}
```

### RxJS — quando usar

- Streams de eventos complexos (debounce, merge, switchMap)
- Integração com HTTP (HttpClient retorna Observable)
- WebSocket ou Server-Sent Events
- **Sempre**: `takeUntilDestroyed()` ou `DestroyRef` para cleanup

```typescript
// ✅ Correto — cleanup automático
export class SearchComponent {
  private readonly destroyRef = inject(DestroyRef);

  ngOnInit() {
    this.searchControl.valueChanges.pipe(
      debounceTime(300),
      distinctUntilChanged(),
      switchMap(term => this.searchService.search(term)),
      takeUntilDestroyed(this.destroyRef),
    ).subscribe(results => this.results.set(results));
  }
}
```

## Routing

- Lazy loading obrigatório para feature routes
- `loadComponent` para standalone components
- Guards com functional API (`canActivate: [() => inject(AuthGuard).canActivate()]`)
- Resolvers para dados críticos de página

```typescript
export const routes: Routes = [
  {
    path: 'dashboard',
    loadComponent: () => import('./pages/dashboard/dashboard.component')
      .then(m => m.DashboardComponent),
    canActivate: [authGuard],
  },
];
```

## Testes

### Spectator (preferido)

```typescript
// ✅ Correto
describe('StatusChipComponent', () => {
  let spectator: Spectator<StatusChipComponent>;
  const createComponent = createComponentFactory({
    component: StatusChipComponent,
  });

  it('deve exibir label do status', () => {
    spectator = createComponent({ props: { status: 'active' } });
    expect(spectator.query('.status-label')).toHaveText('Active');
  });
});
```

### TestBed (alternativa)

- `provideExperimentalZonelessChangeDetection()` para testes mais rápidos
- `provideHttpClientTesting()` para mock de HTTP
- `MockComponent()` de `ng-mocks` para dependências de template

## Performance

- **OnPush** + Signals = detecção de changes otimizada
- **Lazy loading** de rotas e componentes standalone
- **trackBy** em `@for` loops (ou `track` expression no controle de fluxo novo)
- **Secondary entry points** para tree-shaking do design system
- **Preloading strategy**: `PreloadAllModules` ou custom para rotas prováveis

## Estrutura de projeto

```
src/
├── app/
│   ├── components/        # Componentes compartilhados (atoms, molecules, organisms)
│   │   ├── atoms/
│   │   ├── molecules/
│   │   └── organisms/
│   ├── pages/             # Componentes de página (smart)
│   ├── services/          # Serviços injetáveis
│   ├── guards/            # Route guards
│   ├── interceptors/      # HTTP interceptors
│   ├── models/            # Interfaces e types
│   ├── pipes/             # Pipes customizados
│   ├── directives/        # Directives customizadas
│   └── app.config.ts      # Configuração standalone
├── stories/               # Storybook stories
├── assets/
├── environments/
└── styles.scss            # SCSS global com @layer
```

## Referências

- `standards/frontend-standards.md`
- `standards/design-system-standards.md`
- `standards/accessibility-standards.md`
- `instructions/design-tokens.instructions.md`
- `instructions/storybook.instructions.md`
- Implementação de referência: `fiserv-design-system-angular`
