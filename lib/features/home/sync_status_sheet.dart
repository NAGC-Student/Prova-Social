import 'package:flutter/material.dart';

import '../../core/backend/attempt_sync_service.dart';
import '../../core/theme/app_theme.dart';
import '../../domain/models/exam.dart';

class SyncStatusSnapshot {
  const SyncStatusSnapshot({
    required this.pending,
    required this.started,
    required this.completed,
  });

  final List<PendingAttempt> pending;
  final List<Exam> started;
  final Map<String, ExamResult> completed;

  bool get isEmpty => pending.isEmpty && started.isEmpty && completed.isEmpty;
}

Future<void> showSyncStatusSheet({
  required BuildContext context,
  required SyncStatusSnapshot snapshot,
  required AttemptSyncService attemptSync,
  required Future<void> Function() onChanged,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => _SyncStatusSheet(
    initial: snapshot,
    attemptSync: attemptSync,
    onChanged: onChanged,
  ),
);

class _SyncStatusSheet extends StatefulWidget {
  const _SyncStatusSheet({
    required this.initial,
    required this.attemptSync,
    required this.onChanged,
  });

  final SyncStatusSnapshot initial;
  final AttemptSyncService attemptSync;
  final Future<void> Function() onChanged;

  @override
  State<_SyncStatusSheet> createState() => _SyncStatusSheetState();
}

class _SyncStatusSheetState extends State<_SyncStatusSheet> {
  late SyncStatusSnapshot _snapshot = widget.initial;
  var _syncing = false;

  Future<void> _syncNow() async {
    if (_syncing) return;
    setState(() => _syncing = true);
    try {
      await widget.attemptSync.syncDue();
      final pending = await widget.attemptSync.store.pending();
      final started = await widget.attemptSync.store.startedExams();
      final completed = await widget.attemptSync.store.completed();
      if (!mounted) return;
      setState(
        () => _snapshot = SyncStatusSnapshot(
          pending: pending,
          started: started,
          completed: completed,
        ),
      );
      await widget.onChanged();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Não foi possível atualizar seus dados agora. Tente novamente.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.lg,
        0,
        AppSpacing.lg,
        AppSpacing.lg + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Seu progresso',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Veja o que está em andamento e o que ainda precisa ser enviado.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: AppSpacing.lg),
          if (_snapshot.isEmpty)
            Text('Tudo em dia.', style: Theme.of(context).textTheme.bodyLarge)
          else ...[
            _SyncCount(
              label: 'Respostas aguardando correção',
              value: _snapshot.pending.length,
            ),
            _SyncCount(
              label: 'Provas em andamento',
              value: _snapshot.started.length,
            ),
            _SyncCount(
              label: 'Provas concluídas',
              value: _snapshot.completed.length,
            ),
          ],
          const SizedBox(height: AppSpacing.lg),
          FilledButton.icon(
            onPressed: _syncing ? null : _syncNow,
            icon: _syncing
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.sync_rounded),
            label: Text(_syncing ? 'Atualizando…' : 'Atualizar agora'),
          ),
        ],
      ),
    ),
  );
}

class _SyncCount extends StatelessWidget {
  const _SyncCount({required this.label, required this.value});

  final String label;
  final int value;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(label),
    trailing: Text(
      '$value',
      style: Theme.of(context).textTheme.titleMedium
          ?.copyWith(color: Theme.of(context).colorScheme.primary),
    ),
  );
}
