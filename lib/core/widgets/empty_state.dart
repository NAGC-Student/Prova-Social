import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

class EmptyState extends StatelessWidget {
  const EmptyState({
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.secondaryActionLabel,
    this.onSecondaryAction,
    super.key,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final String? secondaryActionLabel;
  final VoidCallback? onSecondaryAction;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(40),
                ),
                child: Icon(icon, size: 40, color: scheme.primary),
              ),
              const SizedBox(height: 20),
              Text(
                title,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              Text(
                message,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: scheme.onSurfaceVariant,
                  fontSize: AppTypography.body,
                ),
              ),
              if (actionLabel != null || secondaryActionLabel != null) ...[
                const SizedBox(height: 24),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    if (secondaryActionLabel != null &&
                        onSecondaryAction != null)
                      OutlinedButton.icon(
                        onPressed: onSecondaryAction,
                        icon: const Icon(Icons.search_rounded),
                        label: Text(secondaryActionLabel!),
                      ),
                    if (actionLabel != null && onAction != null)
                      FilledButton.icon(
                        onPressed: onAction,
                        icon: const Icon(Icons.add_rounded),
                        label: Text(actionLabel!),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class EmptyStateVariants {
  static const noExams = (
    icon: Icons.menu_book_outlined,
    title: 'Nenhuma prova disponível',
    message:
        'Ainda não há provas publicadas. Importe um PDF ou explore o catálogo.',
  );

  static const noSavedExams = (
    icon: Icons.bookmark_outline_rounded,
    title: 'Sua biblioteca está vazia',
    message: 'Salve provas para estudar offline ou continue de onde parou.',
  );

  static const noSearchResults = (
    icon: Icons.search_off_rounded,
    title: 'Nenhum resultado encontrado',
    message: 'Tente ajustar os filtros ou busque por outros termos.',
  );

  static const noHistory = (
    icon: Icons.history_outlined,
    title: 'Sem histórico de provas',
    message: 'As provas que você finalizar aparecerão aqui.',
  );

  static const noAttempts = (
    icon: Icons.assignment_outlined,
    title: 'Nenhuma prova em andamento',
    message: 'Comece uma prova para acompanhar seu progresso.',
  );

  static const noOffline = (
    icon: Icons.cloud_off_outlined,
    title: 'Nenhuma prova baixada',
    message: 'Baixe provas para resolver sem conexão.',
  );

  static const networkError = (
    icon: Icons.wifi_off_rounded,
    title: 'Sem conexão',
    message: 'Verifique sua internet e tente novamente.',
  );
}
