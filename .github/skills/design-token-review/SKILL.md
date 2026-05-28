---
name: design-token-review
description: Validar design tokens quanto a nomenclatura, paridade cross-framework e conformidade visual.
category: design
appliesTo: [React, Angular, Flutter]
version: 1.0.0
---

# Objetivo

Garantir que design tokens sigam a convenção de nomenclatura corporativa, mantenham paridade entre frameworks (React, Angular, Flutter) e respeitem contraste de acessibilidade quando aplicável a cores.

# Quando usar

- Ao propor novo design token
- Ao alterar valor de token existente
- Ao criar novo preset de marca (brand)
- Ao adicionar token em um framework (verificar paridade nos demais)
- Ao mesclar PR que altera arquivos de tokens/presets

# Instruções

1. **Validar nomenclatura** — verificar que o token segue o formato `{categoria}-{propriedade}-{variante}-{estado}` conforme `.github/instructions/design-system-standards.md`
2. **Verificar duplicação** — buscar tokens existentes que já cobrem a necessidade. Consultar paleta em `.github/instructions/design-system-standards.md`
3. **Validar camada** — confirmar que o token está na camada correta:
   - Base tokens: valores agnósticos de marca (cinza, espaçamento, border-radius)
   - Brand tokens: valores específicos da marca (cor primária, accent)
   - Component tokens: valores específicos de componente (button.primary.bg)
4. **Contraste de cores** — para tokens de cor, verificar:
   - Texto sobre fundo: contraste ≥ 4.5:1 (WCAG AA)
   - Componentes UI: contraste ≥ 3:1 (WCAG AA)
   - Usar ferramentas: Colour Contrast Analyser, WebAIM Contrast Checker
5. **Paridade cross-framework** — verificar que o token existe em:
   - Web (CSS custom property): `--fiserv-{token-name}`
   - Angular (preset): arquivo em `src/config/` do design system
   - Flutter (constante): classe `FiservSpacing`, `FiservRadius`, ou `ThemeData`
6. **Semântica** — tokens devem ser semânticos (não literais). Ex: `color-surface-primary` não `color-white`
7. **Consistência de valores** — mesmos valores numéricos em todos os frameworks
8. **Documentação** — novo token deve ter uso pretendido documentado

# Checklist de verificação

- [ ] Nome segue convenção `{categoria}-{propriedade}-{variante}-{estado}`
- [ ] Token não duplica outro existente
- [ ] Está na camada correta (base, brand, component)
- [ ] Se for cor de texto: contraste ≥ 4.5:1 contra fundo pretendido
- [ ] Se for cor de UI: contraste ≥ 3:1 contra fundo pretendido
- [ ] Existe equivalente em todos os frameworks ou ticket criado para paridade
- [ ] Nome é semântico (não literal como `white`, `big`)
- [ ] Valor é múltiplo de 4px (espaçamento) ou segue escala definida
- [ ] Uso pretendido documentado no PR/MR

# Exemplos

## Bom: token bem nomeado, semântico, com paridade

```
Token: color-success-600
Valor: #3DCC7B
Camada: Base (semântico, agnóstico de marca)
Paridade:
  - CSS: var(--fiserv-color-success-600)
  - Angular preset: semanticColors.success[600] = '#3DCC7B'
  - Flutter: Theme.of(context).extension<FiservColors>().success600
Contraste: 3.2:1 contra #FFFFFF (OK para UI, insuficiente para texto pequeno)
Uso: Badges de sucesso, ícones de confirmação, bordas de validação positiva
```

## Ruim: token literal, sem paridade, sem contraste

```
Token: green
Valor: #3DCC7B
Problemas:
  - Falta categoria (`color-`)
  - Nome literal (não semântico)
  - Sem paridade documentada
  - Sem verificação de contraste
```

# Escalation

- Token impacta mais de 10 componentes: escalar para review com Design Lead
- Mudança de valor de token existente (breaking change): exigir ADR + migration guide
- Conflito entre contraste WCAG e identidade visual: escalar para Design + Accessibility Lead

# Referências

- `.github/instructions/design-system-standards.md` — catálogo de tokens, convenções
- `.github/instructions/accessibility-standards.md` — requisitos de contraste WCAG
- `.github/instructions/design-tokens.instructions.md` — guia de consumo
