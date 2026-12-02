import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_theme.dart';
import '../../core/backend/attempt_draft_store.dart';
import '../../core/backend/attempt_submission.dart';
import '../../core/backend/attempt_sync_service.dart';
import '../../core/backend/focus_timer_settings.dart';
import '../../core/content/content_version.dart';
import '../../core/navigation/share_link_service.dart';
import '../../core/widgets/question_media_gallery.dart';
import '../../domain/models/exam.dart';
import '../result/result_page.dart';

class QuizPage extends StatefulWidget {
  const QuizPage({
    required this.exam,
    this.draftStore,
    this.syncService,
    this.onSignIn,
    this.initialQuestionId,
    super.key,
  });
  final Exam exam;
  final AttemptDraftStore? draftStore;
  final AttemptSyncService? syncService;
  final Future<void> Function()? onSignIn;
  final String? initialQuestionId;

  @override
  State<QuizPage> createState() => _QuizPageState();
}

class _QuizPageState extends State<QuizPage> with WidgetsBindingObserver {
  late Exam exam;
  late final AttemptDraftStore draftStore;
  late final AttemptSyncService syncService;
  late String clientAttemptId;
  final answers = <String, int>{};
  final review = <String>{};
  final elapsed = ValueNotifier<int>(0);
  final questionElapsed = ValueNotifier<int>(0);
  FocusTimerSettings timerSettings = const FocusTimerSettings();
  Timer? timer;
  late Future<void> restoration;
  Future<void>? pauseFlush;
  String? examContentHash;
  int current = 0;
  bool restoring = true;
  bool restoreFailed = false;
  bool leaving = false;
  bool canPop = false;
  bool finishing = false;

  String get currentQuestionId => exam.questions[current].id;

  @override
  void initState() {
    super.initState();
    exam = widget.exam;
    draftStore = widget.draftStore ?? AttemptDraftStore();
    syncService = widget.syncService ?? AttemptSyncService();
    clientAttemptId = AttemptSyncService.newClientAttemptId();
    WidgetsBinding.instance.addObserver(this);
    restoration = _restoreDraft();
    unawaited(_loadTimerSettings());
  }

  Future<void> _loadTimerSettings() async {
    final loaded = await FocusTimerSettings.load();
    if (!mounted) return;
    setState(() => timerSettings = loaded);
  }

  Future<void> _restoreDraft() async {
    try {
      // Reopening from the online catalog must not attach saved answer indices
      // to a newer question order. Keep the content of the started attempt.
      for (final cached in await syncService.store.startedExams()) {
        if (cached.id == exam.id) {
          exam = cached;
          break;
        }
      }
      if (!mounted) return;
      if (exam.questions.isEmpty) {
        throw StateError('A prova não possui questões disponíveis.');
      }
      final currentContentHash = ContentVersion.ofQuestions(exam.questions);
      examContentHash = currentContentHash;
      final draft = await draftStore.load(exam.id);
      if (!mounted) return;
      // Rascunhos gravados antes do hash existir continuam válidos. A partir do
      // momento em que há hash, ele precisa bater com o conteúdo atual.
      final contentChanged =
          draft?.examContentHash != null &&
          draft!.examContentHash != currentContentHash;
      // A entrega pode ter sido persistida antes de o app fechar ou de a
      // remoção do rascunho falhar. Nunca reutilize seu ID para novas respostas.
      final deliveredId = draft?.clientAttemptId;
      if (deliveredId != null) {
        final pending = await syncService.store.find(deliveredId);
        final result = (await syncService.store.completed())[deliveredId];
        if (!mounted) return;
        if (pending != null || result != null) {
          finishing = true;
          try {
            await draftStore.clear(exam.id);
          } catch (_) {
            // A entrega permanece acessível mesmo se o rascunho não sair.
          }
          if (!mounted) return;
          await Navigator.of(context).pushReplacement(
            MaterialPageRoute<void>(
              builder: (_) => result != null
                  ? ResultPage(result: result)
                  : PendingResultPage(
                      clientAttemptId: deliveredId,
                      syncService: syncService,
                      onSignIn: widget.onSignIn,
                    ),
            ),
          );
          return;
        }
      }
      await syncService.store.saveStartedExam(exam);
      if (!mounted) return;
      setState(() {
        if ((draft == null || contentChanged) &&
            widget.initialQuestionId != null) {
          final linkedIndex = exam.questions.indexWhere(
            (question) => question.id == widget.initialQuestionId,
          );
          if (linkedIndex >= 0) current = linkedIndex;
        }
        if (draft != null && !contentChanged) {
          answers.addAll(draft.answers);
          review.addAll(draft.review);
          current = draft.current.clamp(0, exam.questions.length - 1).toInt();
          elapsed.value = draft.elapsedSeconds;
          clientAttemptId = draft.clientAttemptId ?? clientAttemptId;
        }
        restoring = false;
        restoreFailed = false;
      });
      if (contentChanged) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'O conteúdo desta prova mudou. Comece uma nova tentativa.',
            ),
          ),
        );
      }
      _startTicker();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        restoring = false;
        restoreFailed = true;
      });
    }
  }

  void _startTicker() {
    timer?.cancel();
    timer = Timer.periodic(const Duration(seconds: 1), (_) {
      elapsed.value++;
      questionElapsed.value++;
    });
  }

  Future<void> _persistDraft() => draftStore.save(
    exam.id,
    AttemptDraft(
      answers: Map.of(answers),
      review: Set.of(review),
      current: current,
      elapsedSeconds: elapsed.value,
      clientAttemptId: clientAttemptId,
      examContentHash:
          examContentHash ?? ContentVersion.ofQuestions(exam.questions),
    ),
  );

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (finishing || canPop) return;
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      pauseFlush = _flushOnPause();
      unawaited(pauseFlush!);
    }
  }

  Future<void> _flushOnPause() async {
    await restoration;
    if (!mounted || finishing || canPop || restoreFailed) return;
    await _persistDraft();
    try {
      await draftStore.flush();
    } catch (_) {
      // O estado continua em memória e o indicador oferece nova tentativa.
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    timer?.cancel();
    elapsed.dispose();
    questionElapsed.dispose();
    unawaited(() async {
      try {
        await pauseFlush;
        await draftStore.flush();
      } catch (_) {
        // Não há interface disponível após dispose; o rascunho fica em memória
        // enquanto esta operação termina.
      } finally {
        if (widget.draftStore == null) draftStore.dispose();
      }
    }());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: canPop,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) unawaited(_confirmExit());
    },
    child: Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Sair da prova',
          onPressed: _confirmExit,
          icon: const Icon(Icons.close_rounded),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'MODO FOCO',
              style: TextStyle(
                color: Theme.of(context).colorScheme.primary,
                fontSize: AppTypography.micro,
                fontWeight: FontWeight.w800,
                letterSpacing: 1,
              ),
            ),
            Text(
              exam.title,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: AppTypography.label,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        actions: [
          if (!exam.isLocal && MediaQuery.sizeOf(context).width >= 400)
            IconButton(
              tooltip: 'Copiar link desta questão',
              onPressed: _copyQuestionLink,
              icon: const Icon(Icons.ios_share_rounded),
            ),
          _ExamTimer(
            elapsed: elapsed,
            questionElapsed: questionElapsed,
            settings: timerSettings,
          ),
          if (MediaQuery.sizeOf(context).width < 400)
            PopupMenuButton<_QuizOverflowAction>(
              tooltip: 'Mais opções da prova',
              onSelected: (action) {
                switch (action) {
                  case _QuizOverflowAction.copyQuestionLink:
                    unawaited(_copyQuestionLink());
                  case _QuizOverflowAction.configureTimer:
                    unawaited(_openTimerSettings());
                }
              },
              itemBuilder: (context) => [
                if (!exam.isLocal)
                  const PopupMenuItem(
                    value: _QuizOverflowAction.copyQuestionLink,
                    child: Text('Copiar link desta questão'),
                  ),
                const PopupMenuItem(
                  value: _QuizOverflowAction.configureTimer,
                  child: Text('Configurar tempo do Modo Foco'),
                ),
              ],
              icon: const Icon(Icons.more_vert_rounded),
              style: IconButton.styleFrom(
                minimumSize: const Size(48, 48),
                tapTargetSize: MaterialTapTargetSize.padded,
              ),
            )
          else
            IconButton(
              tooltip: 'Configurar tempo do Modo Foco',
              onPressed: _openTimerSettings,
              icon: Icon(
                timerSettings.limitSeconds == null
                    ? Icons.schedule_rounded
                    : Icons.timer_rounded,
              ),
            ),
          const SizedBox(width: AppSpacing.sm),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(4),
          child: LinearProgressIndicator(
            value: exam.questions.isEmpty
                ? 0
                : (current + 1) / exam.questions.length,
            minHeight: 4,
            backgroundColor: Theme.of(context)
                .colorScheme
                .surfaceContainerHighest,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          if (restoring) {
            return const Center(child: CircularProgressIndicator());
          }
          if (restoreFailed) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Não foi possível restaurar a tentativa. Suas respostas '
                      'salvas serão preservadas enquanto você tenta novamente.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () {
                        setState(() => restoring = true);
                        restoration = _restoreDraft();
                      },
                      child: const Text('Tentar novamente'),
                    ),
                  ],
                ),
              ),
            );
          }
          final desktop = constraints.maxWidth >= 980;
          return Column(
            children: [
              ValueListenableBuilder<DraftSaveStatus>(
                valueListenable: draftStore.status,
                builder: (context, status, _) {
                  final (label, icon) = switch (status) {
                    DraftSaveStatus.saving => (
                      'Salvando no aparelho',
                      Icons.sync_rounded,
                    ),
                    DraftSaveStatus.saved => (
                      'Salvo no aparelho',
                      Icons.check_circle_outline_rounded,
                    ),
                    DraftSaveStatus.failed => (
                      'Falha ao salvar',
                      Icons.error_outline_rounded,
                    ),
                  };
                  return Semantics(
                    liveRegion: true,
                    label: label,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 4,
                      ),
                      child: Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 6,
                        children: [
                          Icon(icon, size: 16),
                          Text(label),
                          if (status == DraftSaveStatus.failed)
                            TextButton(
                              onPressed: () => unawaited(_retrySave()),
                              child: const Text('Tentar novamente'),
                            ),
                        ],
                      ),
                    ),
                  );
                },
              ),
              Expanded(
                child: Row(
                  children: [
                    if (desktop)
                      SizedBox(
                        width: 280,
                        child: _QuestionNavigator(
                          total: exam.questions.length,
                          current: current,
                          answers: answers,
                          review: review,
                          onSelect: _selectQuestion,
                          questions: exam.questions,
                        ),
                      ),
                    Expanded(
                      child: Column(
                        children: [
                          Expanded(
                            child: SingleChildScrollView(
                              padding: EdgeInsets.fromLTRB(
                                desktop ? 40 : 16,
                                20,
                                desktop ? 40 : 16,
                                32,
                              ),
                              child: Center(
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 820,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      _QuestionStatus(
                                        current: current,
                                        total: exam.questions.length,
                                        answered: answers.length,
                                        marked: review.length,
                                      ),
                                      if (!desktop) ...[
                                        const SizedBox(height: AppSpacing.md),
                                        _MobileQuestionStrip(
                                          total: exam.questions.length,
                                          current: current,
                                          answers: answers,
                                          review: review,
                                          onSelect: _selectQuestion,
                                          questions: exam.questions,
                                        ),
                                      ],
                                      const SizedBox(height: AppSpacing.lg),
                                      AnimatedSwitcher(
                                        duration: AppMotion.of(
                                          context,
                                          AppMotion.fast,
                                        ),
                                        child: _QuestionContent(
                                          key: ValueKey(current),
                                          question: exam.questions[current],
                                          selected: answers[currentQuestionId],
                                          onSelected: (answer) {
                                            if (finishing) return;
                                            setState(
                                              () => answers[currentQuestionId] =
                                                  answer,
                                            );
                                            unawaited(_persistDraft());
                                          },
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                          _FocusActions(
                            marked: review.contains(currentQuestionId),
                            onToggleReview: () {
                              if (finishing) return;
                              setState(() {
                                review.contains(currentQuestionId)
                                    ? review.remove(currentQuestionId)
                                    : review.add(currentQuestionId);
                              });
                              unawaited(_persistDraft());
                            },
                            onPrevious: current == 0
                                ? null
                                : () => _selectQuestion(current - 1),
                            onNext: _advanceOrConfirm,
                            last: current == exam.questions.length - 1,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    ),
  );

  Future<void> _copyQuestionLink() async {
    final question = exam.questions[current];
    await Clipboard.setData(
      ClipboardData(
        text: ShareLinkService.question(exam.id, question.id).toString(),
      ),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Link da questão copiado.')));
  }

  Future<void> _retrySave() async {
    try {
      await draftStore.flush();
    } catch (_) {
      // O estado de falha permanece visível para outra tentativa.
    }
  }

  void _selectQuestion(int index) {
    if (finishing) return;
    questionElapsed.value = 0;
    setState(() => current = index);
    unawaited(_persistDraft());
  }

  Future<void> _advanceOrConfirm() async {
    final decision = _decideNavigation(
      answers: answers,
      review: review,
      current: current,
      total: exam.questions.length,
      action: _NavigationAction.next,
    );

    switch (decision) {
      case _NavigationDecision.advance:
        _selectQuestion(current + 1);
        return;
      case _NavigationDecision.openDeliveryReview:
        _openDeliveryReview();
        return;
      case _NavigationDecision.navigate:
        // Não deve acontecer para 'next', mas por segurança
        _selectQuestion(current + 1);
        return;
      case _NavigationDecision.confirmAdvance:
        break;
    }

    if (!mounted) return;
    final action = await showModalBottomSheet<_AdvanceAction>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _AdvanceConfirmSheet(
        isUnanswered: answers[exam.questions[current].id] == null,
        isMarked: review.contains(exam.questions[current].id),
      ),
    );

    if (!mounted) return;
    switch (action) {
      case _AdvanceAction.stay:
      case null:
        break;
      case _AdvanceAction.skip:
        _selectQuestion(current + 1);
    }
  }

  _NavigationDecision _decideNavigation({
    required Map<String, int> answers,
    required Set<String> review,
    required int current,
    required int total,
    required _NavigationAction action,
  }) {
    // previous: sempre livre
    if (action == _NavigationAction.previous) {
      return _NavigationDecision.navigate;
    }

    // directNavigation (navegador numérico): sempre livre
    if (action == _NavigationAction.directNavigation) {
      return _NavigationDecision.navigate;
    }

    // reviewDelivery (ação explícita de revisar entrega): abre _DeliveryReview
    if (action == _NavigationAction.reviewDelivery) {
      return _NavigationDecision.openDeliveryReview;
    }

    // next em última questão: abre _DeliveryReview
    if (action == _NavigationAction.next && current == total - 1) {
      return _NavigationDecision.openDeliveryReview;
    }

    // next em demais questões
    if (action == _NavigationAction.next) {
      final questionId = exam.questions[current].id;
      final isAnswered = answers.containsKey(questionId);
      final isMarked = review.contains(questionId);

      if (!isAnswered || isMarked) {
        return _NavigationDecision.confirmAdvance;
      }
      return _NavigationDecision.advance;
    }

    return _NavigationDecision.navigate;
  }

  Future<void> _confirmExit() async {
    if (leaving || finishing) return;
    leaving = true;
    try {
      final leave = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          icon: const Icon(Icons.pause_circle_outline_rounded),
          title: const Text('Pausar esta prova?'),
          content: const Text(
            'Seu progresso será salvo no aparelho antes de sair.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Continuar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Sair'),
            ),
          ],
        ),
      );
      if (!mounted) return;
      if (leave == true) {
        await restoration;
        if (!mounted) return;
        if (!restoreFailed) {
          await _persistDraft();
          await draftStore.flush();
        }
        if (!mounted) return;
        setState(() => canPop = true);
        await WidgetsBinding.instance.endOfFrame;
        if (!mounted) return;
        Navigator.pop(context);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Não foi possível salvar no aparelho. Tente novamente antes de sair.',
            ),
          ),
        );
      }
    } finally {
      leaving = false;
    }
  }

  Future<void> _openDeliveryReview() async {
    final finish = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _DeliveryReview(
        total: exam.questions.length,
        answers: answers,
        review: review,
        questions: exam.questions,
        onQuestion: (index) {
          Navigator.pop(context, false);
          _selectQuestion(index);
        },
      ),
    );
    if (finish == true) await _finish();
  }

  Future<void> _openTimerSettings() async {
    final updated = await showModalBottomSheet<FocusTimerSettings>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _FocusTimerEditor(settings: timerSettings),
    );
    if (!mounted || updated == null) return;
    setState(() => timerSettings = updated);
  }

  Future<void> _finish() async {
    if (finishing) return;
    setState(() => finishing = true);
    timer?.cancel();
    var deliveryPersisted = false;
    try {
      await _persistDraft();
      await draftStore.flush();
      if (exam.isLocal) {
        final result = ExamResult(
          exam: exam,
          answers: Map.of(answers),
          markedForReview: Set.of(review),
          durationSeconds: elapsed.value,
          finishedAt: DateTime.now(),
        );
        await syncService.store.completeLocal(clientAttemptId, result);
        deliveryPersisted = true;
        try {
          await draftStore.clear(exam.id);
        } catch (_) {
          // O resultado persistido permite recuperar uma entrega interrompida.
        }
        if (!mounted) return;
        await Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(builder: (_) => ResultPage(result: result)),
        );
        return;
      }
      final submission = AttemptSubmission(
        clientAttemptId: clientAttemptId,
        exam: exam,
        answers: Map.of(answers),
        markedForReview: Set.of(review),
        durationSeconds: elapsed.value,
        finishedAt: DateTime.now(),
      );
      await syncService.saveForSync(submission);
      deliveryPersisted = true;
      try {
        await draftStore.clear(exam.id);
      } catch (_) {
        // A entrega já está segura; o rascunho antigo pode ser removido depois.
      }
      final outcome = await syncService.sync(
        clientAttemptId,
        ignoreSchedule: true,
      );
      if (!mounted) return;
      if (outcome.result != null) {
        await Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(
            builder: (_) => ResultPage(result: outcome.result!),
          ),
        );
      } else {
        await Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(
            builder: (_) => PendingResultPage(
              clientAttemptId: clientAttemptId,
              syncService: syncService,
              onSignIn: widget.onSignIn,
            ),
          ),
        );
      }
    } catch (_) {
      if (deliveryPersisted) {
        if (!mounted) return;
        await Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(
            builder: (_) => PendingResultPage(
              clientAttemptId: clientAttemptId,
              syncService: syncService,
              onSignIn: widget.onSignIn,
            ),
          ),
        );
        return;
      }
      try {
        await _persistDraft();
        await draftStore.flush();
      } catch (_) {}
      if (!mounted) return;
      _startTicker();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text(
            'Não foi possível salvar a entrega no aparelho. Suas respostas continuam nesta prova.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => finishing = false);
    }
  }
}

class _ExamTimer extends StatefulWidget {
  const _ExamTimer({
    required this.elapsed,
    required this.questionElapsed,
    required this.settings,
  });
  final ValueListenable<int> elapsed;
  final ValueListenable<int> questionElapsed;
  final FocusTimerSettings settings;

  @override
  State<_ExamTimer> createState() => _ExamTimerState();
}

class _ExamTimerState extends State<_ExamTimer> {
  bool hidden = false;
  bool expiredAnnounced = false;

  /// Segundos restantes do limite ativo; null quando o relógio só conta.
  int? get _remaining {
    final limit = widget.settings.limitSeconds;
    if (limit == null) return null;
    return limit - _spent;
  }

  int get _spent => widget.settings.limit == FocusTimeLimit.perQuestion
      ? widget.questionElapsed.value
      : widget.elapsed.value;

  ValueListenable<int> get _counted =>
      widget.settings.limit == FocusTimeLimit.perQuestion
      ? widget.questionElapsed
      : widget.elapsed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ValueListenableBuilder<int>(
      valueListenable: _counted,
      builder: (context, _, _) {
        final remaining = _remaining;
        final expired = remaining != null && remaining <= 0;
        if (expired && !expiredAnnounced) {
          expiredAnnounced = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'Tempo esgotado. Você pode continuar respondendo.',
                ),
              ),
            );
          });
        } else if (!expired) {
          expiredAnnounced = false;
        }
        final shown = remaining ?? widget.elapsed.value;
        return Semantics(
          // Não usar liveRegion para evitar anúncios contínuos
          label: hidden
              ? 'Revelar cronômetro'
              : (remaining == null
                    ? 'Ocultar cronômetro'
                    : expired
                    ? 'Tempo esgotado'
                    : 'Tempo restante: ${_time(shown)}'),
          child: TextButton.icon(
            onPressed: () => setState(() => hidden = !hidden),
            style: TextButton.styleFrom(
              foregroundColor: expired ? scheme.error : null,
              minimumSize: const Size(48, 48),
            ),
            icon: Icon(
              hidden ? Icons.visibility_off_outlined : Icons.timer_outlined,
              size: 18,
            ),
            label: Text(hidden ? 'Revelar' : _time(shown)),
          ),
        );
      },
    );
  }

  static String _time(int value) {
    final seconds = value < 0 ? 0 : value;
    return '${(seconds ~/ 60).toString().padLeft(2, '0')}:'
        '${(seconds % 60).toString().padLeft(2, '0')}';
  }
}

class _FocusTimerEditor extends StatefulWidget {
  const _FocusTimerEditor({required this.settings});
  final FocusTimerSettings settings;

  @override
  State<_FocusTimerEditor> createState() => _FocusTimerEditorState();
}

class _FocusTimerEditorState extends State<_FocusTimerEditor> {
  late var settings = widget.settings;
  bool saving = false;

  Future<void> _save() async {
    setState(() => saving = true);
    try {
      await settings.save();
      if (!mounted) return;
      Navigator.pop(context, settings);
    } catch (_) {
      if (!mounted) return;
      setState(() => saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Não foi possível salvar o tempo no aparelho.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Tempo do Modo Foco',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'A escolha vale para todas as provas e fica salva no aparelho.',
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          SegmentedButton<FocusTimeLimit>(
            segments: const [
              ButtonSegment(
                value: FocusTimeLimit.none,
                label: Text('Livre'),
                icon: Icon(Icons.schedule_rounded),
              ),
              ButtonSegment(
                value: FocusTimeLimit.total,
                label: Text('Prova'),
                icon: Icon(Icons.hourglass_bottom_rounded),
              ),
              ButtonSegment(
                value: FocusTimeLimit.perQuestion,
                label: Text('Questão'),
                icon: Icon(Icons.timer_rounded),
              ),
            ],
            selected: {settings.limit},
            onSelectionChanged: (selection) => setState(
              () => settings = settings.copyWith(limit: selection.first),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          _TimeStepper(
            label: 'Tempo total da prova',
            value: settings.totalMinutes,
            unit: 'min',
            min: FocusTimerSettings.minTotalMinutes,
            max: FocusTimerSettings.maxTotalMinutes,
            step: FocusTimerSettings.totalMinutesStep,
            enabled: settings.limit == FocusTimeLimit.total,
            onChanged: (minutes) => setState(
              () => settings = settings.copyWith(totalMinutes: minutes),
            ),
          ),
          _TimeStepper(
            label: 'Tempo por questão',
            value: settings.questionSeconds,
            unit: 's',
            min: FocusTimerSettings.minQuestionSeconds,
            max: FocusTimerSettings.maxQuestionSeconds,
            step: FocusTimerSettings.questionSecondsStep,
            enabled: settings.limit == FocusTimeLimit.perQuestion,
            onChanged: (seconds) => setState(
              () => settings = settings.copyWith(questionSeconds: seconds),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          FilledButton.icon(
            onPressed: saving ? null : _save,
            icon: const Icon(Icons.check_rounded),
            label: Text(saving ? 'Salvando' : 'Salvar tempo'),
          ),
          TextButton(
            onPressed: saving ? null : () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
        ],
      ),
    ),
  );
}

class _TimeStepper extends StatelessWidget {
  const _TimeStepper({
    required this.label,
    required this.value,
    required this.unit,
    required this.min,
    required this.max,
    required this.step,
    required this.enabled,
    required this.onChanged,
  });
  final String label;
  final int value;
  final String unit;
  final int min;
  final int max;
  final int step;
  final bool enabled;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: enabled ? 1 : .45,
    child: Row(
      children: [
        Expanded(
          child: Text(label, style: Theme.of(context).textTheme.titleMedium),
        ),
        IconButton(
          tooltip: 'Diminuir $label',
          onPressed: enabled && value > min
              ? () => onChanged((value - step).clamp(min, max))
              : null,
          icon: const Icon(Icons.remove_circle_outline_rounded),
        ),
        SizedBox(
          width: 72,
          child: Semantics(
            liveRegion: true,
            label: '$label: $value $unit',
            child: Text(
              '$value $unit',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
        ),
        IconButton(
          tooltip: 'Aumentar $label',
          onPressed: enabled && value < max
              ? () => onChanged((value + step).clamp(min, max))
              : null,
          icon: const Icon(Icons.add_circle_outline_rounded),
        ),
      ],
    ),
  );
}

class _QuestionStatus extends StatelessWidget {
  const _QuestionStatus({
    required this.current,
    required this.total,
    required this.answered,
    required this.marked,
  });
  final int current;
  final int total;
  final int answered;
  final int marked;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 420;
        final counts = Wrap(
          spacing: 12,
          runSpacing: 4,
          children: [
            Text('$answered respondidas'),
            Text('$marked para revisar'),
          ],
        );
        if (compact) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Questão ${current + 1} de $total',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 4),
              DefaultTextStyle(
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: AppTypography.small,
                ),
                child: counts,
              ),
            ],
          );
        } else {
          return Row(
            children: [
              Expanded(
                child: Text(
                  'Questão ${current + 1} de $total',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              DefaultTextStyle(
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: AppTypography.small,
                ),
                child: counts,
              ),
            ],
          );
        }
      },
    );
  }
}

class _AlternativeTile extends StatefulWidget {
  const _AlternativeTile({
    required this.question,
    required this.optionIndex,
    required this.letter,
    required this.active,
    required this.onTap,
  });
  final Question question;
  final int optionIndex;
  final String letter;
  final bool active;
  final VoidCallback onTap;

  @override
  State<_AlternativeTile> createState() => _AlternativeTileState();
}

class _AlternativeTileState extends State<_AlternativeTile>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 120),
      vsync: this,
    );
    _scaleAnimation = Tween<double>(
      begin: 1.0,
      end: 0.97,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOut));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _handleTap() {
    _controller.forward().then((_) => _controller.reverse());
    widget.onTap();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final active = widget.active;
    final disableAnimations =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final animationDuration = disableAnimations
        ? Duration.zero
        : AppMotion.of(context, AppMotion.fast);

    final letterWidget = AnimatedContainer(
      duration: animationDuration,
      width: 36,
      height: 36,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: active ? scheme.primary : scheme.surfaceContainerHighest,
        shape: BoxShape.circle,
      ),
      child: Text(
        widget.letter,
        style: TextStyle(
          color: active ? scheme.onPrimary : scheme.onSurface,
          fontWeight: FontWeight.w800,
        ),
      ),
    );

    final contentWidget = QuestionOptionContent(
      question: widget.question,
      optionIndex: widget.optionIndex,
    );

    final checkWidget = active
        ? Icon(Icons.check_circle_rounded, color: scheme.primary)
        : const SizedBox.shrink();

    final innerWidget = AnimatedContainer(
      duration: animationDuration,
      constraints: const BoxConstraints(minHeight: 60),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: active ? _quizSelectedSurface(context) : Colors.transparent,
        border: Border.all(
          color: active ? scheme.primary : scheme.outline,
          width: active ? 2 : 1,
        ),
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Row(
        children: [
          letterWidget,
          const SizedBox(width: AppSpacing.md),
          Expanded(child: contentWidget),
          checkWidget,
        ],
      ),
    );

    final semanticsLabel =
        widget.question.media.any(
          (item) => item.altText.trim() == 'Alternativa ${widget.letter}',
        )
        ? 'Alternativa ${widget.letter}, imagem'
        : 'Alternativa ${widget.letter}, ${widget.question.options[widget.optionIndex]}';

    // Use InkWell with custom border for ripple, innerWidget as child
    // The ripple will be painted on the Material ancestor (provided by Scaffold/Page)
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Semantics(
        button: true,
        selected: active,
        label: semanticsLabel,
        child: AnimatedBuilder(
          animation: _scaleAnimation,
          builder: (context, child) {
            final scale = disableAnimations ? 1.0 : _scaleAnimation.value;
            return Transform.scale(scale: scale, child: child);
          },
          child: InkWell(
            onTap: _handleTap,
            borderRadius: BorderRadius.circular(AppRadius.md),
            splashColor: scheme.primary.withValues(alpha: 0.12),
            highlightColor: scheme.primary.withValues(alpha: 0.08),
            child: innerWidget,
          ),
        ),
      ),
    );
  }
}

class _QuestionContent extends StatelessWidget {
  const _QuestionContent({
    required this.question,
    required this.selected,
    required this.onSelected,
    super.key,
  });
  final Question question;
  final int? selected;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        question.topic.toUpperCase(),
        style: TextStyle(
          color: Theme.of(context).colorScheme.primary,
          fontSize: AppTypography.caption,
          fontWeight: FontWeight.w800,
          letterSpacing: .7,
        ),
      ),
      const SizedBox(height: AppSpacing.md),
      SelectableText(
        question.statement,
        style: Theme.of(context).textTheme.titleLarge
            ?.copyWith(fontSize: AppTypography.titleLarge, height: 1.5),
      ),
      if (question.media.isNotEmpty) ...[
        const SizedBox(height: AppSpacing.md),
        QuestionMediaGallery(media: question.media),
      ],
      if (question.isDiscursive) ...[
        const SizedBox(height: AppSpacing.md),
        Text(
          'Questão discursiva. A resposta textual não pode ser registrada nesta versão.',
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      ],
      const SizedBox(height: AppSpacing.xl),
      ...List.generate(question.options.length, (index) {
        final active = selected == index;
        final letter = String.fromCharCode(65 + index);
        return _AlternativeTile(
          question: question,
          optionIndex: index,
          letter: letter,
          active: active,
          onTap: () => onSelected(index),
        );
      }),
    ],
  );
}

enum _QuizOverflowAction { copyQuestionLink, configureTimer }

enum _AdvanceAction { stay, skip }

enum _NavigationAction { next, previous, directNavigation, reviewDelivery }

enum _NavigationDecision {
  advance,
  confirmAdvance,
  navigate,
  openDeliveryReview,
}

class _AdvanceConfirmSheet extends StatelessWidget {
  const _AdvanceConfirmSheet({
    required this.isUnanswered,
    required this.isMarked,
  });
  final bool isUnanswered;
  final bool isMarked;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              isUnanswered && isMarked
                  ? 'Questão sem resposta e marcada para revisão'
                  : isUnanswered
                  ? 'Questão sem resposta'
                  : 'Questão marcada para revisão',
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(
              'O que deseja fazer?',
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () =>
                        Navigator.pop(context, _AdvanceAction.stay),
                    icon: const Icon(Icons.arrow_back_rounded),
                    label: const Text('Continuar respondendo'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () =>
                        Navigator.pop(context, _AdvanceAction.skip),
                    icon: const Icon(Icons.skip_next_rounded),
                    label: const Text('Pular mesmo assim'),
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _FocusActions extends StatelessWidget {
  const _FocusActions({
    required this.marked,
    required this.last,
    required this.onToggleReview,
    required this.onPrevious,
    required this.onNext,
  });
  final bool marked;
  final bool last;
  final VoidCallback onToggleReview;
  final VoidCallback? onPrevious;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.surface,
    elevation: 3,
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final toggle = IconButton(
                  tooltip: marked
                      ? 'Remover da revisão'
                      : 'Marcar para revisão',
                  onPressed: onToggleReview,
                  icon: Icon(
                    marked
                        ? Icons.bookmark_rounded
                        : Icons.bookmark_border_rounded,
                  ),
                  color: marked ? EmeraldColors.warning : null,
                );
                final previous = OutlinedButton(
                  onPressed: onPrevious,
                  child: const Text('Anterior'),
                );
                final next = FilledButton.icon(
                  onPressed: onNext,
                  icon: Icon(
                    last
                        ? Icons.fact_check_outlined
                        : Icons.arrow_forward_rounded,
                  ),
                  label: Text(last ? 'Revisar entrega' : 'Próxima'),
                );
                if (constraints.maxWidth < 420) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          toggle,
                          const SizedBox(width: AppSpacing.sm),
                          Expanded(child: previous),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      next,
                    ],
                  );
                }
                return Row(
                  children: [
                    toggle,
                    const Spacer(),
                    previous,
                    const SizedBox(width: AppSpacing.sm),
                    next,
                  ],
                );
              },
            ),
          ),
        ),
      ),
    ),
  );
}

class _QuestionNavigator extends StatelessWidget {
  const _QuestionNavigator({
    required this.total,
    required this.current,
    required this.answers,
    required this.review,
    required this.onSelect,
    required this.questions,
  });
  final int total;
  final int current;
  final Map<String, int> answers;
  final Set<String> review;
  final ValueChanged<int> onSelect;
  final List<Question> questions;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerLowest,
      border: Border(
        right: BorderSide(color: Theme.of(context).colorScheme.outline),
      ),
    ),
    child: ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        Text('Questões', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: AppSpacing.sm),
        Text(
          'Selecione um número para navegar.',
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontSize: AppTypography.small,
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: total,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 5,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
          ),
          itemBuilder: (_, index) {
            final questionId = questions[index].id;
            return _NumberButton(
              index: index,
              current: current == index,
              answered: answers.containsKey(questionId),
              marked: review.contains(questionId),
              onTap: () => onSelect(index),
            );
          },
        ),
        const SizedBox(height: AppSpacing.lg),
        const _Legend(),
      ],
    ),
  );
}

class _MobileQuestionStrip extends StatelessWidget {
  const _MobileQuestionStrip({
    required this.total,
    required this.current,
    required this.answers,
    required this.review,
    required this.onSelect,
    required this.questions,
  });
  final int total;
  final int current;
  final Map<String, int> answers;
  final Set<String> review;
  final ValueChanged<int> onSelect;
  final List<Question> questions;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 48,
    child: ListView.separated(
      scrollDirection: Axis.horizontal,
      itemCount: total,
      separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.sm),
      itemBuilder: (_, index) {
        final questionId = questions[index].id;
        return SizedBox(
          width: 48,
          child: _NumberButton(
            index: index,
            current: current == index,
            answered: answers.containsKey(questionId),
            marked: review.contains(questionId),
            onTap: () => onSelect(index),
          ),
        );
      },
    ),
  );
}

class _NumberButton extends StatelessWidget {
  const _NumberButton({
    required this.index,
    required this.current,
    required this.answered,
    required this.marked,
    required this.onTap,
  });
  final int index;
  final bool current;
  final bool answered;
  final bool marked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    label:
        'Questão ${index + 1}${answered ? ', respondida' : ', não respondida'}${marked ? ', marcada para revisão' : ''}',
    selected: current,
    button: true,
    child: ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        child: AnimatedContainer(
          duration: AppMotion.of(context, AppMotion.fast),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: current
                ? Theme.of(context).colorScheme.primary
                : answered
                ? _quizSelectedSurface(context)
                : Theme.of(context).colorScheme.surface,
            border: Border.all(
              color: marked
                  ? EmeraldColors.warning
                  : current
                  ? Theme.of(context).colorScheme.primary
                  : Theme.of(context).colorScheme.outline,
              width: marked ? 2 : 1,
            ),
            borderRadius: BorderRadius.circular(AppRadius.sm),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Text(
                '${index + 1}',
                style: TextStyle(
                  color: current
                      ? Theme.of(context).colorScheme.onPrimary
                      : null,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (answered && !current)
                Positioned(
                  right: 3,
                  bottom: 3,
                  child: Icon(
                    Icons.check_rounded,
                    size: 10,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

Color _quizSelectedSurface(BuildContext context) {
  return Theme.of(context).colorScheme.primary.withValues(alpha: .16);
}

class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) => const Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _LegendItem(Icons.check_circle_outline_rounded, 'Respondida'),
      _LegendItem(Icons.radio_button_unchecked_rounded, 'Não respondida'),
      _LegendItem(Icons.bookmark_outline_rounded, 'Revisar'),
    ],
  );
}

class _LegendItem extends StatelessWidget {
  const _LegendItem(this.icon, this.label);
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
    child: Row(
      children: [
        Icon(
          icon,
          size: 16,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        const SizedBox(width: AppSpacing.sm),
        Text(
          label,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    ),
  );
}

class _DeliveryReview extends StatelessWidget {
  const _DeliveryReview({
    required this.total,
    required this.answers,
    required this.review,
    required this.onQuestion,
    required this.questions,
  });
  final int total;
  final Map<String, int> answers;
  final Set<String> review;
  final ValueChanged<int> onQuestion;
  final List<Question> questions;

  @override
  Widget build(BuildContext context) {
    final blank = List.generate(
      total,
      (index) => index,
    ).where((index) => !answers.containsKey(questions[index].id)).toList();
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Revisar antes de entregar',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: AppSpacing.sm),
            Text('${answers.length} de $total respondidas'),
            const SizedBox(height: AppSpacing.lg),
            if (blank.isNotEmpty) ...[
              const Text(
                'Não respondidas',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: blank
                    .map(
                      (index) => ActionChip(
                        label: Text('${index + 1}'),
                        onPressed: () => onQuestion(index),
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: AppSpacing.lg),
            ],
            if (review.isNotEmpty) ...[
              const Text(
                'Marcadas para revisão',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.sm,
                children: review.map((questionId) {
                  final index = questions.indexWhere((q) => q.id == questionId);
                  if (index < 0) return const SizedBox.shrink();
                  return ActionChip(
                    avatar: const Icon(
                      Icons.bookmark_outline_rounded,
                      size: 16,
                    ),
                    label: Text('${index + 1}'),
                    onPressed: () => onQuestion(index),
                  );
                }).toList(),
              ),
              const SizedBox(height: AppSpacing.lg),
            ],
            FilledButton.icon(
              onPressed: () => Navigator.pop(context, true),
              icon: const Icon(Icons.send_rounded),
              label: Text(
                blank.isEmpty
                    ? 'Entregar prova'
                    : 'Entregar mesmo com questões em branco',
              ),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Continuar revisando'),
            ),
          ],
        ),
      ),
    );
  }
}
