import 'package:flutter/material.dart';

import '../../domain/models/exam.dart';
import '../theme/app_theme.dart';

class SourceBadge extends StatelessWidget {
  const SourceBadge({
    required this.sourceType,
    this.sourceName,
    this.compact = false,
    super.key,
  });

  final ExamSourceType sourceType;
  final String? sourceName;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final (label, icon) = switch (sourceType) {
      ExamSourceType.official => ('Fonte oficial', Icons.verified_outlined),
      ExamSourceType.community => (
        'Enviado pela comunidade',
        Icons.people_outline_rounded,
      ),
      ExamSourceType.unverified => (
        'Fonte não verificada',
        Icons.help_outline_rounded,
      ),
    };
    final shortLabel = switch (sourceType) {
      ExamSourceType.official => 'Oficial',
      ExamSourceType.community => 'Comunidade',
      ExamSourceType.unverified => 'Não verificada',
    };
    final color = sourceType == ExamSourceType.official
        ? colors.primary
        : colors.onSurfaceVariant;
    final normalizedSource = sourceName?.trim();
    final hasSourceName =
        normalizedSource != null && normalizedSource.isNotEmpty;
    final sourceLabel = normalizedSource == null || normalizedSource.isEmpty
        ? 'Fonte não informada'
        : 'Fonte: $normalizedSource';
    final visibleLabel = compact && hasSourceName
        ? '$shortLabel · $normalizedSource'
        : compact
        ? shortLabel
        : label;
    return Tooltip(
      message: '$label · $sourceLabel',
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: sourceType == ExamSourceType.official
              ? colors.primary.withValues(alpha: .14)
              : colors.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(7),
        ),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 6 : 8,
            vertical: compact ? 3 : 5,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 13, color: color),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      visibleLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      softWrap: false,
                      style: TextStyle(
                        fontSize: AppTypography.caption,
                        fontWeight: FontWeight.w700,
                        color: color,
                      ),
                    ),
                  ),
                ],
              ),
              if (!compact && hasSourceName)
                Padding(
                  padding: const EdgeInsets.only(left: 18, top: 2),
                  child: Text(
                    sourceLabel,
                    maxLines: compact ? 1 : 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: AppTypography.micro,
                      fontWeight: FontWeight.w500,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
