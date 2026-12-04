import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'brand.dart';

/// Carregamento curto com a marca, evitando o “flash” de spinner genérico.
class BrandLoading extends StatelessWidget {
  const BrandLoading({this.message = 'Carregando…', super.key});

  final String message;

  @override
  Widget build(BuildContext context) => Semantics(
    label: message,
    liveRegion: true,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const BrandMark(size: 88),
        const SizedBox(height: AppSpacing.lg),
        if (MediaQuery.disableAnimationsOf(context))
          const Icon(
            Icons.hourglass_empty_rounded,
            color: EmeraldColors.textSecondary,
            size: 26,
          )
        else
          const SizedBox.square(
            dimension: 26,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          ),
        const SizedBox(height: AppSpacing.md),
        ExcludeSemantics(
          child: Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: EmeraldColors.textSecondary,
              fontSize: AppTypography.bodySmall,
            ),
          ),
        ),
      ],
    ),
  );
}
