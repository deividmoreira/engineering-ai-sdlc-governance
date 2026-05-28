---
name: flutter
description: Instruções para desenvolvimento Flutter/Dart seguindo padrões corporativos e design system FIDS.
appliesTo: [Flutter]
version: 1.0.0
---

# Flutter

Instruções obrigatórias para projetos Flutter/Dart. Todo app Flutter deve seguir estas convenções para garantir consistência visual com o design system FIDS, qualidade de código e acessibilidade.

## Stack padrão

| Ferramenta | Versão mínima | Propósito |
|------------|---------------|-----------|
| Flutter | 3.x | Framework |
| Dart | 3.x | Linguagem |
| Riverpod | 2.5+ | State management (preferido) |
| GoRouter | 14+ | Routing declarativo |
| Dio | 5+ | HTTP client |
| flutter_form_builder | 9+ | Formulários |
| Material 3 | — | Design foundation |
| flutter_test | — | Widget tests |
| golden_toolkit | — | Golden tests (visual regression) |

## Theme — integração com FIDS

### Configuração do tema

```dart
// lib/theme/fiserv_theme.dart
import 'package:flutter/material.dart';

class FiservTheme {
  static ThemeData light() {
    return ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFFFF6600),  // Fiserv Brand Orange
        brightness: Brightness.light,
      ),
      textTheme: _textTheme,
      inputDecorationTheme: _inputDecorationTheme,
      elevatedButtonTheme: _elevatedButtonTheme,
      // ... demais component themes
    );
  }

  static const _textTheme = TextTheme(
    displayLarge: TextStyle(fontSize: 36, fontWeight: FontWeight.w700),   // font-size-4xl
    displayMedium: TextStyle(fontSize: 30, fontWeight: FontWeight.w700),  // font-size-3xl
    headlineLarge: TextStyle(fontSize: 24, fontWeight: FontWeight.w600),  // font-size-2xl
    headlineMedium: TextStyle(fontSize: 20, fontWeight: FontWeight.w600), // font-size-xl
    titleLarge: TextStyle(fontSize: 18, fontWeight: FontWeight.w500),     // font-size-lg
    bodyLarge: TextStyle(fontSize: 16, fontWeight: FontWeight.w400),      // font-size-md
    bodyMedium: TextStyle(fontSize: 14, fontWeight: FontWeight.w400),     // font-size-sm
    labelSmall: TextStyle(fontSize: 12, fontWeight: FontWeight.w400),     // font-size-xs
  );
}
```

### Consumo do tema

```dart
// ✅ Correto — usar Theme.of(context)
Container(
  color: Theme.of(context).colorScheme.primary,
  padding: const EdgeInsets.all(FiservSpacing.md),  // 16.0
  child: Text(
    'Título',
    style: Theme.of(context).textTheme.headlineMedium,
  ),
)

// ❌ Proibido — valores hardcoded
Container(
  color: const Color(0xFFFF6600),
  padding: const EdgeInsets.all(16),
  child: Text('Título', style: TextStyle(fontSize: 20)),
)
```

### Constantes de espaçamento

```dart
// lib/theme/fiserv_spacing.dart
abstract class FiservSpacing {
  static const double none = 0;
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
  static const double xxl = 48;
  static const double xxxl = 64;
}

// lib/theme/fiserv_radius.dart
abstract class FiservRadius {
  static const double none = 0;
  static const double xs = 2;
  static const double sm = 4;
  static const double md = 6;
  static const double lg = 8;
  static const double xl = 12;
  static final BorderRadius full = BorderRadius.circular(9999);
}
```

## Widgets — regras de composição

### Regras obrigatórias

1. **Composição sobre herança**: nunca estender `StatelessWidget`/`StatefulWidget` via herança complexa
2. **Widgets pequenos e focados**: extrair build methods para widgets separados quando > 50 linhas
3. **const constructors**: sempre que possível para habilitar rebuild optimizations
4. **Naming**: PascalCase, prefixo `Fsrv` para widgets do design system (`FsrvButton`, `FsrvStatusChip`)

```dart
// ✅ Correto — widget pequeno, const, focado
class FsrvStatusChip extends StatelessWidget {
  const FsrvStatusChip({
    super.key,
    required this.status,
    this.label,
  });

  final String status;
  final String? label;

  @override
  Widget build(BuildContext context) {
    return Chip(
      label: Text(label ?? status),
      backgroundColor: _colorForStatus(context),
    );
  }

  Color _colorForStatus(BuildContext context) {
    return switch (status) {
      'active' => Theme.of(context).colorScheme.primary,
      'error' => Theme.of(context).colorScheme.error,
      _ => Theme.of(context).colorScheme.surfaceContainerHighest,
    };
  }
}
```

### StatelessWidget vs StatefulWidget

| Usar StatelessWidget | Usar StatefulWidget |
|---------------------|---------------------|
| UI depende apenas de props/context | Animações com `AnimationController` |
| Estado gerenciado externamente (Riverpod) | `TextEditingController`, `ScrollController` |
| Componentes puramente presentacionais | Focus management complexo |

## State management — Riverpod

### Providers

```dart
// ✅ Correto — provider tipado, autodispose
@riverpod
Future<List<User>> users(UsersRef ref) async {
  final client = ref.watch(apiClientProvider);
  return client.getUsers();
}

// ✅ Correto — Notifier para estado mutável
@riverpod
class UserFilter extends _$UserFilter {
  @override
  UserFilterState build() => const UserFilterState();

  void setSearchTerm(String term) {
    state = state.copyWith(searchTerm: term);
  }
}
```

### Regras

- `ref.watch` para dependências reativas — nunca `ref.read` em build
- `ref.read` somente em callbacks (onPressed, onTap)
- `autoDispose` por default — manter estado apenas quando explicitamente necessário
- Nunca colocar lógica de negócio dentro de widgets — isolar em providers/notifiers

## Routing — GoRouter

```dart
final routerProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: '/dashboard',
    redirect: (context, state) {
      final isAuthenticated = ref.read(authProvider).isAuthenticated;
      if (!isAuthenticated && !state.matchedLocation.startsWith('/login')) {
        return '/login';
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/dashboard',
        builder: (context, state) => const DashboardScreen(),
      ),
    ],
  );
});
```

## Testes

### Widget tests (≥ 70% dos testes)

```dart
testWidgets('deve exibir status chip com label correta', (tester) async {
  await tester.pumpWidget(
    const MaterialApp(
      home: Scaffold(body: FsrvStatusChip(status: 'active', label: 'Ativo')),
    ),
  );

  expect(find.text('Ativo'), findsOneWidget);
});
```

### Golden tests (visual regression)

```dart
testWidgets('FsrvButton golden test', (tester) async {
  await tester.pumpWidgetBuilder(
    const FsrvButton(label: 'Salvar', variant: FsrvButtonVariant.primary),
    surfaceSize: const Size(200, 60),
  );

  await expectLater(
    find.byType(FsrvButton),
    matchesGoldenFile('goldens/button_primary.png'),
  );
});
```

- Golden files versionados no repositório (`test/golden/`)
- Atualizar com `flutter test --update-goldens` e revisar diffs
- CI deve falhar em golden mismatch

### Integration tests

```dart
// integration_test/login_flow_test.dart
testWidgets('login flow completo', (tester) async {
  app.main();
  await tester.pumpAndSettle();

  await tester.enterText(find.byType(TextFormField).first, 'user@fiserv.com');
  await tester.enterText(find.byType(TextFormField).last, 'password');
  await tester.tap(find.text('Entrar'));
  await tester.pumpAndSettle();

  expect(find.text('Dashboard'), findsOneWidget);
});
```

## Acessibilidade

- Usar `Semantics` para informação não visível
- `ExcludeSemantics` para elementos decorativos
- Touch targets: mínimo 48×48 dp
- Testar com Accessibility Scanner (Android) e Accessibility Inspector (iOS)
- `MediaQuery.textScaleFactorOf(context)` — nunca fixar tamanho de texto

## Performance

- **const** em tudo que é possível (widgets, listas, valores)
- **RepaintBoundary** para widgets que mudam frequentemente dentro de árvores estáticas
- **ListView.builder** / **GridView.builder** para listas longas (nunca ListView com children diretos para > 20 itens)
- **Isolates** para processamento pesado (parsing JSON grande, criptografia)
- **Caching**: usar Riverpod `keepAlive` para dados frequentemente acessados

## Estrutura de projeto

```
lib/
├── widgets/
│   ├── atoms/
│   ├── molecules/
│   └── organisms/
├── screens/
├── providers/
├── services/
├── models/
├── theme/
│   ├── fiserv_theme.dart
│   ├── fiserv_spacing.dart
│   ├── fiserv_radius.dart
│   └── fiserv_colors.dart
├── l10n/
├── utils/
└── main.dart
test/
├── widget/
├── golden/
├── unit/
└── integration_test/
```

## Referências

- `.github/instructions/frontend-standards.md`
- `.github/instructions/design-system-standards.md`
- `.github/instructions/accessibility-standards.md`
- `.github/instructions/observability.md` — logging, Splunk/Dynatrace, correlação
- `.github/instructions/design-tokens.instructions.md`

## Logging e Monitoramento

### Logger centralizado
- Criar classe `AppLogger` que encapsula toda saída de log (nunca usar `print()` ou `debugPrint()` em produção)
- Saída JSON estruturada com campos: `timestamp` (ISO 8601 UTC), `level`, `service`, `sessionId`, `deviceId` (hash), `screen`, `action`, `message`
- Package recomendado: `logger` com custom printer JSON ou `logging` com JSON formatter
- Níveis: `ERROR`, `WARN`, `INFO`, `DEBUG` — `DEBUG` desabilitado em produção
- Logs enviados para backend collector API via HTTP (nunca direto para Splunk)

### Error handling global
- `FlutterError.onError` para capturar erros de framework (widget build, layout)
- `PlatformDispatcher.instance.onError` para capturar erros assíncronos não tratados
- `runZonedGuarded()` no `main()` como safety net para erros não capturados
- Sanitizar stack traces (remover paths locais) antes de enviar
- Enviar erros para Dynatrace Mobile Agent e para AppLogger

### Dynatrace Mobile Agent
- Integrar via `dynatrace_flutter_plugin` — configuração no `pubspec.yaml`
- Auto-instrumentation de HTTP requests (dio, http) e lifecycle events
- Custom actions: `Dynatrace.instance.enterAction('nomeDaAcao')` para medir fluxos de usuário
- Custom errors: `action.reportError('nome', 'mensagem')` para erros de aplicação
- User tags: `Dynatrace.instance.identifyUser(hashedUserId)` — nunca PII
- Crash reporting: captura automática de crashes nativos e Dart exceptions

### Campos obrigatórios mobile

| Campo | Descrição | Obrigatório |
|-------|-----------|-------------|
| `timestamp` | ISO 8601 UTC | Sim |
| `level` | ERROR, WARN, INFO, DEBUG | Sim |
| `service` | Nome do app (ex: `payment-app-mobile`) | Sim |
| `sessionId` | ID da sessão do usuário | Sim |
| `deviceId` | Hash do device ID (nunca IMEI ou ID real) | Sim |
| `screen` | Tela atual (route name) | Sim |
| `action` | Ação do usuário (ex: `tap.pay_button`) | Recomendado |
| `message` | Descrição do evento | Sim |
| `os` | Plataforma (android/ios) | Recomendado |
| `appVersion` | Versão do app | Recomendado |

### Anti-patterns mobile logging
- ❌ `print()` / `debugPrint()` em código de produção
- ❌ Enviar logs direto para Splunk do dispositivo (expor credentials)
- ❌ Logar device ID real (IMEI, UDID) — sempre usar hash
- ❌ Stack traces com paths absolutos locais
- ❌ Identificar usuário com dados PII no Dynatrace
