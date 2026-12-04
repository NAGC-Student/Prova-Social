import 'package:flutter/material.dart';

import '../../core/backend/attempt_draft_store.dart';
import '../../core/backend/attempt_sync_service.dart';
import '../../core/backend/focus_timer_settings.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/models/exam.dart';
import 'focus_timer_editor.dart';
import 'quiz_page.dart';

/// Configuração pré-prova (AGENTS.md §8): permite escolher o tempo do Modo Foco
/// antes de iniciar a tentativa. A escolha é salva no aparelho e vale para todas
/// as provas; o Focus Mode continua podendo ajustá-la depois.
class FocusSetupPage extends StatefulWidget {
  const FocusSetupPage({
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
  State<FocusSetupPage> createState() => _FocusSetupPageState();
}

class _FocusSetupPageState extends State<FocusSetupPage> {
  FocusTimerSettings settings = const FocusTimerSettings();
  bool loading = true;
  bool starting = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final loaded = await FocusTimerSettings.load();
    if (!mounted) return;
    setState(() {
      settings = loaded;
      loading = false;
    });
  }

  Future<void> _start({required bool withoutTimer}) async {
    if (starting) return;
    setState(() => starting = true);
    final chosen = withoutTimer
        ? settings.copyWith(limit: FocusTimeLimit.none)
        : settings;
    try {
      await chosen.save();
    } catch (_) {
      if (!mounted) return;
      setState(() => starting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Não foi possível guardar essa configuração. Tente novamente.',
          ),
        ),
      );
      return;
    }
    if (!mounted) return;
    await Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        builder: (_) => QuizPage(
          exam: widget.exam,
          draftStore: widget.draftStore,
          syncService: widget.syncService,
          onSignIn: widget.onSignIn,
          initialQuestionId: widget.initialQuestionId,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Tempo da prova')),
    body: loading
        ? const Center(child: CircularProgressIndicator())
        : ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.md,
              AppSpacing.lg,
              AppSpacing.xl,
            ),
            children: [
              FocusTimerFields(
                settings: settings,
                onChanged: (value) => setState(() => settings = value),
              ),
              const SizedBox(height: AppSpacing.xl),
              FilledButton.icon(
                onPressed: starting ? null : () => _start(withoutTimer: false),
                icon: const Icon(Icons.play_arrow_rounded),
                label: Text(starting ? 'Abrindo…' : 'Começar prova'),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextButton(
                onPressed: starting ? null : () => _start(withoutTimer: true),
                child: const Text('Começar sem cronômetro'),
              ),
            ],
          ),
  );
}
