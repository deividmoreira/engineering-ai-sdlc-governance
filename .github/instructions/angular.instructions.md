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

- `.github/instructions/frontend-standards.md`
- `.github/instructions/design-system-standards.md`
- `.github/instructions/accessibility-standards.md`
- `.github/instructions/observability.md` — logging, Splunk/Dynatrace, correlação
- `.github/instructions/design-tokens.instructions.md`
- `.github/instructions/storybook.instructions.md`
- Implementação de referência: `fiserv-design-system-angular`

## Logging e Monitoramento

### LoggingService centralizado
- Criar `LoggingService` injetável (`@Injectable({ providedIn: 'root' })`) que encapsula toda saída de log
- Saída JSON estruturada com campos: `timestamp` (ISO 8601 UTC), `level`, `service`, `sessionId`, `userId` (hash — nunca PII), `component`, `action`, `message`
- Níveis: `ERROR`, `WARN`, `INFO`, `DEBUG` — `DEBUG` desabilitado em produção
- Logs enviados para backend collector API (nunca direto para Splunk) — o backend encaminha para Splunk via Universal Forwarder
- Nunca usar `console.log()` em produção — substituir por `LoggingService`

### HttpInterceptor com tracing
- Criar `LoggingInterceptor` que registra toda requisição HTTP:
  - Método, URL (sem query params sensíveis), status, duração (ms)
  - `traceId` extraído do header `traceparent` (W3C Trace Context) ou gerado localmente
  - `event.category: "performance"`, `event.action: "http.request"`

### ErrorHandler global
- Implementar `ErrorHandler` customizado que captura todos os erros não tratados
- Sanitizar stack trace (remover paths locais, dados sensíveis)
- Enviar para Dynatrace RUM via `dtrum.reportCustomError()` e para LoggingService
- Incluir context: `component`, `route`, `userAction`

### Dynatrace RUM (Real User Monitoring)
- Habilitar Dynatrace RUM via snippet JS no `index.html` (fornecido pelo time de SRE/Dynatrace)
- Integrar com `@dynatrace/dtrum-api-types` para tipagem TypeScript
- User actions: `dtrum.enterAction('nomeDaAcao')` / `dtrum.leaveAction(actionId)` para medir duração de ações de usuário
- Erros: `dtrum.reportCustomError('nome', 'mensagem', stackTrace)` para erros de aplicação
- Custom properties: `dtrum.identifyUser(hashedUserId)` — nunca PII
- Web vitals (LCP, FID, CLS) coletados automaticamente pelo RUM agent

### Anti-patterns frontend logging
- ❌ `console.log()` / `console.error()` em código de produção
- ❌ Logar objetos inteiros de request/response (pode conter tokens)
- ❌ Enviar logs direto para Splunk do browser (expor credentials)
- ❌ Stack traces com paths absolutos locais em produção
- ❌ Identificar usuário com dados PII (email, CPF) no Dynatrace RUM
