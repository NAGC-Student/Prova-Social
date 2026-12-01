import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/emerald_backdrop.dart';

class ImportSteps extends StatelessWidget {
  const ImportSteps({required this.current, super.key});
  final int current;

  @override
  Widget build(BuildContext context) {
    const labels = ['Arquivo', 'Identificação', 'Processamento', 'Revisão'];
    final colors = Theme.of(context).colorScheme;
    return Row(
      children: List.generate(labels.length, (index) {
        final active = index <= current;
        return Expanded(
          child: Column(
            children: [
              Container(
                height: 4,
                margin: EdgeInsets.only(
                  right: index == labels.length - 1 ? 0 : 4,
                ),
                decoration: BoxDecoration(
                  color: active
                      ? colors.primary
                      : colors.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                labels[index],
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: AppTypography.caption,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                  color: active ? colors.primary : colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        );
      }),
    );
  }
}

class PrivacyNote extends StatelessWidget {
  const PrivacyNote({super.key});

  @override
  Widget build(BuildContext context) => StudySurface(
    padding: const EdgeInsets.all(20),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: EmeraldColors.surfaceHighlight,
            borderRadius: BorderRadius.circular(14),
          ),
          child: const Icon(
            Icons.lock_outline_rounded,
            color: EmeraldColors.primaryLight,
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Text(
            'Rascunhos ficam privados. Uma prova só aparece para a comunidade depois da revisão e publicação.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ),
      ],
    ),
  );
}
