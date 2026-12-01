import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/exam_list_tile.dart';
import '../../core/widgets/skeleton.dart';
import '../../core/widgets/emerald_backdrop.dart';
import '../../domain/models/exam.dart';
import '../../features/search/search_page.dart';

class HomeFeed extends StatelessWidget {
  const HomeFeed({
    required this.exams,
    required this.filters,
    required this.startedExams,
    required this.loading,
    required this.error,
    required this.onRetry,
    required this.hasMore,
    required this.loadingMore,
    required this.loadMoreError,
    required this.onLoadMore,
    required this.saved,
    required this.onSave,
    required this.onOpen,
    required this.onPublish,
    required this.onContinue,
    required this.onFiltersChanged,
    required this.onClearFilters,
    super.key,
  });

  final List<Exam> exams;
  final ExamSearchFilters filters;
  final List<Exam> startedExams;
  final bool loading;
  final String? error;
  final VoidCallback onRetry;
  final bool hasMore;
  final bool loadingMore;
  final String? loadMoreError;
  final VoidCallback onLoadMore;
  final Set<String> saved;
  final ValueChanged<String> onSave;
  final ValueChanged<Exam> onOpen;
  final VoidCallback onPublish;
  final ValueChanged<Exam> onContinue;
  final VoidCallback onFiltersChanged;
  final VoidCallback onClearFilters;

  @override
  Widget build(BuildContext context) {
    final hasFilters = filters != const ExamSearchFilters();
    final filteredExams = filters.apply(exams);
    return SingleChildScrollView(
      child: Column(
        children: [
          const SizedBox(height: 12),
          StudySurface(
            highlighted: true,
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (startedExams.isNotEmpty) ...[
                  Row(
                    children: [
                      const Icon(Icons.play_circle_outline_rounded, size: 22),
                      const SizedBox(width: 8),
                      Text(
                        'Continuar provas',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ...startedExams.map(
                    (exam) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.play_circle_outline_rounded),
                      title: Text(exam.title),
                      subtitle: const Text('Disponível offline'),
                      onTap: () => onContinue(exam),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                Text.rich(
                  TextSpan(
                    children: [
                      const TextSpan(text: 'Encontre sua próxima '),
                      TextSpan(
                        text: 'prova',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                    ],
                  ),
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    fontSize: MediaQuery.sizeOf(context).width < 600
                        ? AppTypography.heroMobile
                        : AppTypography.heroDesktop,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Materiais publicados pela comunidade, com origem visível.',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: _SearchBox(
                        onTap: () => openGlobalSearch(context, onOpen),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filledTonal(
                      onPressed: exams.isEmpty ? null : onFiltersChanged,
                      tooltip: 'Filtrar provas carregadas',
                      icon: Badge(
                        isLabelVisible: hasFilters,
                        label: Text('${filters.activeCount}'),
                        child: const Icon(Icons.tune_rounded),
                      ),
                    ),
                  ],
                ),
                if (hasFilters) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Filtros aplicados às ${exams.length} provas já carregadas.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                if (error != null && exams.isEmpty)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Não foi possível carregar as provas',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: AppSpacing.xs),
                          Text(error!),
                          const SizedBox(height: AppSpacing.sm),
                          OutlinedButton.icon(
                            onPressed: onRetry,
                            icon: const Icon(Icons.refresh_rounded),
                            label: const Text('Tentar novamente'),
                          ),
                        ],
                      ),
                    ),
                  )
                else if (loading && exams.isEmpty)
                  const ExamListSkeleton()
                else if (exams.isEmpty)
                  EmptyState(
                    icon: EmptyStateVariants.noExams.icon,
                    title: EmptyStateVariants.noExams.title,
                    message: EmptyStateVariants.noExams.message,
                    actionLabel: 'Importar PDF',
                    onAction: onPublish,
                    secondaryActionLabel: 'Explorar provas',
                    onSecondaryAction: () => openGlobalSearch(context, onOpen),
                  )
                else if (filteredExams.isEmpty)
                  EmptyState(
                    icon: Icons.filter_list_off_rounded,
                    title: 'Nenhuma prova combina com os filtros',
                    message: hasMore
                        ? 'Carregue mais provas ou ajuste os filtros para ampliar os resultados.'
                        : 'Tente remover filtros ou buscar por outros termos.',
                    secondaryActionLabel: 'Limpar filtros',
                    onSecondaryAction: onClearFilters,
                  )
                else
                  _ExamGrid(
                    exams: filteredExams,
                    saved: saved,
                    onSave: onSave,
                    onOpen: onOpen,
                  ),
                if (loadMoreError != null)
                  ListTile(
                    title: Text(loadMoreError!),
                    trailing: IconButton(
                      onPressed: onLoadMore,
                      icon: const Icon(Icons.refresh_rounded),
                      tooltip: 'Tentar novamente',
                    ),
                  )
                else if (hasMore && !loadingMore)
                  ListTile(
                    title: const Text('Carregar mais provas'),
                    onTap: onLoadMore,
                    leading: const Icon(Icons.cloud_download_rounded),
                  )
                else if (loadingMore)
                  const ListTile(
                    leading: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    title: Text('Carregando mais provas...'),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SearchBox extends StatelessWidget {
  const _SearchBox({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.surfaceContainerHighest,
    borderRadius: BorderRadius.circular(16),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            const Icon(Icons.search_rounded),
            const SizedBox(width: 12),
            Flexible(
              child: Text(
                'Buscar provas, bancas, assuntos...',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _ExamGrid extends StatelessWidget {
  const _ExamGrid({
    required this.exams,
    required this.saved,
    required this.onSave,
    required this.onOpen,
  });
  final List<Exam> exams;
  final Set<String> saved;
  final ValueChanged<String> onSave;
  final ValueChanged<Exam> onOpen;

  @override
  Widget build(BuildContext context) => ListView.separated(
    shrinkWrap: true,
    physics: const NeverScrollableScrollPhysics(),
    itemCount: exams.length,
    itemBuilder: (_, index) => ExamListTile(
      exam: exams[index],
      saved: saved.contains(exams[index].id),
      onSaveToggle: () => onSave(exams[index].id),
      onTap: () => onOpen(exams[index]),
    ),
    separatorBuilder: (_, _) => const SizedBox(height: 6),
  );
}
