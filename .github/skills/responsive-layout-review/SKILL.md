---
name: responsive-layout-review
description: Validar layouts responsivos quanto a breakpoints, touch targets e tipografia fluida.
category: design
appliesTo: [React, Angular, Flutter]
version: 1.0.0
---

# Objetivo

Garantir que layouts responsivos sigam a abordagem mobile-first, respeitem os breakpoints corporativos, atendam touch targets de acessibilidade e usem tipografia fluida adequada.

# Quando usar

- Ao criar nova página ou layout
- Ao alterar componente com comportamento responsivo
- Ao adicionar breakpoint ou media query
- Ao implementar navegação ou grid system

# Instruções

1. **Verificar abordagem mobile-first** — estilos base devem ser para mobile, media queries adicionam para telas maiores
2. **Validar breakpoints** — devem usar os tokens corporativos:
   - `xs`: 320px, `sm`: 576px, `md`: 768px, `lg`: 1024px, `xl`: 1440px
   - Não criar breakpoints arbitrários
3. **Touch targets** — verificar que todos os elementos interativos têm área mínima:
   - Web: ≥ 44×44px (WCAG 2.5.5)
   - Flutter: ≥ 48×48dp (Material Design)
4. **Scroll horizontal** — nenhum em nenhum breakpoint
5. **Tabelas responsivas** — verificar estratégia:
   - Opção A: colapsar para cards em mobile
   - Opção B: scroll horizontal **contido** (dentro do container)
6. **Tipografia fluida** — usar `clamp()` para tamanhos entre mobile e desktop quando apropriado
7. **Imagens** — verificar `max-width: 100%`, `object-fit`, `srcset` para múltiplas resoluções
8. **Testes em viewports** — verificar layout em mínimo 3 viewports (mobile 375px, tablet 768px, desktop 1440px)

# Checklist de verificação

- [ ] Estilos base são mobile-first (sem media query = mobile)
- [ ] Breakpoints usam tokens corporativos (xs/sm/md/lg/xl)
- [ ] Touch targets ≥ 44×44px (web) ou ≥ 48×48dp (Flutter)
- [ ] Sem scroll horizontal em nenhum viewport
- [ ] Tabelas têm estratégia responsiva (cards ou scroll contido)
- [ ] Imagens responsivas com max-width e object-fit
- [ ] Layout testado em 3+ viewports
- [ ] Textos legíveis sem zoom em mobile
- [ ] Zoom a 200% não quebra layout

# Exemplos

## Bom: layout mobile-first com breakpoints corretos

```css
/* Base = mobile */
.grid { display: grid; grid-template-columns: 1fr; gap: var(--fiserv-spacing-md); }

/* Tablet */
@media (min-width: 768px) {
  .grid { grid-template-columns: repeat(2, 1fr); }
}

/* Desktop */
@media (min-width: 1024px) {
  .grid { grid-template-columns: repeat(3, 1fr); }
}
```

## Ruim: desktop-first com breakpoint arbitrário

```css
.grid { grid-template-columns: repeat(3, 1fr); }
@media (max-width: 850px) { /* breakpoint arbitrário */
  .grid { grid-template-columns: 1fr; }
}
```

# Escalation

- Layout com mais de 5 breakpoints: revisar com Design Lead (possível over-engineering)
- Componente que não funciona em mobile: bloqueante — resolver antes de merge

# Referências

- `.github/instructions/design-system-standards.md` — breakpoints, espaçamento
- `.github/instructions/frontend-standards.md` — responsive design rules
- `.github/instructions/accessibility-standards.md` — touch targets, zoom
