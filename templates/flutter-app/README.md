# flutter-app

Template baseline para aplicações Flutter com design system FIDS/Fiserv.

## Stack

| Tecnologia | Versão | Propósito |
|------------|--------|-----------|
| Flutter | 3.x | Framework |
| Dart | 3.x | Linguagem |
| Riverpod | 2.5+ | State management |
| GoRouter | 14+ | Routing declarativo |
| Dio | 5+ | HTTP client |
| flutter_form_builder | 9+ | Formulários |
| Material 3 | — | Design foundation |
| golden_toolkit | — | Visual regression (golden tests) |
| `fiserv_design_system_flutter` | latest | Design system corporativo |

## Estrutura

```
lib/
├── widgets/
│   ├── atoms/               # FsrvButton, FsrvInput, FsrvIcon
│   ├── molecules/           # FsrvSearchBar, FsrvFormField
│   └── organisms/           # FsrvHeader, FsrvSidebar, FsrvDataTable
├── screens/                 # Telas (rotas)
├── providers/               # Riverpod providers
├── services/                # Chamadas API (Dio)
├── models/                  # Data classes (freezed)
├── theme/
│   ├── fiserv_theme.dart    # ThemeData com ColorScheme.fromSeed(#FF6600)
│   ├── fiserv_spacing.dart  # Constantes de espaçamento (grid 4px)
│   ├── fiserv_radius.dart   # Constantes de border-radius
│   └── fiserv_colors.dart   # Extensão de cores semânticas
├── l10n/                    # Localização (ARB files)
├── utils/                   # Funções utilitárias
└── main.dart                # Entry point
test/
├── widget/                  # Widget tests
├── golden/                  # Golden tests (visual regression)
├── unit/                    # Unit tests (providers, services)
└── integration_test/        # Integration tests (fluxos completos)
```

## Design system integration

```dart
// lib/main.dart
import 'package:fiserv_design_system_flutter/theme.dart';

void main() {
  runApp(const FiservApp());
}

class FiservApp extends StatelessWidget {
  const FiservApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Fiserv App',
      theme: FiservTheme.light(),  // ← ThemeData com seed #FF6600
      routerConfig: goRouter,
    );
  }
}
```

```dart
// lib/theme/fiserv_theme.dart
class FiservTheme {
  static ThemeData light() {
    return ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFFFF6600),
        brightness: Brightness.light,
      ),
      // ... component themes
    );
  }
}
```

## CI/CD (GitLab)

```yaml
stages:
  - analyze
  - test
  - build

analyze:
  script:
    - flutter analyze --fatal-infos
    - dart format --set-exit-if-changed lib/ test/
    - bash ci-hooks/design-token-check.sh

test:
  script:
    - flutter test --coverage
    - flutter test test/golden/ --update-goldens  # ou verificar match

build-android:
  script:
    - flutter build apk --release
  rules:
    - if: $CI_COMMIT_BRANCH == "main"

build-ios:
  script:
    - flutter build ipa --release
  rules:
    - if: $CI_COMMIT_BRANCH == "main"
```

## Hooks incluídos

| Hook | Gate |
|------|------|
| `ci-hooks/design-token-check.sh` | Pre-PR — detecta Color(), EdgeInsets() hardcoded em Dart |

> **Nota**: Flutter não usa Storybook. Visual regression é via golden tests.
> Acessibilidade é verificada via `meetsGuideline()` nos widget tests e Accessibility Scanner.

## Quality gates

| Gate | Meta |
|------|------|
| Cobertura de testes | ≥ 90% |
| Golden tests | 0 diffs não-revisados |
| `flutter analyze` | 0 infos, 0 warnings, 0 errors |
| `dart format` | Formatação consistente |
| Accessibility (tap targets) | ≥ 48×48dp |
| Hardcoded values | 0 em código de produção |

## Referências

- `.github/instructions/design-system-standards.md`
- `.github/instructions/frontend-standards.md`
- `.github/instructions/accessibility-standards.md`
- `.github/instructions/flutter.instructions.md`
- `.github/instructions/design-tokens.instructions.md`
