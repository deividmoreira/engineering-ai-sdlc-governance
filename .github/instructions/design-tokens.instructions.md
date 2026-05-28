---
name: design-tokens
description: Guia cross-framework para consumo, criação e manutenção de design tokens FIDS.
appliesTo: [React, Angular, Flutter]
version: 1.0.0
---

# Design Tokens

Instruções para consumo correto de design tokens em todos os frameworks. Tokens são a camada de abstração entre design e código — garantem consistência visual e habilitam theming.

## Convenção de nomenclatura

### Formato

```
{categoria}-{propriedade}-{variante}-{estado}
```

| Segmento | Valores possíveis | Exemplos |
|----------|-------------------|----------|
| **Categoria** | `color`, `spacing`, `font`, `border`, `shadow`, `z`, `transition`, `breakpoint` | `color-primary-500` |
| **Propriedade** | Depende da categoria | `primary`, `surface`, `text`, `size`, `weight`, `radius` |
| **Variante** | Escala numérica (`100`–`900`) ou tamanho (`xs`, `sm`, `md`, `lg`, `xl`) | `color-grey-300`, `spacing-lg` |
| **Estado** | `hover`, `active`, `disabled`, `focus` | `color-primary-hover` |

### Exemplos válidos e inválidos

| ✅ Válido | ❌ Inválido | Motivo |
|-----------|-------------|--------|
| `color-primary-500` | `primary` | Falta categoria |
| `color-danger-600` | `red` | Falta categoria, nome literal |
| `spacing-md` | `16px` | Valor hardcoded |
| `font-size-lg` | `large-text` | Sem categoria padronizada |
| `border-radius-sm` | `rounded` | Sem categoria e variante |
| `shadow-lg` | `box-shadow-3` | Numeração arbitrária |

## Consumo por plataforma

### Web — CSS Custom Properties (React / Angular)

Os tokens são expostos como CSS custom properties com prefixo `--fiserv-`:

```css
/* ✅ Correto */
.card {
  background-color: var(--fiserv-color-grey-200);
  padding: var(--fiserv-spacing-md);
  border-radius: var(--fiserv-border-radius-md);
  box-shadow: var(--fiserv-shadow-sm);
  color: var(--fiserv-color-grey-700);
}

/* ❌ Proibido */
.card {
  background-color: #F6F6F6;
  padding: 16px;
  border-radius: 6px;
}
```

### Web — Tailwind CSS utilities

O Tailwind está configurado para mapear tokens do design system:

```html
<!-- ✅ Correto — utilities mapeadas para tokens -->
<div class="bg-surface-200 p-4 rounded-md shadow-sm text-grey-700">
  <h2 class="text-xl font-semibold">Título</h2>
</div>

<!-- ❌ Proibido — valores arbitrários sem token -->
<div class="bg-[#F6F6F6] p-[16px] rounded-[6px]">
```

### Web — JavaScript/TypeScript (quando necessário em runtime)

```typescript
// ✅ Correto — ler token via computed style
const primaryColor = getComputedStyle(document.documentElement)
  .getPropertyValue('--fiserv-color-primary-500').trim();

// ❌ Proibido — constante hardcoded
const primaryColor = '#FF6600';
```

### Angular — SCSS com tokens

```scss
// ✅ Correto — usar CSS variables do preset
:host {
  display: block;
  padding: var(--fiserv-spacing-md);

  .title {
    font-size: var(--fiserv-font-size-lg);
    font-weight: var(--fiserv-font-weight-semibold);
    color: var(--fiserv-color-grey-800);
  }
}

// ✅ Correto — @layer fiserv para estilos customizados
@layer fiserv {
  :host {
    border: 1px solid var(--fiserv-color-grey-300);
  }
}
```

### Flutter — constantes tipadas

```dart
// ✅ Correto — usar Theme e constantes tipadas
Container(
  padding: const EdgeInsets.all(FiservSpacing.md),    // 16.0
  decoration: BoxDecoration(
    color: Theme.of(context).colorScheme.surface,
    borderRadius: BorderRadius.circular(FiservRadius.md),  // 6.0
  ),
  child: Text(
    'Título',
    style: Theme.of(context).textTheme.titleLarge,
  ),
)

// ❌ Proibido
Container(
  padding: const EdgeInsets.all(16),
  decoration: BoxDecoration(
    color: const Color(0xFFF6F6F6),
    borderRadius: BorderRadius.circular(6),
  ),
  child: const Text('Título', style: TextStyle(fontSize: 18)),
)
```

## Hierarquia de override

A resolução de tokens segue esta prioridade (maior prioridade no topo):

```
1. Overrides locais do componente (props/style inline justificado)
2. Component tokens (button.primary.bg, input.border.color)
3. Brand tokens (FiservPreset → color-primary-500 = #FF6600)
4. Base tokens (BasePreset → grey-500, spacing-md, border-radius-sm)
```

### Regras de override

| Nível | Quando permitido | Exemplo |
|-------|-----------------|---------|
| **Base** | Nunca alterar diretamente | — |
| **Brand** | Ao criar novo preset de marca | `AlliancesPreset extends BasePreset` |
| **Component** | Ao customizar componente para contexto específico | `DataTable` com padding diferente |
| **Local** | Somente com justificativa (edge case de layout) | Padding extra por restrição visual |

### Extensão de preset (exemplo Angular)

```typescript
import { definePreset } from '@primeng/themes';
import { BasePreset } from '@fiserv/design-system-angular/theme';

export const AlliancesPreset = definePreset(BasePreset, {
  primitive: {
    // Sobrecarregar apenas os tokens necessários
    primaryColor: '#0066CC',  // Marca Alliances (azul)
  },
});
```

## Dark mode

### Status atual

- **Desabilitado** no Fiserv preset (`darkModeSelector: ''`)
- Tokens devem ser definidos semanticamente para facilitar ativação futura

### Preparação (regras para novos tokens)

| ❌ Token não-semântico | ✅ Token semântico |
|-----------------------|-------------------|
| `color-white` | `color-surface-primary` |
| `color-black` | `color-on-surface-primary` |
| `color-light-grey` | `color-surface-secondary` |

## Criação de novos tokens

### Processo

1. Verificar se já existe token equivalente no catálogo
2. Propor nome seguindo a convenção `{categoria}-{propriedade}-{variante}`
3. Definir valor para cada camada que precisa (base, brand, componente)
4. Implementar em todos os frameworks (paridade cross-framework)
5. Submeter para review via skill `design-token-review`
6. Documentar no changelog do design system

### Checklist para novo token

- [ ] Nome segue a convenção de nomenclatura
- [ ] Não duplica token existente
- [ ] Definido no BasePreset (ou BrandPreset se específico de marca)
- [ ] Implementado em todos os frameworks (Web CSS var + Flutter constant)
- [ ] Contraste validado (se for cor) — ≥ 4.5:1 para texto, ≥ 3:1 para UI
- [ ] Documentado com uso pretendido
- [ ] Review aprovado

## Anti-patterns

| Anti-pattern | Problema | Solução |
|-------------|----------|---------|
| Hardcoded hex: `#FF6600` | Não responde a theme change | `var(--fiserv-color-primary-500)` |
| Magic number: `padding: 12px` | Fora do grid 4px, sem semântica | `var(--fiserv-spacing-sm)` (8px) ou `spacing-md` (16px) |
| String token: `color: 'primary'` | Sem tipagem, erro silencioso | Usar enum ou constante tipada |
| Token em inline style sem justificativa | Dificulta override | Usar classe CSS ou ThemeData |
| `!important` em token | Quebra cascata de override | Usar CSS layer correto |
| Criar token para uso único | Poluição do namespace | Usar token existente ou valor local justificado |

## Referências

- `.github/instructions/design-system-standards.md` — catálogo completo de tokens e valores
- `.github/instructions/frontend-standards.md` — CSS architecture, performance
- `.github/instructions/react.instructions.md` — consumo em React
- `.github/instructions/angular.instructions.md` — consumo em Angular
- `.github/instructions/flutter.instructions.md` — consumo em Flutter
