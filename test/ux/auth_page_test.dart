import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:prova_social/core/backend/auth_repository.dart';
import 'package:prova_social/core/theme/app_theme.dart';
import 'package:prova_social/features/auth/auth_page.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _user = {
  'id': '00000000-0000-4000-8000-000000000001',
  'aud': 'authenticated',
  'role': 'authenticated',
  'email': 'test@example.test',
  'created_at': '2026-01-01T00:00:00Z',
  'app_metadata': <String, dynamic>{},
  'user_metadata': {'display_name': 'Pessoa Teste'},
};

Session _session() => Session.fromJson({
  'access_token': 'test-token',
  'refresh_token': 'test-refresh',
  'token_type': 'bearer',
  'expires_in': 3600,
  'user': _user,
})!;

class _FakeAuthRepository extends AuthRepository {
  _FakeAuthRepository(this.controller)
    : super(client: Supabase.instance.client);

  final StreamController<AuthState> controller;

  @override
  Stream<AuthState> get changes => controller.stream;
}

Future<void> _openLogin(WidgetTester tester, AuthRepository repository) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark,
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => AuthPage(authRepository: repository),
                ),
              ),
              child: const Text('Abrir login'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Abrir login'));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://example.test',
      publishableKey: 'public-key',
      httpClient: MockClient(
        (request) async => http.Response('{}', 200, request: request),
      ),
      authOptions: const FlutterAuthClientOptions(autoRefreshToken: false),
    );
  });

  tearDownAll(() => Supabase.instance.dispose());

  testWidgets('pushed login always has a close button that returns', (
    tester,
  ) async {
    final repository = _FakeAuthRepository(StreamController<AuthState>());
    addTearDown(repository.controller.close);

    await _openLogin(tester, repository);
    expect(find.byTooltip('Fechar'), findsOneWidget);

    await tester.tap(find.byTooltip('Fechar'));
    await tester.pumpAndSettle();

    expect(find.byType(AuthPage), findsNothing);
    expect(find.text('Abrir login'), findsOneWidget);
  });

  testWidgets('pushed login closes itself when a session arrives', (
    tester,
  ) async {
    final repository = _FakeAuthRepository(StreamController<AuthState>());
    addTearDown(repository.controller.close);

    await _openLogin(tester, repository);
    expect(find.byType(AuthPage), findsOneWidget);

    repository.controller.add(AuthState(AuthChangeEvent.signedIn, _session()));
    await tester.pumpAndSettle();

    expect(find.byType(AuthPage), findsNothing);
    expect(find.text('Abrir login'), findsOneWidget);
  });

  testWidgets('form fields come before benefits at 320x800 with 2x text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 800),
            textScaler: TextScaler.linear(2),
          ),
          child: const AuthPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final email = find.text('E-mail');
    final benefit = find.text('Continue seus estudos em outros dispositivos.');
    expect(email, findsOneWidget);
    expect(benefit, findsOneWidget);
    expect(
      tester.getTopLeft(email).dy,
      lessThan(tester.getTopLeft(benefit).dy),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('login copy is honest and old promises are gone', (tester) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 800),
            textScaler: TextScaler.linear(2),
          ),
          child: const AuthPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Entrar na sua conta'), findsOneWidget);
    expect(
      find.text(
        'Entre para publicar, salvar e acessar suas provas em outros dispositivos. '
        'Você pode continuar explorando sem conta.',
      ),
      findsOneWidget,
    );
    expect(
      find.text('Continue seus estudos em outros dispositivos.'),
      findsOneWidget,
    );
    expect(
      find.text('Publique provas e participe das discussões.'),
      findsOneWidget,
    );
    expect(find.text('Salve provas na sua conta.'), findsOneWidget);
    expect(find.text('O que você ganha com uma conta'), findsOneWidget);

    expect(find.text('Acesse sua conta'), findsNothing);
    expect(
      find.text('Publique materiais, salve provas e sincronize seu progresso.'),
      findsNothing,
    );
    expect(
      find.text('Entre somente quando quiser publicar, salvar ou sincronizar.'),
      findsNothing,
    );
    expect(find.text('Publicação e biblioteca pessoal'), findsNothing);
    expect(
      find.text('Progresso protegido e disponível em outros aparelhos'),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });
}
