import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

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
