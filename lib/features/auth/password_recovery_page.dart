import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class PasswordRecoveryPage extends StatefulWidget {
  const PasswordRecoveryPage({
    required this.onUpdatePassword,
    required this.onReturnToSignIn,
    required this.onComplete,
    super.key,
  });

  final Future<void> Function(String password) onUpdatePassword;
  final VoidCallback onReturnToSignIn;
  final VoidCallback onComplete;

  @override
  State<PasswordRecoveryPage> createState() => _PasswordRecoveryPageState();
}

class _PasswordRecoveryPageState extends State<PasswordRecoveryPage> {
  final _formKey = GlobalKey<FormState>();
  final _password = TextEditingController();
  final _confirmation = TextEditingController();
  var _loading = false;
  var _complete = false;
  var _hidePassword = true;
  var _hideConfirmation = true;
  String? _errorMessage;

  @override
  void dispose() {
    _password.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _errorMessage = null;
    });
    try {
      await widget.onUpdatePassword(_password.text);
      if (mounted) setState(() => _complete = true);
    } on AuthException catch (error, stackTrace) {
      _logFailure(error, stackTrace);
      if (mounted) {
        setState(() => _errorMessage = _authErrorMessage(error));
      }
    } catch (error, stackTrace) {
      _logFailure(error, stackTrace);
      if (mounted) {
        setState(
          () => _errorMessage = 'Não foi possível atualizar a senha. Confira sua conexão e tente novamente.',
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _logFailure(Object error, StackTrace stackTrace) {
    debugPrint('[PASSWORD_RECOVERY] falhou: ${error.runtimeType}');
    debugPrint('[PASSWORD_RECOVERY] stack: $stackTrace');
  }

  String _authErrorMessage(AuthException error) {
    if (_isExpiredLinkError(error)) {
      return 'Este link expirou ou já foi usado. Volte à entrada e solicite outro.';
    }
    if (error.statusCode == '429') {
      return 'Muitas tentativas. Aguarde um pouco e tente novamente.';
    }
    if (error.code == 'weak_password') {
      return 'A senha não atende aos requisitos. Tente uma combinação diferente.';
    }
    return 'Não foi possível atualizar a senha. Confira sua conexão e tente novamente.';
  }

  bool _isExpiredLinkError(AuthException error) {
    const expiredLinkCodes = {
      'flow_state_expired',
      'flow_state_not_found',
      'otp_expired',
      'bad_code_verifier',
    };
    return error is AuthSessionMissingException ||
        error.statusCode == '401' ||
        expiredLinkCodes.contains(error.code);
  }

  @override
  Widget build(BuildContext context) {
    if (_complete) return _successView(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Icon(
                      Icons.lock_reset_rounded,
                      size: 48,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(height: 24),
                    Text(
                      'Defina uma nova senha',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Escolha uma senha com pelo menos 8 caracteres.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                    const SizedBox(height: 28),
                    TextFormField(
                      key: const Key('new-password'),
                      controller: _password,
                      obscureText: _hidePassword,
                      autofillHints: const [AutofillHints.newPassword],
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        labelText: 'Nova senha',
                        prefixIcon: const Icon(Icons.lock_outline_rounded),
                        suffixIcon: IconButton(
                          onPressed: () =>
                              setState(() => _hidePassword = !_hidePassword),
                          tooltip: _hidePassword
                              ? 'Mostrar senha'
                              : 'Ocultar senha',
                          icon: Icon(
                            _hidePassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                        ),
                      ),
                      validator: (value) => (value?.length ?? 0) < 8
                          ? 'Use pelo menos 8 caracteres.'
                          : null,
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      key: const Key('confirm-password'),
                      controller: _confirmation,
                      obscureText: _hideConfirmation,
                      autofillHints: const [AutofillHints.newPassword],
                      textInputAction: TextInputAction.done,
                      onFieldSubmitted: (_) {
                        if (!_loading) _submit();
                      },
                      decoration: InputDecoration(
                        labelText: 'Confirme a nova senha',
                        prefixIcon: const Icon(Icons.lock_outline_rounded),
                        suffixIcon: IconButton(
                          onPressed: () => setState(
                            () => _hideConfirmation = !_hideConfirmation,
                          ),
                          tooltip: _hideConfirmation
                              ? 'Mostrar confirmação'
                              : 'Ocultar confirmação',
                          icon: Icon(
                            _hideConfirmation
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                        ),
                      ),
                      validator: (value) => value != _password.text
                          ? 'As senhas não coincidem.'
                          : null,
                    ),
                    if (_errorMessage case final message?) ...[
                      const SizedBox(height: 16),
                      Text(
                        message,
                        key: const Key('password-recovery-error'),
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                    FilledButton(
                      key: const Key('save-password'),
                      onPressed: _loading ? null : _submit,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        child: _loading
                            ? const SizedBox.square(
                                dimension: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Text('Salvar nova senha'),
                      ),
                    ),
                    TextButton(
                      key: const Key('return-to-sign-in'),
                      onPressed: _loading ? null : widget.onReturnToSignIn,
                      child: const Text('Voltar para entrar'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _successView(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Icon(
                  Icons.check_circle_outline_rounded,
                  size: 52,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(height: 24),
                Text(
                  'Senha atualizada',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 12),
                Text(
                  'Sua senha foi alterada. Você já pode voltar ao aplicativo.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
                const SizedBox(height: 28),
                FilledButton(
                  onPressed: widget.onComplete,
                  child: const Text('Voltar ao aplicativo'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
