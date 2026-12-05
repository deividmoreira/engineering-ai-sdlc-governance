---
name: accessibility
description: Guia de implementação de acessibilidade WCAG 2.1 AA para projetos frontend.
appliesTo: [React, Angular, Flutter]
version: 1.0.0
---

# Acessibilidade — Guia de Implementação

Instruções práticas para implementar acessibilidade WCAG 2.1 AA em projetos frontend. Complementa o standard `.github/instructions/accessibility-standards.md` com orientação de código por framework.

## Regra número 1: HTML semântico primeiro

Antes de adicionar qualquer ARIA, usar o elemento HTML correto:

| Ação | Elemento correto |
|------|-----------------|
| Clicável e executa ação | `<button>` |
| Navega para outra URL | `<a href="...">` |
| Input de texto | `<input type="text">` com `<label>` |
| Grupo de opções exclusivas | `<fieldset>` + `<legend>` + `<input type="radio">` |
| Lista de itens | `<ul>`/`<ol>` + `<li>` |
| Dados tabulares | `<table>` + `<thead>` + `<th scope>` |
| Conteúdo principal | `<main>` |
| Navegação | `<nav aria-label="...">` |
| Cabeçalho de seção | `<h1>`–`<h6>` (hierarquia sem pular níveis) |

**Nunca**: `<div onClick>`, `<span class="link">`, `<div role="button">`

## ARIA — quando e como usar

### Regras de uso

1. **Não usar ARIA se HTML resolve** — `<button>` já tem `role="button"` implícito
2. **Não mudar semântica nativa** — `<button role="link">` é inválido
3. **Todo elemento interativo precisa de nome acessível** — via conteúdo de texto, `aria-label`, ou `aria-labelledby`
4. **States e properties devem refletir a realidade** — `aria-expanded` deve mudar quando expandir

### Atributos mais usados

| Atributo | Uso | Exemplo |
|----------|-----|---------|
| `aria-label` | Nome quando não há texto visível | `<button aria-label="Fechar"><Icon name="x" /></button>` |
| `aria-labelledby` | Nome a partir de outro elemento | `<dialog aria-labelledby="dialog-title">` |
| `aria-describedby` | Descrição adicional | `<input aria-describedby="email-hint">` |
| `aria-expanded` | Estado expandido/colapsado | `<button aria-expanded="true">Menu</button>` |
| `aria-selected` | Seleção em tabs/lista | `<div role="tab" aria-selected="true">` |
| `aria-checked` | Estado de checkbox custom | `<div role="checkbox" aria-checked="true">` |
| `aria-disabled` | Desabilitado (sem remover do tab order) | `<button aria-disabled="true">` |
| `aria-hidden` | Esconder de screen readers | `<Icon aria-hidden="true" />` (ícone decorativo) |
| `aria-live` | Anunciar conteúdo dinâmico | `<div aria-live="polite">3 resultados</div>` |
| `aria-invalid` | Campo com erro | `<input aria-invalid="true" aria-describedby="error-msg">` |
| `aria-required` | Campo obrigatório | `<input aria-required="true">` |
| `aria-current` | Item atual em navegação | `<a aria-current="page">Home</a>` |

## Focus management

### Por framework

#### React

```tsx
// Focus trap em modal
import { FocusTrap } from 'focus-trap-react';

function Modal({ isOpen, onClose, children }: ModalProps) {
  const closeButtonRef = useRef<HTMLButtonElement>(null);

  useEffect(() => {
    if (isOpen) closeButtonRef.current?.focus();
  }, [isOpen]);

  if (!isOpen) return null;

  return (
    <FocusTrap>
      <div role="dialog" aria-modal="true" aria-labelledby="modal-title">
        <button ref={closeButtonRef} onClick={onClose} aria-label="Fechar">✕</button>
        {children}
      </div>
    </FocusTrap>
  );
}
```

#### Angular

```typescript
// Focus trap com cdkTrapFocus
@Component({
  template: `
    <div role="dialog" aria-modal="true" cdkTrapFocus [cdkTrapFocusAutoCapture]="true">
      <button (click)="close()" aria-label="Fechar">✕</button>
      <ng-content />
    </div>
  `,
  imports: [A11yModule],
})
export class DialogComponent {
  close() { /* restaurar foco no trigger */ }
}
```

#### Flutter

```dart
// Focus management com FocusNode
class FsrvDialog extends StatefulWidget {
  @override
  State<FsrvDialog> createState() => _FsrvDialogState();
}

class _FsrvDialogState extends State<FsrvDialog> {
  final _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _focusNode.requestFocus());
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      focusNode: _focusNode,
      child: AlertDialog(/* ... */),
    );
  }
}
```

### Regras de focus

- Modal/dialog/drawer: **trap focus** dentro do componente
- Ao fechar: **restaurar foco** no elemento que abriu
- `tabindex="-1"`: somente para foco programático
- `tabindex="0"`: somente em custom elements que precisam ser focusáveis
- **Nunca** `tabindex` positivo (> 0)
- Tab order deve seguir a ordem visual de leitura

## Formulários acessíveis

### Padrão por framework

#### React

```tsx
<div className="form-field">
  <label htmlFor="email">Email *</label>
  <input
    id="email"
    type="email"
    aria-required="true"
    aria-invalid={!!errors.email}
    aria-describedby={errors.email ? 'email-error' : 'email-hint'}
  />
  <span id="email-hint" className="hint">Seu email corporativo</span>
  {errors.email && (
    <span id="email-error" role="alert" className="error">{errors.email.message}</span>
  )}
</div>
```

#### Angular

```html
<div class="form-field">
  <label [for]="'email'">Email *</label>
  <input
    id="email"
    type="email"
    [attr.aria-required]="true"
    [attr.aria-invalid]="form.get('email')?.invalid && form.get('email')?.touched"
    [attr.aria-describedby]="form.get('email')?.errors ? 'email-error' : 'email-hint'"
  />
  <span id="email-hint" class="hint">Seu email corporativo</span>
  @if (form.get('email')?.errors && form.get('email')?.touched) {
    <span id="email-error" role="alert" class="error">Email inválido</span>
  }
</div>
```

#### Flutter

```dart
TextFormField(
  decoration: InputDecoration(
    labelText: 'Email *',
    hintText: 'Seu email corporativo',
    errorText: _emailError,
  ),
  validator: (value) => /* ... */,
  // Semantics são automáticos via InputDecoration
)
```

## Conteúdo dinâmico — live regions

### Quando usar

| Cenário | `aria-live` | Exemplo |
|---------|------------|---------|
| Resultados de busca atualizados | `polite` | "3 resultados encontrados" |
| Notificação/toast | `polite` | "Salvo com sucesso" |
| Erro de validação inline | `assertive` | "Email inválido" |
| Timer/countdown | `off` (visual only) ou `polite` | — |
| Chat message | `polite` | Nova mensagem recebida |

```tsx
// React — region para contagem de resultados
<div aria-live="polite" aria-atomic="true" className="sr-only">
  {results.length} resultados encontrados
</div>
```

## CSS — classes utilitárias de acessibilidade

```css
/* Visualmente escondido mas acessível para screen readers */
.sr-only {
  position: absolute;
  width: 1px;
  height: 1px;
  padding: 0;
  margin: -1px;
  overflow: hidden;
  clip: rect(0, 0, 0, 0);
  white-space: nowrap;
  border-width: 0;
}

/* Skip to content link */
.skip-link {
  position: absolute;
  left: -9999px;
  z-index: 999;
  padding: 1em;
  background: var(--fiserv-color-primary-500);
  color: var(--fiserv-color-grey-100);
}
.skip-link:focus {
  left: 50%;
  transform: translateX(-50%);
  top: 0;
}
```

## Reduced motion

```css
/* Reset de animações para usuários com preferência */
@media (prefers-reduced-motion: reduce) {
  *,
  *::before,
  *::after {
    animation-duration: 0.01ms !important;
    animation-iteration-count: 1 !important;
    transition-duration: 0.01ms !important;
    scroll-behavior: auto !important;
  }
}
```

## Testing — comandos rápidos

### axe-core (CI/local)

```bash
# React (com Storybook)
npx @axe-core/cli http://localhost:6006/iframe.html?id=atoms-button--default

# Angular
npx @axe-core/cli http://localhost:4200

# Verificar página específica
npx pa11y http://localhost:3000/dashboard --standard WCAG2AA
```

### Keyboard testing manual

1. `Tab` por todos os interativos da página — verificar foco visível
2. `Shift+Tab` — voltar sem pular elementos
3. `Enter`/`Space` — ativar botões e links
4. `Escape` — fechar modais, dropdowns, popovers
5. `Arrow keys` — navegar em tabs, menus, radio groups
6. Verificar que o foco está **visível** em todos os elementos focusáveis

## Referências

- `.github/instructions/accessibility-standards.md` — requisitos WCAG 2.1 AA
- `.github/instructions/design-system-standards.md` — tokens de foco e contraste
- [WAI-ARIA Authoring Practices (APG)](https://www.w3.org/WAI/ARIA/apg/)
- [axe-core rules](https://dequeuniversity.com/rules/axe/)
