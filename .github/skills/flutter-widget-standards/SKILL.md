---
name: flutter-widget-standards
description: Validar widgets Flutter quanto a composição, state management e integração com design system.
category: build
appliesTo: [Flutter]
version: 1.0.0
---

# Objetivo

Garantir que widgets Flutter sigam os padrões corporativos de composição, usem corretamente Riverpod para state management, integrem com Material 3 e FiservTheme e atendam requisitos de qualidade.

# Quando usar

- Ao criar novo widget Flutter
- Ao refatorar widget existente
- Ao revisar PR com código Flutter/Dart
- Ao integrar widget com design system FIDS

# Instruções

1. **Composição** — verificar:
   - Widget pequeno e focado (< 50 linhas de build method idealmente)
   - Composição via sub-widgets (não métodos build privados longos)
   - `const` constructors sempre que possível
   - Naming: PascalCase com prefixo `Fsrv` para design system (`FsrvButton`)
2. **State management** — verificar uso correto:
   - StatelessWidget para UI pura
   - StatefulWidget somente quando precisa de controllers, animations, focus nodes
   - Riverpod (preferido) para estado compartilhado
   - Nunca `setState` para atualizar estado compartilhado entre widgets
3. **Theme** — verificar:
   - `Theme.of(context)` para cores, tipografia
   - `FiservSpacing`, `FiservRadius` para espaçamento e border-radius
   - `ColorScheme.fromSeed(seedColor: Color(0xFFFF6600))` como base
   - Nunca `Color()`, `EdgeInsets()`, `TextStyle()` com valores hardcoded
4. **Performance** — verificar:
   - `const` em widgets estáticos
   - `ListView.builder` para listas longas
   - `RepaintBoundary` para widgets com alta frequência de rebuild
5. **Testes** — verificar:
   - Widget tests para interações
   - Golden tests para aparência visual
   - `find.byType`, `find.text`, `find.byKey` para queries
6. **Acessibilidade** — verificar:
   - `Semantics` widget para informação não visível
   - Touch targets ≥ 48×48dp
   - `ExcludeSemantics` para decorativos

# Checklist de verificação

- [ ] Widget pequeno e focado (composição, não herança)
- [ ] `const` constructor quando possível
- [ ] State management adequado (Riverpod para compartilhado, StatefulWidget para controllers)
- [ ] Cores via `Theme.of(context).colorScheme` (sem hardcode)
- [ ] Espaçamento via `FiservSpacing` constants (sem hardcode)
- [ ] `ListView.builder` para listas com > 20 itens
- [ ] Widget tests existem
- [ ] Golden test para componentes visuais do design system
- [ ] `Semantics` para elementos não auto-descritivos
- [ ] Touch targets ≥ 48×48dp

# Exemplos

## Bom: widget composto, const, themed

```dart
class FsrvUserCard extends StatelessWidget {
  const FsrvUserCard({super.key, required this.user, this.onTap});
  final User user;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Card(
      margin: const EdgeInsets.all(FiservSpacing.sm),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(FiservRadius.md),
        child: Padding(
          padding: const EdgeInsets.all(FiservSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(user.name, style: textTheme.titleLarge),
              const SizedBox(height: FiservSpacing.xs),
              Text(user.email, style: textTheme.bodyMedium?.copyWith(color: colorScheme.onSurfaceVariant)),
            ],
          ),
        ),
      ),
    );
  }
}
```

## Ruim: hardcoded values, widget gigante

```dart
class UserCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(16),
      color: Color(0xFFF6F6F6),
      child: Column(children: [
        Text(user.name, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: Color(0xFF333333))),
        // ... 100+ mais linhas
      ]),
    );
  }
}
```

# Escalation

- Widget com > 100 linhas de build: decompor em sub-widgets
- Uso de package não aprovado: consultar catálogo de dependências
- Comportamento específico de plataforma (iOS vs Android): isolar em `platform/`

# Referências

- `.github/instructions/flutter.instructions.md` — padrões Flutter detalhados
- `.github/instructions/frontend-standards.md` — quality gates, performance
- `.github/instructions/design-system-standards.md` — tokens, theming
