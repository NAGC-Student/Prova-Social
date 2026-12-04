import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/backend/auth_repository.dart';
import '../../core/widgets/brand_loading.dart';
import 'auth_callback_error_page.dart';
import 'auth_page.dart';
import '../home/home_page.dart';
import '../onboarding/onboarding_page.dart';
import 'password_recovery_page.dart';

class AuthGate extends StatefulWidget {
  const AuthGate({this.authRepository, super.key});

  final AuthRepository? authRepository;

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  late final AuthRepository _authRepository;
  StreamSubscription<AuthState>? _authSubscription;
  bool? completed;
  var _passwordRecovery = false;
  var _authCallbackError = false;

  @override
  void initState() {
    super.initState();
    _authRepository = widget.authRepository ?? AuthRepository();
    _authSubscription = _authRepository.changes.listen(
      _handleAuthState,
      onError: _handleAuthError,
    );
    _load();
  }

  void _handleAuthState(AuthState state) {
    if (state.event == AuthChangeEvent.passwordRecovery && mounted) {
      setState(() {
        _passwordRecovery = true;
        _authCallbackError = false;
      });
    }
  }

  void _handleAuthError(Object error, StackTrace stackTrace) {
    debugPrint('[AUTH_CALLBACK] falhou: ${error.runtimeType}');
    debugPrint('[AUTH_CALLBACK] stack: $stackTrace');
    const expiredLinkCodes = {
      'flow_state_expired',
      'flow_state_not_found',
      'otp_expired',
      'bad_code_verifier',
    };
    if (error is AuthException &&
        expiredLinkCodes.contains(error.code) &&
        mounted) {
      setState(() {
        _authCallbackError = true;
        _passwordRecovery = false;
      });
    }
  }

  Future<void> _load() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      if (mounted) {
        setState(
          () => completed = preferences.getBool('onboarding_complete') ?? false,
        );
      }
    } catch (error, stackTrace) {
      debugPrint('[ONBOARDING_STATE] falhou: ${error.runtimeType}');
      debugPrint('[ONBOARDING_STATE] stack: $stackTrace');
      if (mounted) setState(() => completed = true);
    }
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_authCallbackError) {
      return AuthCallbackErrorPage(
        onReturnToSignIn: _returnToSignIn,
        onContinueWithoutAccount: () {
          setState(() => _authCallbackError = false);
        },
      );
    }
    if (_passwordRecovery) {
      return PasswordRecoveryPage(
        onUpdatePassword: _authRepository.updatePassword,
        onReturnToSignIn: _returnToSignIn,
        onComplete: () => setState(() => _passwordRecovery = false),
      );
    }
    if (completed == null) {
      return const Scaffold(body: Center(child: BrandLoading()));
    }
    return completed! ? const HomePage() : const OnboardingPage();
  }

  void _returnToSignIn() {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => const AuthPage(closeAfterAuth: true),
      ),
    );
  }
}
