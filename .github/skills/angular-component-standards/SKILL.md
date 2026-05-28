---
name: angular-component-standards
description: Validar componentes Angular quanto a padrões corporativos, signals e integração com design system.
category: build
appliesTo: [Angular]
version: 1.0.0
---

# Objetivo

Garantir que componentes Angular sigam os padrões corporativos, usem standalone components, signals, PrimeNG com preset Fiserv e atendam requisitos de qualidade e acessibilidade.

# Quando usar

- Ao criar novo componente Angular
- Ao refatorar componente existente
- Ao revisar PR com código Angular
- Ao integrar componente com design system FIDS

# Instruções

1. **Standalone component** — verificar `standalone: true` (nunca NgModule para componentes novos)
2. **ChangeDetection** — verificar `OnPush` obrigatório
3. **Signals** — preferir sobre `@Input()`/`@Output()`:
   - `input()` e `input.required()` para inputs
   - `output()` para outputs
   - `computed()` para valores derivados
   - `signal()` para estado local mutável
4. **Design system integration** — verificar:
   - `provideFiservThemeConfig()` no app config
   - Componentes importados de secondary entry points: `@fiserv/design-system-angular/components`
   - SCSS usa `var(--fiserv-*)` para tokens (nunca hardcoded)
   - CSS layers: `@layer fiserv { }` para estilos customizados
5. **Smart vs Dumb** — classificar componente:
   - Dumb: sem injeção de serviços, puro input→output
   - Smart: injeta serviços, gerencia estado, orquestra dumb components
6. **RxJS** — verificar cleanup:
   - `takeUntilDestroyed()` ou `DestroyRef` para observables
   - Preferir signals para estado reativo simples
7. **Testes** — verificar:
   - Spectator (preferido) ou TestBed
   - Mock de dependências com ng-mocks ou Spectator mocking
8. **Tree-shaking** — imports de secondary entry points

# Checklist de verificação

- [ ] Component é standalone (`standalone: true`)
- [ ] ChangeDetection é OnPush
- [ ] Inputs usam `input()` / `input.required()` (signals)
- [ ] Outputs usam `output()` (signals)
- [ ] Design tokens via `var(--fiserv-*)` (sem hardcode)
- [ ] Imports de `@fiserv/design-system-angular/components` (secondary entry point)
- [ ] CSS customizado em `@layer fiserv { }`
- [ ] Observable subscriptions têm cleanup (`takeUntilDestroyed`)
- [ ] Testes com Spectator ou TestBed
- [ ] Smart/Dumb separation clara

# Exemplos

## Bom: standalone, signals, tokens

```typescript
@Component({
  selector: 'fsrv-user-list',
  standalone: true,
  imports: [DataTableComponent, StatusChipComponent],
  template: `
    <fsrv-data-table [data]="users()" [loading]="loading()">
      <ng-template #cell let-user>
        <fsrv-status-chip [status]="user.status" />
      </ng-template>
    </fsrv-data-table>
  `,
  changeDetection: ChangeDetectionStrategy.OnPush,
})
export class UserListComponent {
  private readonly userService = inject(UserService);
  readonly users = signal<User[]>([]);
  readonly loading = signal(true);

  constructor() {
    this.userService.getAll().pipe(
      takeUntilDestroyed(),
    ).subscribe(users => {
      this.users.set(users);
      this.loading.set(false);
    });
  }
}
```

## Ruim: NgModule, Input decorator, hardcoded colors

```typescript
@NgModule({ declarations: [UserListComponent] })
export class UserListModule {}

@Component({
  selector: 'app-user-list',
  template: `<div style="color: #FF6600">{{ users | json }}</div>`,
})
export class UserListComponent {
  @Input() users: any[];
}
```

# Escalation

- Componente com > 200 linhas: avaliar decomposição
- Migração de NgModule para standalone em módulo legado: planejar incrementalmente
- Conflito entre PrimeNG e custom component: consultar Design System Lead

# Referências

- `.github/instructions/angular.instructions.md` — padrões Angular detalhados
- `.github/instructions/frontend-standards.md` — quality gates, CSS architecture
- `.github/instructions/design-system-standards.md` — tokens, CSS layers, presets
