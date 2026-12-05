---
name: visual-regression-testing
description: Configurar e manter testes de regressão visual com Chromatic, Percy ou golden tests.
category: test
appliesTo: [React, Angular, Flutter]
version: 1.0.0
---

# Objetivo

Garantir que mudanças visuais em componentes do design system sejam detectadas, revisadas e aprovadas antes de merge, usando snapshots automatizados e comparação visual.

# Quando usar

- Ao criar novo componente do design system
- Ao alterar estilos, tokens ou layout de componente existente
- Ao configurar visual regression em novo projeto
- Ao resolver diff visual não intencional

# Instruções

1. **Selecionar ferramenta** por framework:
   - React/Angular (Storybook): **Chromatic** (preferido) ou Percy
   - Flutter: **Golden tests** (`matchesGoldenFile`)

2. **Configurar snapshots — Web (Chromatic)**:
   - Integrar Chromatic no CI (`chromatic --project-token=$TOKEN`)
   - Definir viewports para snapshots: `[375, 768, 1440]` (mobile, tablet, desktop)
   - Configurar stories que NÃO devem ter snapshot (animações): `chromatic: { disableSnapshot: true }`

3. **Configurar golden tests — Flutter**:
   - Criar golden test por componente do design system
   - Armazenar goldens em `test/golden/`
   - CI deve falhar em mismatch de golden
   - Atualizar goldens: `flutter test --update-goldens`

4. **Definir baseline**:
   - Branch `main` = baseline de referência
   - Todo PR compara contra o baseline de `main`
   - Diffs devem ser revisados e aprovados explicitamente

5. **Revisar diffs**:
   - Diff intencional (ex: mudança de token): aprovar com justificativa
   - Diff não intencional (ex: mudança inesperada de padding): investigar e corrigir
   - **Zero diffs não-revisados** antes de merge

6. **Viewport matrix** — garantir cobertura em:
   - Mobile (375px / 360dp)
   - Tablet (768px / 600dp)
   - Desktop (1440px / 1024dp)

# Checklist de verificação

- [ ] Ferramenta de visual regression configurada (Chromatic / golden tests)
- [ ] CI integrado com snapshot comparison
- [ ] Viewports definidos (mobile, tablet, desktop)
- [ ] Baseline de `main` configurado
- [ ] Stories animadas excluídas de snapshot
- [ ] Processo de review de diffs documentado
- [ ] Zero diffs não-revisados antes de merge

# Exemplos

## Web — Chromatic no CI (GitLab)

```yaml
visual-regression:
  stage: test
  image: node:20
  script:
    - npm ci
    - npx chromatic --project-token=$CHROMATIC_TOKEN --exit-zero-on-changes
  rules:
    - if: $CI_PIPELINE_SOURCE == "merge_request_event"
  artifacts:
    reports:
      - chromatic-report.json
```

## Flutter — Golden tests

```dart
testWidgets('FsrvButton primary golden', (tester) async {
  await tester.pumpWidgetBuilder(
    const FsrvButton(label: 'Salvar', variant: FsrvButtonVariant.primary),
    surfaceSize: const Size(200, 60),
  );

  await expectLater(
    find.byType(FsrvButton),
    matchesGoldenFile('goldens/button_primary.png'),
  );
});

testWidgets('FsrvButton disabled golden', (tester) async {
  await tester.pumpWidgetBuilder(
    const FsrvButton(label: 'Salvar', disabled: true),
    surfaceSize: const Size(200, 60),
  );

  await expectLater(
    find.byType(FsrvButton),
    matchesGoldenFile('goldens/button_disabled.png'),
  );
});
```

## Storybook — configuração de viewports

```tsx
const meta: Meta<typeof Card> = {
  title: 'Molecules/Card',
  component: Card,
  parameters: {
    chromatic: {
      viewports: [375, 768, 1440],
    },
  },
};
```

# Escalation

- Diffs frequentes sem mudança de código: investigar fonts/rendering inconsistente entre CI e local
- Golden tests flaky: avaliar threshold tolerance ou migrar para Chromatic
- Volume > 500 snapshots: avaliar custo e otimizar com snapshot seletivo

# Referências

- `.github/instructions/design-system-standards.md` — Storybook requirements, tokens
- `.github/instructions/frontend-standards.md` — quality gates (0 diffs não-revisados)
- `.github/instructions/storybook.instructions.md` — configuração de Chromatic
