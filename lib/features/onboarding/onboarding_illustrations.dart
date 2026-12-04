import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';

enum OnboardingVisual { search, focusMode, review, wrongExam }

class OnboardingSlide {
  const OnboardingSlide({
    required this.visual,
    required this.title,
    required this.body,
    required this.chips,
  });

  final OnboardingVisual visual;
  final String title;
  final String body;
  final List<String> chips;
}

class OnboardingIllustration extends StatelessWidget {
  const OnboardingIllustration({required this.visual, super.key});

  final OnboardingVisual visual;

  @override
  Widget build(BuildContext context) => switch (visual) {
    OnboardingVisual.search => _StaticExample(
      description:
          'busca por concurso, banca ou matéria com a fonte sempre visível',
      child: const _SearchExample(),
    ),
    OnboardingVisual.focusMode => _StaticExample(
      description: 'tela de resolução no Modo Foco',
      child: const _FocusModeExample(),
    ),
    OnboardingVisual.review => _StaticExample(
      description:
          'resumo de resultado com acertos, erros e desempenho por matéria',
      child: const _ReviewExample(),
    ),
    OnboardingVisual.wrongExam => _StaticExample(
      description:
          'cartão com questões erradas para revisar em uma nova tentativa',
      child: const _WrongExamExample(),
    ),
  };
}

class _FocusModeExample extends StatelessWidget {
  const _FocusModeExample();

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final compact = constraints.maxHeight < 170;
      final rowCount = compact ? 2 : 3;
      final rowHeight = compact ? 24.0 : 32.0;
      final sectionGap = compact ? AppSpacing.xs : AppSpacing.sm;
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.center_focus_strong_rounded,
                color: EmeraldColors.primaryLight,
              ),
              const SizedBox(width: AppSpacing.xs),
              Flexible(
                child: Text(
                  'Modo Foco',
                  style: Theme.of(context).textTheme.titleSmall,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          SizedBox(height: sectionGap),
          const _PreviewLine(widthFactor: .88),
          const SizedBox(height: AppSpacing.xs),
          const _PreviewLine(widthFactor: .72),
          SizedBox(height: sectionGap),
          for (var index = 0; index < rowCount; index++) ...[
            Container(
              height: rowHeight,
              margin: const EdgeInsets.only(bottom: AppSpacing.xs),
              decoration: BoxDecoration(
                color: EmeraldColors.surfaceElevated,
                border: Border.all(color: EmeraldColors.border),
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
            ),
          ],
        ],
      );
    },
  );
}

class _PreviewLine extends StatelessWidget {
  const _PreviewLine({required this.widthFactor});

  final double widthFactor;

  @override
  Widget build(BuildContext context) => FractionallySizedBox(
    alignment: Alignment.centerLeft,
    widthFactor: widthFactor,
    child: Container(
      height: 10,
      decoration: BoxDecoration(
        color: EmeraldColors.border,
        borderRadius: BorderRadius.circular(AppRadius.full),
      ),
    ),
  );
}

class _StaticExample extends StatelessWidget {
  const _StaticExample({required this.description, required this.child});

  final String description;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Exemplo ilustrativo: $description',
    child: ExcludeSemantics(
      child: IgnorePointer(
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.md),
          decoration: BoxDecoration(
            color: EmeraldColors.surface,
            border: Border.all(color: EmeraldColors.border),
            borderRadius: BorderRadius.circular(AppRadius.card),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _ExampleBadge(),
              const SizedBox(height: AppSpacing.sm),
              child,
            ],
          ),
        ),
      ),
    ),
  );
}

class _ExampleBadge extends StatelessWidget {
  const _ExampleBadge();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(
      horizontal: AppSpacing.sm,
      vertical: AppSpacing.xs,
    ),
    decoration: BoxDecoration(
      border: Border.all(color: EmeraldColors.border),
      borderRadius: BorderRadius.circular(AppRadius.full),
    ),
    child: Text(
      'Exemplo',
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
        color: EmeraldColors.textMuted,
        fontWeight: FontWeight.w600,
        letterSpacing: .2,
      ),
    ),
  );
}

class _SearchExample extends StatelessWidget {
  const _SearchExample();

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final scaled = MediaQuery.textScalerOf(context).scale(AppTypography.body);
      final compact =
          constraints.maxHeight < AppSpacing.xxl * 2 ||
          scaled > AppTypography.titleLarge;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const _SearchRow(),
          if (!compact) ...[
            const SizedBox(height: AppSpacing.sm),
            const _ExamRow(),
          ],
        ],
      );
    },
  );
}

class _SearchRow extends StatelessWidget {
  const _SearchRow();

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 44),
    padding: const EdgeInsets.symmetric(
      horizontal: AppSpacing.md,
      vertical: AppSpacing.sm,
    ),
    decoration: BoxDecoration(
      color: EmeraldColors.surfaceElevated,
      border: Border.all(color: EmeraldColors.border),
      borderRadius: BorderRadius.circular(AppRadius.sm),
    ),
    child: Row(
      children: [
        const Icon(
          Icons.search_rounded,
          size: 20,
          color: EmeraldColors.textSecondary,
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Text(
            'Concurso, banca ou matéria',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: EmeraldColors.textSecondary),
          ),
        ),
      ],
    ),
  );
}

class _ExamRow extends StatelessWidget {
  const _ExamRow();

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 44),
    padding: const EdgeInsets.symmetric(
      horizontal: AppSpacing.md,
      vertical: AppSpacing.sm,
    ),
    decoration: BoxDecoration(
      color: EmeraldColors.surfaceElevated,
      borderRadius: BorderRadius.circular(AppRadius.sm),
    ),
    child: Row(
      children: [
        const Icon(
          Icons.menu_book_outlined,
          size: 20,
          color: EmeraldColors.textSecondary,
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Prova Social',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleSmall,
              ),
              Text(
                'Fonte oficial · 40 questões',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: EmeraldColors.textSecondary),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _ReviewExample extends StatelessWidget {
  const _ReviewExample();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final scaled = MediaQuery.textScalerOf(context)
            .scale(AppTypography.body);
        final compact =
            constraints.maxHeight < AppSpacing.xxl * 2 ||
            scaled > AppTypography.titleLarge;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              '6 de 10 corretas',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: compact
                  ? theme.textTheme.titleSmall
                  : theme.textTheme.titleMedium,
            ),
            const SizedBox(height: AppSpacing.sm),
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.full),
              child: const LinearProgressIndicator(
                value: .6,
                minHeight: 6,
                color: EmeraldColors.textSecondary,
                backgroundColor: EmeraldColors.border,
              ),
            ),
            SizedBox(height: compact ? AppSpacing.xs : AppSpacing.md),
            Row(
              children: [
                const Icon(
                  Icons.check_circle_outline,
                  size: 18,
                  color: EmeraldColors.textSecondary,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    'Direito constitucional 4/6',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: EmeraldColors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
            if (!compact) ...[
              const SizedBox(height: AppSpacing.xs),
              Row(
                children: [
                  const Icon(
                    Icons.cancel_outlined,
                    size: 18,
                    color: EmeraldColors.textSecondary,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      'Português 2/4',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: EmeraldColors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        );
      },
    );
  }
}

class _WrongExamExample extends StatelessWidget {
  const _WrongExamExample();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(AppSpacing.sm),
        decoration: BoxDecoration(
          color: EmeraldColors.surfaceElevated,
          borderRadius: BorderRadius.circular(AppRadius.card),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.replay_rounded,
              size: 24,
              color: EmeraldColors.textSecondary,
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Questões para revisar',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    '12 questões',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: EmeraldColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
