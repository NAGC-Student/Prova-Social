import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/source_badge.dart';
import '../../core/backend/attempt_draft_store.dart';
import '../../core/backend/attempt_sync_service.dart';
import '../../core/review/wrong_question_practice_service.dart';
import '../../domain/models/exam.dart';
import 'review_page.dart';
import '../quiz/quiz_page.dart';

class PendingResultPage extends StatefulWidget {
  const PendingResultPage({
    required this.clientAttemptId,
    required this.syncService,
    this.onSignIn,
    super.key,
  });
  final String clientAttemptId;
  final AttemptSyncService syncService;
  final Future<void> Function()? onSignIn;

  @override
  State<PendingResultPage> createState() => _PendingResultPageState();
}

class _PendingResultPageState extends State<PendingResultPage>
    with WidgetsBindingObserver {
  PendingAttempt? attempt;
  Timer? retryTimer;
  bool syncing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_sync());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_sync());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    retryTimer?.cancel();
    super.dispose();
  }

  Future<void> _sync({
    bool ignoreSchedule = false,
    bool retryAttention = false,
  }) async {
    if (!mounted || syncing) return;
    setState(() => syncing = true);
    try {
      final outcome = await widget.syncService.sync(
        widget.clientAttemptId,
        ignoreSchedule: ignoreSchedule,
        retryAttention: retryAttention,
      );
      if (!mounted) return;
      if (outcome.result != null) {
        await Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(
            builder: (_) => ResultPage(result: outcome.result!),
          ),
        );
        return;
      }
      setState(() => attempt = outcome.attempt);
      _schedule(outcome.attempt.nextAttemptAt);
    } catch (_) {
      if (mounted) {
        final stored = await widget.syncService.store.find(
          widget.clientAttemptId,
        );
        if (mounted) setState(() => attempt = stored);
      }
    } finally {
      if (mounted) setState(() => syncing = false);
    }
  }

  Future<void> _signInAndSync() async {
    final signIn = widget.onSignIn;
    if (signIn == null) return;
    await signIn();
    if (mounted) await _sync(ignoreSchedule: true);
  }

  void _schedule(DateTime? when) {
    retryTimer?.cancel();
    if (when == null) return;
    final delay = when.difference(DateTime.now());
    retryTimer = Timer(delay.isNegative ? Duration.zero : delay, _sync);
  }

  @override
  Widget build(BuildContext context) {
    final state = syncing ? AttemptSyncState.sending : attempt?.state;
    final (title, message, icon) = switch (state) {
      AttemptSyncState.sending => (
        'Enviando entrega',
        'Aguarde enquanto enviamos suas respostas para correção.',
        Icons.sync_rounded,
      ),
      AttemptSyncState.requiresAttention => (
        'Entrega requer atenção',
        attempt?.lastError ?? 'O servidor recusou esta entrega.',
        Icons.error_outline_rounded,
      ),
      AttemptSyncState.waitingAuthentication => (
        'Entre para sincronizar',
        attempt?.lastError ?? 'Sua entrega está salva neste aparelho. Entre para receber a correção.',
        Icons.lock_outline_rounded,
      ),
      AttemptSyncState.synced => (
        'Entrega sincronizada',
        'A correção está disponível.',
        Icons.check_circle_outline_rounded,
      ),
      _ => (
        'Entrega salva no aparelho — aguardando correção',
        state == AttemptSyncState.waitingConnection
            ? 'Aguardando conexão. Tentaremos novamente no horário programado.'
            : 'A entrega está segura no aparelho e será enviada em seguida.',
        Icons.cloud_off_rounded,
      ),
    };
    return Scaffold(
      appBar: AppBar(title: const Text('Entrega da prova')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Semantics(
              liveRegion: true,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    icon,
                    size: 56,
                    color: state == AttemptSyncState.requiresAttention
                        ? EmeraldColors.error
                        : EmeraldColors.primary,
                  ),
                  const SizedBox(height: 20),
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 10),
                  Text(message, textAlign: TextAlign.center),
                  if (!syncing) ...[
                    const SizedBox(height: 20),
                    if (state == AttemptSyncState.waitingAuthentication &&
                        widget.onSignIn != null)
                      FilledButton.icon(
                        onPressed: _signInAndSync,
                        icon: const Icon(Icons.login_rounded),
                        label: const Text('Entrar e sincronizar'),
                      )
                    else
                      FilledButton.icon(
                        onPressed: () =>
                            _sync(ignoreSchedule: true, retryAttention: true),
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text('Tentar agora'),
                      ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ResultPage extends StatelessWidget {
  const ResultPage({
    required this.result,
    this.syncService,
    this.draftStore,
    super.key,
  });
  final ExamResult result;
  final AttemptSyncService? syncService;
  final AttemptDraftStore? draftStore;

  @override
  Widget build(BuildContext context) {
    final wrongQuestionsExam = result.wrongQuestionsExam;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Resultado')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 36),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 820),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Main score card
                  _ScoreCard(
                    scorePercent: result.scorePercent,
                    correct: result.correct,
                    correctableCount: result.correctableCount,
                    examTitle: result.exam.title,
                  ),
                  const SizedBox(height: 18),
                  // Key metrics row
                  Row(
                    children: [
                      Expanded(
                        child: _MetricCard(
                          value: _time(result.durationSeconds),
                          label: 'Tempo total',
                          icon: Icons.timer_outlined,
                          color: scheme.primary,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _MetricCard(
                          value: '${result.correct}',
                          label: 'Corretas',
                          icon: Icons.check_circle_outline_rounded,
                          color: EmeraldColors.primary,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _MetricCard(
                          value:
                              '${result.exam.questions.length - result.correct}',
                          label: 'Revisar',
                          icon: Icons.fact_check_outlined,
                          color: scheme.secondary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  // Actions row
                  Row(
                    children: [
                      if (wrongQuestionsExam != null) ...[
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => QuizPage(
                                  exam: wrongQuestionsExam,
                                  syncService: syncService,
                                  draftStore: draftStore,
                                ),
                              ),
                            ),
                            icon: const Icon(Icons.replay_rounded),
                            label: Text(
                              wrongQuestionsExam.questions.length == 1
                                  ? 'Refazer 1 questão errada'
                                  : 'Refazer ${wrongQuestionsExam.questions.length} questões erradas',
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => ReviewPage(result: result),
                            ),
                          ),
                          icon: const Icon(Icons.fact_check_outlined),
                          label: const Text('Abrir revisão das questões'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  // Counters
                  _CountersRow(
                    wrong: result.wrongQuestionIndices.length,
                    unanswered: result.unanswered,
                    marked: result.markedForReview.length,
                  ),
                  const SizedBox(height: 18),
                  // Exam info
                  _ExamInfoCard(exam: result.exam),
                  // Performance by topic
                  if (result.byTopic.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    _SectionTitle('Desempenho por assunto'),
                    const SizedBox(height: 10),
                    for (final topic in result.byTopic.entries)
                      _TopicPerformanceCard(
                        topic: topic.key,
                        correct: topic.value.correct,
                        total: topic.value.total,
                      ),
                  ],
                  // History practice button
                  const SizedBox(height: 18),
                  _HistoryWrongPracticeButton(
                    result: result,
                    syncService: syncService,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  static String _time(int value) =>
      '${(value ~/ 60).toString().padLeft(2, '0')}:${(value % 60).toString().padLeft(2, '0')}';
}

class _HistoryWrongPracticeButton extends StatefulWidget {
  const _HistoryWrongPracticeButton({required this.result, this.syncService});

  final ExamResult result;
  final AttemptSyncService? syncService;

  @override
  State<_HistoryWrongPracticeButton> createState() =>
      _HistoryWrongPracticeButtonState();
}

class _HistoryWrongPracticeButtonState
    extends State<_HistoryWrongPracticeButton> {
  final _service = const WrongQuestionPracticeService();
  late Future<Map<String, ExamResult>> _history;
  String? _topic;
  String? _examId;
  int? _days;
  int _questionLimit = 10;

  @override
  void initState() {
    super.initState();
    _history = _loadHistory();
  }

  Future<Map<String, ExamResult>> _loadHistory() async {
    final history = await (widget.syncService ?? AttemptSyncService()).store
        .completed();
    final allCandidates = _service.generate(
      history: history.values,
      currentResult: widget.result,
      request: const WrongQuestionPracticeRequest(questionLimit: 100),
    );
    if (allCandidates.availableCount > 0) {
      _questionLimit = allCandidates.availableCount.clamp(1, 10);
    }
    return history;
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, ExamResult>>(
    future: _history,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Não foi possível ler o histórico de erros salvo neste aparelho.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            TextButton(
              onPressed: () => setState(() => _history = _loadHistory()),
              child: const Text('Tentar carregar novamente'),
            ),
          ],
        );
      }
      if (!snapshot.hasData) {
        return const Text('Lendo histórico de erros salvo neste aparelho...');
      }

      final outcome = _service.generate(
        history: snapshot.data!.values,
        currentResult: widget.result,
        request: WrongQuestionPracticeRequest(
          questionLimit: _questionLimit,
          topic: _topic,
          examId: _examId,
          since: _days == null
              ? null
              : DateTime.now().subtract(Duration(days: _days!)),
        ),
      );
      if (outcome.availableCount == 0) {
        return EmptyState(
          icon: Icons.filter_list_off_rounded,
          title: 'Nenhuma questão para revisar',
          message: (_topic != null || _examId != null || _days != null)
              ? 'Ainda não há questões respondidas incorretamente que atendam a esses filtros.'
              : 'Ainda não há questões respondidas incorretamente no histórico.',
          secondaryActionLabel: 'Ajustar filtros',
          onSecondaryAction: () => _editFilters(history: snapshot.data!.values),
        );
      }

      final insufficient = !outcome.isSufficient;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FilledButton.tonalIcon(
            onPressed: insufficient
                ? null
                : () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => QuizPage(exam: outcome.exam!),
                    ),
                  ),
            icon: const Icon(Icons.history_rounded),
            label: Text(
              'Refazer ${outcome.selectedCount} questão(ões) dos erros',
            ),
          ),
          if (insufficient) ...[
            const SizedBox(height: 4),
            Text(
              'Há ${outcome.availableCount} questão(ões), mas o filtro pede ${outcome.requestedCount}. Ajuste os filtros ou a quantidade.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () => _editFilters(history: snapshot.data!.values),
              icon: const Icon(Icons.tune_rounded),
              label: const Text('Filtros e quantidade'),
            ),
          ),
        ],
      );
    },
  );

  Future<void> _editFilters({required Iterable<ExamResult> history}) async {
    final results = {
      for (final result in [...history, widget.result]) result.exam.id: result,
    }.values.toList(growable: false);
    final topics =
        results
            .expand(
              (result) => result.exam.questions.map((question) {
                final topic = question.topic.trim();
                return topic.isEmpty ? 'Geral' : topic;
              }),
            )
            .toSet()
            .toList()
          ..sort();
    final exams = {
      for (final result in results) result.exam.id: result.exam.title,
    };
    final countController = TextEditingController(
      text: _questionLimit.toString(),
    );
    var topic = _topic;
    var examId = _examId;
    var days = _days;
    final selected = await showDialog<_WrongPracticeFilter>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Filtrar questões para revisar'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String?>(
                  initialValue: topic,
                  decoration: const InputDecoration(labelText: 'Assunto'),
                  hint: const Text('Todos os assuntos'),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('Todos os assuntos'),
                    ),
                    ...topics.map(
                      (value) => DropdownMenuItem<String?>(
                        value: value,
                        child: Text(value),
                      ),
                    ),
                  ],
                  onChanged: (value) => setDialogState(() => topic = value),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String?>(
                  initialValue: examId,
                  decoration: const InputDecoration(
                    labelText: 'Prova original',
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('Todas as provas'),
                    ),
                    ...exams.entries.map(
                      (entry) => DropdownMenuItem<String?>(
                        value: entry.key,
                        child: Text(
                          entry.value,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                  onChanged: (value) => setDialogState(() => examId = value),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<int?>(
                  initialValue: days,
                  decoration: const InputDecoration(labelText: 'Período'),
                  items: const [
                    DropdownMenuItem<int?>(
                      value: null,
                      child: Text('Todo o histórico'),
                    ),
                    DropdownMenuItem<int?>(
                      value: 7,
                      child: Text('Últimos 7 dias'),
                    ),
                    DropdownMenuItem<int?>(
                      value: 30,
                      child: Text('Últimos 30 dias'),
                    ),
                    DropdownMenuItem<int?>(
                      value: 90,
                      child: Text('Últimos 90 dias'),
                    ),
                  ],
                  onChanged: (value) => setDialogState(() => days = value),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: countController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Quantidade desejada (1–100)',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () {
                final count = int.tryParse(countController.text.trim());
                if (count == null || count < 1 || count > 100) return;
                Navigator.pop(
                  context,
                  _WrongPracticeFilter(
                    topic: topic,
                    examId: examId,
                    days: days,
                    questionLimit: count,
                  ),
                );
              },
              child: const Text('Aplicar'),
            ),
          ],
        ),
      ),
    );
    countController.dispose();
    if (!mounted || selected == null) return;
    setState(() {
      _topic = selected.topic;
      _examId = selected.examId;
      _days = selected.days;
      _questionLimit = selected.questionLimit;
    });
  }
}

class _WrongPracticeFilter {
  const _WrongPracticeFilter({
    required this.questionLimit,
    this.topic,
    this.examId,
    this.days,
  });

  final int questionLimit;
  final String? topic;
  final String? examId;
  final int? days;
}

class _ScoreCard extends StatelessWidget {
  const _ScoreCard({
    required this.scorePercent,
    required this.correct,
    required this.correctableCount,
    required this.examTitle,
  });
  final int scorePercent;
  final int correct;
  final int correctableCount;
  final String examTitle;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              scheme.primaryContainer,
              scheme.primaryContainer.withValues(alpha: 0.8),
            ],
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(26),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: scheme.primary,
                  borderRadius: BorderRadius.circular(9999),
                ),
                child: Text(
                  'PROVA CONCLUÍDA',
                  style: TextStyle(
                    color: scheme.onPrimary,
                    fontSize: AppTypography.caption,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.2,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                examTitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: scheme.onSurfaceVariant,
                  fontSize: AppTypography.small,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                correctableCount == 0 ? '—' : '$scorePercent%',
                style: TextStyle(
                  color: scheme.onPrimaryContainer,
                  fontSize: AppTypography.score,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -3,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                correctableCount == 0
                    ? 'Nenhuma questão pode ser corrigida automaticamente'
                    : '$correct de $correctableCount questões corrigíveis',
                style: TextStyle(
                  color: scheme.onPrimaryContainer.withValues(alpha: 0.9),
                  fontSize: AppTypography.headline,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Confira seu desempenho e revise as questões quando quiser.',
                style: TextStyle(
                  color: scheme.onPrimaryContainer.withValues(alpha: 0.8),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.value,
    required this.label,
    required this.icon,
    required this.color,
  });
  final String value;
  final String label;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Icon(icon, color: color, size: 28),
            const SizedBox(height: 8),
            Text(
              value,
              style: TextStyle(
                fontSize: AppTypography.titleLarge,
                fontWeight: FontWeight.w900,
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: AppTypography.caption,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CountersRow extends StatelessWidget {
  const _CountersRow({
    required this.wrong,
    required this.unanswered,
    required this.marked,
  });
  final int wrong;
  final int unanswered;
  final int marked;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        _CounterChip(
          label: 'Erradas',
          value: wrong,
          icon: Icons.close_rounded,
          color: scheme.error,
        ),
        _CounterChip(
          label: 'Em branco',
          value: unanswered,
          icon: Icons.remove_circle_outline_rounded,
          color: scheme.tertiary,
        ),
        _CounterChip(
          label: 'Marcadas',
          value: marked,
          icon: Icons.flag_outlined,
          color: scheme.secondary,
        ),
      ],
    );
  }
}

class _CounterChip extends StatelessWidget {
  const _CounterChip({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });
  final String label;
  final int value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: AppTypography.caption,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              Text(
                value.toString(),
                style: TextStyle(
                  fontSize: AppTypography.body,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ExamInfoCard extends StatelessWidget {
  const _ExamInfoCard({required this.exam});
  final Exam exam;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SourceBadge(sourceType: exam.sourceType),
            const SizedBox(height: 8),
            Text(
              [
                if (exam.board case final board?) 'Banca: $board',
                if (exam.institution case final institution?)
                  'Instituição: $institution',
                ?exam.instance,
                if (exam.year case final year?) '$year',
                exam.author,
              ].join(' · '),
              style: TextStyle(
                color: scheme.onSurfaceVariant,
                fontSize: AppTypography.small,
              ),
            ),
            if (exam.safeSourceUrl case final sourceUrl?) ...[
              const SizedBox(height: 12),
              TextButton.icon(
                onPressed: () => launchUrl(sourceUrl),
                icon: const Icon(Icons.open_in_new_rounded, size: 18),
                label: const Text('Abrir fonte'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Text(
    text,
    style: Theme.of(context).textTheme.titleMedium
        ?.copyWith(fontWeight: FontWeight.w700),
  );
}

class _TopicPerformanceCard extends StatelessWidget {
  const _TopicPerformanceCard({
    required this.topic,
    required this.correct,
    required this.total,
  });
  final String topic;
  final int correct;
  final int total;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final percent = total == 0 ? 0.0 : correct / total;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Semantics(
          container: true,
          label: '$topic: $correct de $total acertos',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: Text(topic)),
                  const SizedBox(width: 12),
                  Text(
                    '$correct/$total',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurface,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              LinearProgressIndicator(
                value: percent.clamp(0.0, 1.0),
                semanticsLabel: 'Desempenho em $topic',
                semanticsValue: '${(percent * 100).round()}%',
                minHeight: 6,
                borderRadius: BorderRadius.circular(3),
                backgroundColor: scheme.surfaceContainerHighest,
                valueColor: AlwaysStoppedAnimation<Color>(
                  percent >= 0.7
                      ? EmeraldColors.primary
                      : percent >= 0.4
                      ? scheme.tertiary
                      : scheme.error,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${(percent * 100).round()}% de acerto',
                style: TextStyle(
                  fontSize: AppTypography.caption,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
