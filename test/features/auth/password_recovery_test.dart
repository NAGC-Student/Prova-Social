import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prova_social/core/backend/auth_repository.dart';
import 'package:prova_social/core/theme/app_theme.dart';
import 'package:prova_social/features/auth/auth_callback_error_page.dart';
import 'package:prova_social/features/auth/auth_gate.dart';
import 'package:prova_social/features/auth/password_recovery_page.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('password recovery event opens the new password form', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final auth = _FakeAuthRepository();
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await auth.dispose();
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: AuthGate(authRepository: auth),
      ),
    );
    await tester.pumpAndSettle();

    auth.events.add(const AuthState(AuthChangeEvent.passwordRecovery, null));
    await tester.pumpAndSettle();

    expect(find.text('Defina uma nova senha'), findsOneWidget);
    expect(find.byType(PasswordRecoveryPage), findsOneWidget);
  });

  testWidgets('expired auth callback offers a way back to sign-in', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final auth = _FakeAuthRepository();
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await auth.dispose();
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: AuthGate(authRepository: auth),
      ),
    );
    await tester.pumpAndSettle();

    auth.events.addError(
      const AuthApiException('Expired', code: 'otp_expired'),
    );
    await tester.pumpAndSettle();

    expect(find.byType(AuthCallbackErrorPage), findsOneWidget);
    expect(find.text('Este link não pôde ser validado'), findsOneWidget);
    expect(find.text('Voltar para entrar'), findsOneWidget);
  });

  testWidgets('new password is saved only after confirmation matches', (
    tester,
  ) async {
    String? savedPassword;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: PasswordRecoveryPage(
          onUpdatePassword: (password) async => savedPassword = password,
          onReturnToSignIn: () {},
          onComplete: () {},
        ),
      ),
    );

    await tester.enterText(
      find.byKey(const Key('new-password')),
      'new-password-123',
    );
    await tester.enterText(
      find.byKey(const Key('confirm-password')),
      'different-password',
    );
    await tester.tap(find.byKey(const Key('save-password')));
    await tester.pumpAndSettle();

    expect(savedPassword, isNull);
    expect(find.text('As senhas não coincidem.'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('confirm-password')),
      'new-password-123',
    );
    await tester.tap(find.byKey(const Key('save-password')));
    await tester.pumpAndSettle();

    expect(savedPassword, 'new-password-123');
    expect(find.text('Senha atualizada'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('expired recovery session shows actionable guidance', (
    tester,
  ) async {
    var returnedToSignIn = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: PasswordRecoveryPage(
          onUpdatePassword: (_) async {
            throw const AuthApiException('Expired', code: 'otp_expired');
          },
          onReturnToSignIn: () => returnedToSignIn = true,
          onComplete: () {},
        ),
      ),
    );

    await tester.enterText(
      find.byKey(const Key('new-password')),
      'new-password-123',
    );
    await tester.enterText(
      find.byKey(const Key('confirm-password')),
      'new-password-123',
    );
    await tester.tap(find.byKey(const Key('save-password')));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Este link expirou ou já foi usado. Volte à entrada e solicite outro.',
      ),
      findsOneWidget,
    );
    expect(find.text('Defina uma nova senha'), findsOneWidget);
    expect(find.byKey(const Key('return-to-sign-in')), findsOneWidget);
    await tester.tap(find.byKey(const Key('return-to-sign-in')));
    expect(returnedToSignIn, isTrue);
    expect(tester.takeException(), isNull);
  });
}

class _FakeAuthRepository extends AuthRepository {
  _FakeAuthRepository._(this.client) : super(client: client);

  factory _FakeAuthRepository() => _FakeAuthRepository._(
    SupabaseClient(
      'https://example.test',
      'public-key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    ),
  );

  final SupabaseClient client;
  final events = StreamController<AuthState>.broadcast();

  @override
  Stream<AuthState> get changes => events.stream;

  @override
  Future<void> updatePassword(String password) async {}

  Future<void> dispose() async {
    await events.close();
    client.dispose();
  }
}
