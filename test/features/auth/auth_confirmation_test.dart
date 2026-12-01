import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:prova_social/core/backend/auth_repository.dart';
import 'package:prova_social/core/theme/app_theme.dart';
import 'package:prova_social/features/auth/auth_page.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('resends signup confirmation and applies a cooldown', (
    tester,
  ) async {
    final auth = _FakeAuthRepository();
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      auth.client.dispose();
    });

    await _openSignup(tester, auth);
    await _fillAndSubmitSignup(tester);

    expect(find.byKey(const Key('confirmation-message')), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('resend-confirmation')));
    await tester.tap(find.byKey(const Key('resend-confirmation')));
    await tester.pumpAndSettle();

    expect(auth.resendEmails, ['student@example.com']);
    expect(find.text('Reenviar em 60s'), findsOneWidget);
    expect(
      tester
          .widget<TextButton>(find.byKey(const Key('resend-confirmation')))
          .onPressed,
      isNull,
    );

    await tester.pump(const Duration(seconds: 60));
    await tester.pumpAndSettle();

    expect(find.text('Reenviar confirmação'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('explains rate limits and temporarily disables resend', (
    tester,
  ) async {
    final auth = _FakeAuthRepository()
      ..resendError = const AuthApiException(
        'Rate limit exceeded',
        code: 'over_email_send_rate_limit',
      );
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      auth.client.dispose();
    });

    await _openSignup(tester, auth);
    await _fillAndSubmitSignup(tester);
    await tester.ensureVisible(find.byKey(const Key('resend-confirmation')));
    await tester.tap(find.byKey(const Key('resend-confirmation')));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Muitas tentativas. Aguarde alguns minutos antes de tentar novamente.',
      ),
      findsOneWidget,
    );
    expect(find.text('Reenviar em 60s'), findsOneWidget);
    expect(
      tester
          .widget<TextButton>(find.byKey(const Key('resend-confirmation')))
          .onPressed,
      isNull,
    );
    expect(tester.takeException(), isNull);
  });
}

Future<void> _openSignup(WidgetTester tester, _FakeAuthRepository auth) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark,
      home: AuthPage(authRepository: auth),
    ),
  );
  await tester.pumpAndSettle();
  await tester.ensureVisible(find.text('Criar uma conta'));
  await tester.tap(find.text('Criar uma conta'));
  await tester.pumpAndSettle();
}

Future<void> _fillAndSubmitSignup(WidgetTester tester) async {
  final fields = find.byType(TextFormField);
  await tester.enterText(fields.at(0), 'Estudante');
  await tester.enterText(fields.at(1), 'student@example.com');
  await tester.enterText(fields.at(2), 'student-password');
  await tester.ensureVisible(find.text('Criar conta'));
  await tester.tap(find.text('Criar conta'));
  await tester.pumpAndSettle();
}

class _FakeAuthRepository extends AuthRepository {
  _FakeAuthRepository._(this.client) : super(client: client);

  factory _FakeAuthRepository() => _FakeAuthRepository._(
    SupabaseClient(
      'https://example.test',
      'public-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((_) async => http.Response('{}', 200)),
    ),
  );

  final SupabaseClient client;
  final resendEmails = <String>[];
  AuthException? resendError;

  @override
  Stream<AuthState> get changes => Stream<AuthState>.empty();

  @override
  Future<AuthResponse> signUp({
    required String email,
    required String password,
    required String displayName,
  }) async => AuthResponse();

  @override
  Future<void> resendSignupConfirmation(String email) async {
    if (resendError case final error?) throw error;
    resendEmails.add(email);
  }
}
