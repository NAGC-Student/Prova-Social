import 'package:flutter/material.dart';

class AuthCallbackErrorPage extends StatelessWidget {
  const AuthCallbackErrorPage({
    required this.onReturnToSignIn,
    required this.onContinueWithoutAccount,
    super.key,
  });

  final VoidCallback onReturnToSignIn;
  final VoidCallback onContinueWithoutAccount;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Icon(
                  Icons.link_off_rounded,
                  size: 48,
                  color: Theme.of(context).colorScheme.error,
                ),
                const SizedBox(height: 24),
                Text(
                  'Este link não pôde ser validado',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 12),
                Text(
                  'Ele pode ter expirado ou já ter sido usado. Volte à entrada '
                  'para solicitar outro link.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
                const SizedBox(height: 28),
                FilledButton(
                  onPressed: onReturnToSignIn,
                  child: const Text('Voltar para entrar'),
                ),
                TextButton(
                  onPressed: onContinueWithoutAccount,
                  child: const Text('Continuar sem conta'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
