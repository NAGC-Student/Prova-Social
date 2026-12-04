import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../core/backend/local_exam_store.dart';
import '../../core/backend/attempt_sync_service.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/exam_list_tile.dart';
import '../../domain/models/exam.dart';
import '../publish/publish_page.dart';
import 'home_common.dart';

enum LibrarySection { top, saved, offline }

class LibraryPage extends StatefulWidget {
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
    required this.signedIn,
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
  final bool signedIn;

  @override
  State<LibraryPage> createState() => LibraryPageState();
}

class LibraryPageState extends State<LibraryPage> {
  final _scrollController = ScrollController();
  final _inProgressKey = GlobalKey();
  final _offlineKey = GlobalKey();
  final _savedKey = GlobalKey();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void scrollTo(LibrarySection section) {
    if (section == LibrarySection.top) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          0,
          duration: AppMotion.of(context, AppMotion.normal),
          curve: Curves.easeOutCubic,
        );
      }
      return;
    }
    final key = switch (section) {
      LibrarySection.saved => _savedKey,
      LibrarySection.offline => _offlineKey,
      LibrarySection.top => null,
    };
    if (key == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final target = key.currentContext;
      if (target == null) return;
      Scrollable.ensureVisible(
        target,
        alignment: .05,
        duration: AppMotion.of(context, AppMotion.normal),
        curve: Curves.easeOutCubic,
      );
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  @override
  Widget build(BuildContext context) => _LibraryContent(
    scrollController: _scrollController,
    inProgressKey: _inProgressKey,
    offlineKey: _offlineKey,
    savedKey: _savedKey,
    exams: widget.exams,
    localExams: widget.localExams,
    localError: widget.localError,
    onRetryLocal: widget.onRetryLocal,
    onRemoveDownload: widget.onRemoveDownload,
    onExplore: widget.onExplore,
    onPublish: widget.onPublish,
    saved: widget.saved,
    onOpen: widget.onOpen,
    onSignIn: widget.onSignIn,
    onSave: widget.onSave,
    pendingAttempts: widget.pendingAttempts,
    startedExams: widget.startedExams,
    onContinue: widget.onContinue,
    completedAttempts: widget.completedAttempts,
    onPending: widget.onPending,
    onResult: widget.onResult,
    signedIn: widget.signedIn,
  );
}

class _LibraryContent extends StatelessWidget {
  const _LibraryContent({
    required this.scrollController,
    required this.inProgressKey,
    required this.offlineKey,
    required this.savedKey,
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
    required this.signedIn,
  });

  final ScrollController scrollController;
  final GlobalKey inProgressKey;
  final GlobalKey offlineKey;
  final GlobalKey savedKey;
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
  final bool signedIn;

  @override
  Widget build(BuildContext context) {
    final savedExams = exams.where((exam) => saved.contains(exam.id)).toList();
    final downloadedExams = localExams
        .where((item) => item.downloaded)
        .toList(growable: false);
    return PageScroll(
      controller: scrollController,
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
            'Provas salvas, downloads e histórico de estudo.',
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
                            'Provas privadas',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Seus rascunhos são privados. Você escolhe se quer compartilhar uma prova.',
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
                        'Entre para sincronizar suas provas e respostas entre dispositivos.',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    TextButton(
                      onPressed: onSignIn,
                      child: const Text('Entrar'),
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
            SectionTitle('Em andamento', key: inProgressKey),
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
          const SizedBox(height: 28),
          SectionTitle('Disponíveis sem internet', key: offlineKey),
          if (downloadedExams.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Nenhuma prova baixada ainda. Abra uma prova e escolha "Baixar para estudar sem internet".',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            )
          else ...[
            ...downloadedExams.map(
              (item) => ListTile(
                leading: const Icon(Icons.download_done_rounded),
                title: Text(item.title),
                subtitle: Text('${item.questions.length} questões'),
                onTap: () => onOpen(item.exam),
                trailing: Wrap(
                  spacing: 0,
                  children: [
                    IconButton(
                      tooltip: 'Começar sem internet',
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
          ],
          const SizedBox(height: 16),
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
                      : 'Aguardando correção',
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
                subtitle: Text(result.exam.isLocal ? 'Privada' : 'Atualizada'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => onResult(result),
              ),
            ),
            const SizedBox(height: 20),
          ],
          SectionTitle('Provas salvas', key: savedKey),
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
