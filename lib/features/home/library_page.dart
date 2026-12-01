import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/theme/app_theme.dart';
import '../../core/backend/local_exam_store.dart';
import '../../core/backend/attempt_sync_service.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/exam_list_tile.dart';
import '../../domain/models/exam.dart';
import '../publish/publish_page.dart';
import 'home_common.dart';

class LibraryPage extends StatelessWidget {
  const LibraryPage({
    required this.exams,
    required this.localExams,
    required this.localError,
    required this.onRetryLocal,
    required this.onRemoveDownload,
    required this.onExplore,
    required this.onPublish,
    required this.saved,
    required this.onOpen,
    required this.onSignIn,
    required this.onSave,
    required this.pendingAttempts,
    required this.startedExams,
    required this.onContinue,
    required this.completedAttempts,
    required this.onPending,
    required this.onResult,
    super.key,
  });

  final List<LocalExam> localExams;
  final String? localError;
  final VoidCallback onRetryLocal;
  final Future<void> Function(LocalExam exam) onRemoveDownload;
  final VoidCallback onExplore;
  final VoidCallback onPublish;
  final List<Exam> exams;
  final Set<String> saved;
  final ValueChanged<Exam> onOpen;
  final VoidCallback onSignIn;
  final ValueChanged<String> onSave;
  final List<PendingAttempt> pendingAttempts;
  final List<Exam> startedExams;
  final ValueChanged<Exam> onContinue;
  final Map<String, ExamResult> completedAttempts;
  final ValueChanged<PendingAttempt> onPending;
  final ValueChanged<ExamResult> onResult;

  @override
  Widget build(BuildContext context) {
    final savedExams = exams.where((exam) => saved.contains(exam.id)).toList();
    final signedIn = Supabase.instance.client.auth.currentUser != null;
    final downloadedExams = localExams
        .where((item) => item.downloaded)
        .toList(growable: false);
    final offlineImageBytes = downloadedExams.fold<int>(
      0,
      (total, item) => total + item.offlineImageBytes,
    );
    return PageScroll(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text.rich(
            TextSpan(
              children: [
                const TextSpan(text: 'Sua '),
                TextSpan(
                  text: 'biblioteca',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
              ],
            ),
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 8),
          Text(
            'Acesse suas provas salvas e gerencie seus arquivos.',
            style: Theme.of(context).textTheme.bodyLarge,
          ),
          const SizedBox(height: 24),
          Card(
            elevation: 1,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: const BoxDecoration(
                        color: EmeraldColors.surfaceHighlight,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.lock_outline_rounded,
                        color: EmeraldColors.primaryLight,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Privadas neste aparelho',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Suas provas privadas ficam neste aparelho. Exporte uma cópia antes de limpar dados ou desinstalar.',
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: onPublish,
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Importar ou criar prova'),
                  ),
                ),
                if (!signedIn) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: onSignIn,
                      icon: const Icon(Icons.login_rounded),
                      label: const Text('Entrar na conta'),
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (!signedIn) ...[
            const SizedBox(height: 14),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    const Icon(
                      Icons.info_outline_rounded,
                      color: EmeraldColors.primaryLight,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Entre para acessar favoritos públicos. As provas locais continuam privadas.',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          if (localError != null) ...[
            const SizedBox(height: 16),
            ListTile(
              title: Text(localError!),
              trailing: IconButton(
                onPressed: onRetryLocal,
                tooltip: 'Tentar novamente',
                icon: const Icon(Icons.refresh),
              ),
            ),
          ],
          if (startedExams.isNotEmpty) ...[
            const SizedBox(height: 28),
            const SectionTitle('Em andamento neste aparelho'),
            ...startedExams.map(
              (exam) => ListTile(
                leading: const Icon(Icons.play_circle_outline),
                title: Text(exam.title),
                subtitle: const Text('Continuar prova em andamento'),
                onTap: () => onContinue(exam),
              ),
            ),
            const SizedBox(height: 16),
          ],
          if (downloadedExams.isNotEmpty) ...[
            const SectionTitle('Baixadas para uso offline'),
            Text(
              '${_formatByteSize(offlineImageBytes)} ocupados por imagens offline',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            ...downloadedExams.map(
              (item) => ListTile(
                leading: const Icon(Icons.download_done_rounded),
                title: Text(item.title),
                subtitle: Text(
                  '${item.questions.length} questões · '
                  '${_formatByteSize(item.offlineImageBytes)} em imagens',
                ),
                onTap: () => onOpen(item.exam),
                trailing: Wrap(
                  spacing: 0,
                  children: [
                    IconButton(
                      tooltip: 'Começar prova offline',
                      onPressed: () => onOpen(item.exam),
                      icon: const Icon(Icons.play_arrow_rounded),
                    ),
                    IconButton(
                      tooltip: 'Remover prova baixada',
                      onPressed: () => onRemoveDownload(item),
                      icon: const Icon(Icons.delete_outline_rounded),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],
          ...localExams
              .where((item) => !item.downloaded)
              .map(
                (item) => ListTile(
                  leading: const Icon(Icons.lock_outline),
                  title: Text(
                    item.title.trim().isEmpty
                        ? 'Rascunho sem título'
                        : item.title,
                  ),
                  subtitle: Text(
                    item.pendingPublication
                        ? 'Publicação pendente de confirmação'
                        : 'Salva só para mim',
                  ),
                  onTap: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => ImportReviewPage(
                          title: item.title,
                          category: item.category,
                          source: item.source,
                          board: item.board,
                          institution: item.institution,
                          instance: item.instance,
                          sourceUrl: item.sourceUrl,
                          durationMinutes: item.durationMinutes,
                          year: item.year,
                          questions: item.questions,
                          localId: item.id,
                          pendingPublication: item.pendingPublication,
                          reviewIndex: item.reviewIndex,
                        ),
                      ),
                    );
                    onRetryLocal();
                  },
                  trailing: IconButton(
                    tooltip: 'Fazer prova',
                    onPressed:
                        item.questions.isEmpty ||
                            item.questions.any(
                              (q) =>
                                  q.statement.trim().isEmpty ||
                                  q.options.length < 2 ||
                                  q.correctIndex == null,
                            )
                        ? null
                        : () => onOpen(item.exam),
                    icon: const Icon(Icons.play_arrow),
                  ),
                ),
              ),
          const SizedBox(height: 28),
          if (pendingAttempts.isNotEmpty) ...[
            const SectionTitle('Entregas aguardando correção'),
            const SizedBox(height: 12),
            ...pendingAttempts.map(
              (item) => ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  item.state == AttemptSyncState.requiresAttention
                      ? Icons.error_outline_rounded
                      : Icons.cloud_off_rounded,
                ),
                title: Text(item.submission.exam.title),
                subtitle: Text(
                  item.state == AttemptSyncState.requiresAttention
                      ? 'Requer atenção'
                      : 'Salva no aparelho',
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => onPending(item),
              ),
            ),
            const SizedBox(height: 20),
          ],
          if (completedAttempts.isNotEmpty) ...[
            const SectionTitle('Provas concluídas'),
            const SizedBox(height: 12),
            ...completedAttempts.values.map(
              (result) => ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.check_circle_outline_rounded),
                title: Text(result.exam.title),
                subtitle: Text(
                  result.exam.isLocal ? 'Salva no aparelho' : 'Sincronizada',
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => onResult(result),
              ),
            ),
            const SizedBox(height: 20),
          ],
          const SectionTitle('Provas salvas'),
          const SizedBox(height: 12),
          if (savedExams.isEmpty)
            EmptyState(
              icon: EmptyStateVariants.noSavedExams.icon,
              title: EmptyStateVariants.noSavedExams.title,
              message: EmptyStateVariants.noSavedExams.message,
              secondaryActionLabel: 'Explorar provas',
              onSecondaryAction: onExplore,
            )
          else
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 360,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 0.75,
              ),
              itemCount: savedExams.length,
              itemBuilder: (context, index) => ExamListTile(
                exam: savedExams[index],
                saved: true,
                onSaveToggle: () => onSave(savedExams[index].id),
                onTap: () => onOpen(savedExams[index]),
              ),
            ),
        ],
      ),
    );
  }
}

String _formatByteSize(int bytes) => bytes < 1024 * 1024
    ? '${(bytes / 1024).toStringAsFixed(0)} KB'
    : '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
