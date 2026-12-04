import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/backend/auth_repository.dart';
import '../../core/widgets/brand.dart';
import '../home/home_page.dart';

class AuthPage extends StatefulWidget {
  const AuthPage({this.closeAfterAuth = false, this.authRepository, super.key});

  final bool closeAfterAuth;
  final AuthRepository? authRepository;

  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _name = TextEditingController();
  late final AuthRepository _auth;
  Timer? _resendTimer;
  var _createAccount = false;
  var _loading = false;
  var _hidePassword = true;
  var _closed = false;
  var _awaitingEmailConfirmation = false;
  var _confirmationMessageIsError = false;
  var _resendCooldownSeconds = 0;
  String? _confirmationMessage;
  StreamSubscription<AuthState>? _authSubscription;

  @override
  void initState() {
    super.initState();
    _auth = widget.authRepository ?? AuthRepository();
    _authSubscription = _auth.changes.listen(
      (state) {
        if (state.session != null &&
            mounted &&
            (widget.closeAfterAuth || Navigator.of(context).canPop())) {
          _closeWithSuccess();
        }
      },
      onError: (Object error, StackTrace stackTrace) {
        debugPrint('[AUTH_STATE] falhou: ${error.runtimeType}');
        debugPrint('[AUTH_STATE] stack: $stackTrace');
      },
    );
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _name.dispose();
    _resendTimer?.cancel();
    _authSubscription?.cancel();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      if (_createAccount) {
        final response = await _auth.signUp(
          email: _email.text,
          password: _password.text,
          displayName: _name.text,
        );
        if (mounted && response.session == null) {
          setState(() {
            _awaitingEmailConfirmation = true;
            _confirmationMessage = 'Confira sua caixa de entrada e a pasta de spam para confirmar a conta.';
            _confirmationMessageIsError = false;
          });
        }
      } else {
        await _auth.signIn(email: _email.text, password: _password.text);
      }
    } on AuthException catch (error) {
      if (mounted) _message(_friendlyMessage(error), error: true);
    } catch (_) {
      if (mounted) {
        _message(
          'Não foi possível entrar agora. Tente novamente.',
          error: true,
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _resendConfirmation() async {
    final email = _email.text.trim();
    if (!RegExp(r'^.+@.+\..+$').hasMatch(email)) {
      setState(() {
        _confirmationMessage = 'Digite um e-mail válido para reenviar.';
        _confirmationMessageIsError = true;
      });
      return;
    }

    setState(() => _loading = true);
    try {
      await _auth.resendSignupConfirmation(email);
      if (mounted) {
        setState(() {
          _confirmationMessage = 'Se a conta ainda precisar de confirmação, enviaremos outro e-mail.';
          _confirmationMessageIsError = false;
        });
        _startResendCooldown();
      }
    } on AuthException catch (error) {
      if (mounted) {
        setState(() {
          _confirmationMessage = _friendlyMessage(error);
          _confirmationMessageIsError = true;
        });
        if (error.code == 'over_email_send_rate_limit' ||
            error.code == 'over_request_rate_limit') {
          _startResendCooldown();
        }
      }
    } catch (error, stackTrace) {
      debugPrint('[AUTH_CONFIRMATION] falhou: ${error.runtimeType}');
      debugPrint('[AUTH_CONFIRMATION] stack: $stackTrace');
      if (mounted) {
        setState(() {
          _confirmationMessage = 'Não foi possível reenviar agora. Confira sua conexão e tente novamente.';
          _confirmationMessageIsError = true;
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _startResendCooldown() {
    _resendTimer?.cancel();
    setState(() => _resendCooldownSeconds = 60);
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        _resendCooldownSeconds--;
        if (_resendCooldownSeconds == 0) timer.cancel();
      });
    });
  }

  Future<void> _signInWithGoogle() async {
    setState(() => _loading = true);
    try {
      final opened = await _auth.signInWithGoogle();
      if (!opened && mounted) {
        _message('Não foi possível abrir o login do Google.', error: true);
      }
    } on AuthException catch (error) {
      if (mounted) _message(_friendlyMessage(error), error: true);
    } catch (_) {
      if (mounted) {
        _message('Não foi possível iniciar o login do Google.', error: true);
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _resetPassword() async {
    final email = _email.text.trim();
    if (!RegExp(r'^.+@.+\..+$').hasMatch(email)) {
      _message('Digite seu e-mail antes de recuperar a senha.', error: true);
      return;
    }
    setState(() => _loading = true);
    try {
      await _auth.sendPasswordReset(email);
      if (mounted) _message('Enviamos o link de recuperação para seu e-mail.');
    } on AuthException catch (error) {
      if (mounted) _message(_friendlyMessage(error), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _closeWithSuccess() {
    if (_closed) return;
    _closed = true;
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop(true);
    } else {
      navigator.pushReplacement(
        MaterialPageRoute<void>(builder: (_) => const HomePage()),
      );
    }
  }

  void _dismiss() {
    if (_closed) return;
    _closed = true;
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop(false);
    } else {
      navigator.pushReplacement(
        MaterialPageRoute<void>(builder: (_) => const HomePage()),
      );
    }
  }

  String _friendlyMessage(AuthException error) {
    switch (error.code) {
      case 'invalid_credentials':
        return 'E-mail ou senha incorretos.';
      case 'email_not_confirmed':
        return 'Confirme seu e-mail antes de entrar.';
      case 'user_already_exists':
        return 'Já existe uma conta com este e-mail.';
      case 'over_email_send_rate_limit':
      case 'over_request_rate_limit':
        return 'Muitas tentativas. Aguarde alguns minutos antes de tentar novamente.';
      default:
        return error.message;
    }
  }

  void _message(String text, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(text),
        backgroundColor: error
            ? Theme.of(context).colorScheme.error
            : Theme.of(context).colorScheme.primary,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: widget.closeAfterAuth || Navigator.of(context).canPop()
        ? AppBar(
            leading: IconButton(
              onPressed: _dismiss,
              icon: const Icon(Icons.close_rounded),
              tooltip: 'Fechar',
            ),
          )
        : null,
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
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: BrandLockup(),
                    ),
                  ),
                  const SizedBox(height: 36),
                  Text(
                    _createAccount ? 'Crie sua conta' : 'Entrar na sua conta',
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Entre para publicar, salvar e acessar suas provas em outros dispositivos. '
                    'Você pode continuar explorando sem conta.',
                    style: Theme.of(context).textTheme.bodyLarge,
                  ),
                  const SizedBox(height: 32),
                  OutlinedButton.icon(
                    onPressed: _loading ? null : _signInWithGoogle,
                    icon: const Icon(Icons.account_circle_outlined),
                    label: const Padding(
                      padding: EdgeInsets.symmetric(vertical: 13),
                      child: Text('Continuar com Google'),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: const [
                      Expanded(child: Divider()),
                      Flexible(
                        flex: 3,
                        child: Padding(
                          padding: EdgeInsets.symmetric(horizontal: 12),
                          child: Text(
                            'ou use seu e-mail',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                      Expanded(child: Divider()),
                    ],
                  ),
                  const SizedBox(height: 18),
                  if (_createAccount) ...[
                    TextFormField(
                      controller: _name,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'Nome',
                        prefixIcon: Icon(Icons.person_outline_rounded),
                      ),
                      validator: (value) => (value?.trim().length ?? 0) < 2
                          ? 'Digite seu nome.'
                          : null,
                    ),
                    const SizedBox(height: 14),
                  ],
                  TextFormField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [AutofillHints.email],
                    decoration: const InputDecoration(
                      labelText: 'E-mail',
                      prefixIcon: Icon(Icons.mail_outline_rounded),
                    ),
                    validator: (value) =>
                        !RegExp(r'^.+@.+\..+$').hasMatch(value?.trim() ?? '')
                        ? 'Digite um e-mail válido.'
                        : null,
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _password,
                    obscureText: _hidePassword,
                    textInputAction: TextInputAction.done,
                    autofillHints: const [AutofillHints.password],
                    onFieldSubmitted: (_) {
                      if (!_loading) _submit();
                    },
                    decoration: InputDecoration(
                      labelText: 'Senha',
                      prefixIcon: const Icon(Icons.lock_outline_rounded),
                      suffixIcon: IconButton(
                        onPressed: () =>
                            setState(() => _hidePassword = !_hidePassword),
                        icon: Icon(
                          _hidePassword
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                        tooltip: _hidePassword
                            ? 'Mostrar senha'
                            : 'Ocultar senha',
                      ),
                    ),
                    validator: (value) => (value?.length ?? 0) < 8
                        ? 'Use pelo menos 8 caracteres.'
                        : null,
                  ),
                  const SizedBox(height: 22),
                  FilledButton(
                    onPressed: _loading ? null : _submit,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      child: _loading
                          ? const SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(_createAccount ? 'Criar conta' : 'Entrar'),
                    ),
                  ),
                  if (_createAccount && _awaitingEmailConfirmation) ...[
                    const SizedBox(height: 16),
                    Text(
                      _confirmationMessage ??
                          'Confirme seu e-mail para concluir o cadastro.',
                      key: const Key('confirmation-message'),
                      style: TextStyle(
                        color: _confirmationMessageIsError
                            ? Theme.of(context).colorScheme.error
                            : Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    TextButton(
                      key: const Key('resend-confirmation'),
                      onPressed: _loading || _resendCooldownSeconds > 0
                          ? null
                          : _resendConfirmation,
                      child: Text(
                        _resendCooldownSeconds > 0
                            ? 'Reenviar em ${_resendCooldownSeconds}s'
                            : 'Reenviar confirmação',
                      ),
                    ),
                  ],
                  if (!_createAccount)
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: _loading ? null : _resetPassword,
                        child: const Text('Esqueci minha senha'),
                      ),
                    ),
                  const SizedBox(height: 14),
                  TextButton(
                    onPressed: _loading
                        ? null
                        : () =>
                              setState(() => _createAccount = !_createAccount),
                    child: Text(
                      _createAccount ? 'Já tenho uma conta' : 'Criar uma conta',
                    ),
                  ),
                  if (widget.closeAfterAuth) ...[
                    const SizedBox(height: 4),
                    TextButton(
                      onPressed: _loading ? null : _dismiss,
                      child: const Text('Agora não'),
                    ),
                  ],
                  const SizedBox(height: 28),
                  Text(
                    'O que você ganha com uma conta',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 12),
                  const _AccountBenefit(
                    Icons.cloud_done_outlined,
                    'Continue seus estudos em outros dispositivos.',
                  ),
                  const SizedBox(height: 10),
                  const _AccountBenefit(
                    Icons.forum_outlined,
                    'Publique provas e participe das discussões.',
                  ),
                  const SizedBox(height: 10),
                  const _AccountBenefit(
                    Icons.bookmark_added_outlined,
                    'Salve provas na sua conta.',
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

class _AccountBenefit extends StatelessWidget {
  const _AccountBenefit(this.icon, this.text);

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, size: 20, color: Theme.of(context).colorScheme.primary),
      const SizedBox(width: 10),
      Expanded(
        child: Text(text, style: Theme.of(context).textTheme.bodyMedium),
      ),
    ],
  );
}
