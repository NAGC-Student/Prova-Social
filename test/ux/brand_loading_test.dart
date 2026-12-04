import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:prova_social/core/backend/auth_repository.dart';
import 'package:prova_social/core/widgets/brand.dart';
import 'package:prova_social/core/widgets/brand_loading.dart';
import 'package:prova_social/features/auth/auth_gate.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _FakeAuthRepository extends AuthRepository {
  _FakeAuthRepository(this.controller)
    : super(client: Supabase.instance.client);

  final StreamController<AuthState> controller;

  @override
  Stream<AuthState> get changes => controller.stream;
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

  setUp(() => SharedPreferences.setMockInitialValues({}));

  tearDownAll(() => Supabase.instance.dispose());

  testWidgets('BrandLoading shows the brand mark and the message', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: BrandLoading())),
    );

    expect(find.byType(BrandMark), findsOneWidget);
    expect(find.text('Carregando…'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('a freshly mounted AuthGate shows BrandLoading', (tester) async {
    final controller = StreamController<AuthState>.broadcast();
    SharedPreferences.setMockInitialValues({'onboarding_complete': true});

    await tester.pumpWidget(
      MaterialApp(
        home: AuthGate(authRepository: _FakeAuthRepository(controller)),
      ),
    );

    expect(find.byType(BrandLoading), findsOneWidget);
    expect(find.byType(BrandMark), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await controller.close();
  });
}
