---
name: design-system-release
description: Validar checklist de release do design system (semver, migration guide, paridade, Storybook).
category: release-ops
appliesTo: [React, Angular, Flutter]
version: 1.0.0
---

# Objetivo

Garantir que releases do design system sigam semver corretamente, incluam documentação de migração para breaking changes, mantenham paridade cross-framework e tenham Storybook e changelog atualizados.

# Quando usar

- Antes de publicar nova versão do design system (npm, pub.dev)
- Ao avaliar se uma mudança é breaking (major) ou additive (minor/patch)
- Ao coordenar release cross-framework (React + Angular + Flutter)
- Ao deprecar token ou componente

# Instruções

1. **Classificar versão (semver)** — avaliar mudanças:
   - **Major** (breaking): remoção de token/componente, renomeação de token, mudança de API de componente (props removidas/renomeadas), alteração de valor default que quebra layout
   - **Minor** (additive): novo token, novo componente, nova variante, nova prop opcional
   - **Patch** (fix): correção de bug visual, fix de acessibilidade, ajuste de valor de token

2. **Migration guide (obrigatório para major)**:
   - Arquivo `MIGRATION.md` na raiz do pacote
   - Lista exaustiva de breaking changes
   - Passo a passo de migração para cada breaking change
   - Código antes/depois para cada mudança
   - Script de migração automática (codemod) quando possível

3. **Paridade cross-framework** — antes de release major:
   - Mesmo conjunto de tokens em todos os frameworks
   - Mesmos componentes com mesma API (adaptada ao framework)
   - Visual regression comparativo entre frameworks
   - Tickets criados para frameworks que estão atrás

4. **Changelog** — verificar:
   - Entrada no `CHANGELOG.md` com a versão e data
   - Seções: Added, Changed, Fixed, Deprecated, Removed, Breaking
   - Cada entrada com referência ao MR/PR

5. **Storybook** — verificar:
   - Build completo sem erros
   - Novas stories para novos componentes
   - Stories atualizadas para componentes modificados
   - Deploy do Storybook atualizado

6. **Deprecação** — para tokens/componentes a serem removidos:
   - Marcar como `@deprecated` com mensagem de alternativa
   - Manter por pelo menos 1 minor release antes de remover
   - Documentar no changelog com alternativa sugerida
   - Log de warning em dev mode quando deprecated é usado

7. **Package readiness** — verificar:
   - `package.json` / `pubspec.yaml` com versão correta
   - Build de produção sem erros
   - Testes passando (100%)
   - Visual regression aprovado
   - Licença verificada
   - README atualizado

# Checklist de verificação

- [ ] Versão semver correta (major/minor/patch)
- [ ] CHANGELOG.md atualizado com todas as mudanças
- [ ] MIGRATION.md existe (se major release)
- [ ] Paridade cross-framework verificada (tokens + componentes)
- [ ] Storybook buildando sem erros
- [ ] Novas stories criadas para novos componentes
- [ ] Testes passando (100%)
- [ ] Visual regression aprovado (0 diffs não-revisados)
- [ ] axe-core: 0 violações
- [ ] Deprecated items marcados com alternativa
- [ ] Package version atualizada
- [ ] Build de produção sem erros
- [ ] README atualizado com novas features

# Exemplos

## Bom: release com migration guide

```markdown
# Migration Guide: v2.0.0

## Breaking Changes

### 1. Token `color-primary` renomeado para `color-brand-primary`

**Antes:**
```css
color: var(--fiserv-color-primary);
```

**Depois:**
```css
color: var(--fiserv-color-brand-primary);
```

**Codemod (buscar e substituir):**
```bash
find src -name "*.scss" -o -name "*.css" | xargs sed -i 's/--fiserv-color-primary/--fiserv-color-brand-primary/g'
```

### 2. Componente `FsrvModal` removido — usar `FsrvDialog`
(...)
```

## Ruim: release major sem migration guide

```
v2.0.0 — "Major update with breaking changes. See CHANGELOG."
# Sem MIGRATION.md, sem código antes/depois, sem codemod
```

# Escalation

- Breaking change impacta > 10 projetos consumidores: comunicar via canal de engineering + período de transição estendido
- Conflito de paridade entre frameworks: priorizar framework com maior base de usuários, criar tickets para os demais
- Vulnerabilidade em dependência do design system: patch release imediato

# Referências

- `.github/instructions/design-system-standards.md` — semver, versioning, deprecação
- `governance/skill-lifecycle.md` — ciclo de vida de assets
- `.github/instructions/documentation-standards.md` — padrões de changelog e documentação
