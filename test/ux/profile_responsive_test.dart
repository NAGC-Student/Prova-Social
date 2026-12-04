import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:prova_social/core/theme/app_theme.dart';
import 'package:prova_social/features/home/profile_page.dart';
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

Future<void> _login() => Supabase.instance.client.auth.recoverSession(
  jsonEncode({
    'access_token': 'test-token',
    'refresh_token': 'test-refresh',
    'token_type': 'bearer',
    'expires_in': 3600,
    'expires_at': DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600,
    'user': _user,
  }),
);

Widget _profile({
  required bool signedIn,
  ProfileStats stats = const ProfileStats(),
}) => ProfilePage(
  onSaved: () {},
  onOffline: () {},
  onSync: () {},
  onSignIn: () {},
  onSignOut: () async {},
  signingOut: false,
  stats: stats,
);

Future<void> _pumpTablet(WidgetTester tester, Widget child) async {
  tester.view.physicalSize = const Size(800, 1280);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark,
      home: Scaffold(
        body: MediaQuery(
          data: const MediaQueryData(
            size: Size(800, 1280),
            textScaler: TextScaler.linear(2.0),
          ),
          child: child,
        ),
      ),
    ),
  );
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

  setUp(() async {
    await Supabase.instance.client.auth.signOut();
    SharedPreferences.setMockInitialValues({});
  });

  tearDownAll(() => Supabase.instance.dispose());

  testWidgets('visitor profile fits a 800x1280 tablet at 2x text', (
    tester,
  ) async {
    await _pumpTablet(tester, _profile(signedIn: false));

    expect(find.text('Visitante'), findsOneWidget);
    expect(find.text('Provas salvas'), findsOneWidget);
    expect(find.text('Provas baixadas'), findsOneWidget);
    expect(find.text('Atualizar meus dados'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('signed-in profile fits a 800x1280 tablet at 2x text', (
    tester,
  ) async {
    await _login();
    await _pumpTablet(tester, _profile(signedIn: true));

    expect(find.text('Pessoa Teste'), findsOneWidget);
    expect(find.text('Atualizar meus dados'), findsOneWidget);
    expect(find.text('Sair da conta'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('profile shows real local counts in the summary', (tester) async {
    await _pumpTablet(
      tester,
      _profile(
        signedIn: true,
        stats: const ProfileStats(
          started: 2,
          completed: 3,
          saved: 4,
          offline: 1,
        ),
      ),
    );

    expect(find.text('Meu resumo'), findsOneWidget);
    expect(find.text('Em andamento'), findsOneWidget);
    expect(find.text('Concluídas'), findsOneWidget);
    expect(find.text('Salvas'), findsOneWidget);
    expect(find.text('Sem internet'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
