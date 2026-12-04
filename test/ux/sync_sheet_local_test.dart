import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:prova_social/core/backend/attempt_submission.dart';
import 'package:prova_social/core/backend/attempt_sync_service.dart';
import 'package:prova_social/core/theme/app_theme.dart';
import 'package:prova_social/domain/models/exam.dart';
import 'package:prova_social/features/home/sync_status_sheet.dart';

class _MemoryQueueStorage implements AttemptQueueStorage {
  String? value;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String value) async => this.value = value;
}

Exam _exam(String id, {bool isLocal = false}) => Exam(
  id: id,
  isLocal: isLocal,
  category: 'Geral',
  title: 'Prova $id',
  description: '',
  author: 'Fonte',
  durationMinutes: 60,
  attempts: 0,
  questions: const [],
);

int _count(WidgetTester tester, String label) {
  final tile = tester.widget<ListTile>(
    find.ancestor(of: find.text(label), matching: find.byType(ListTile)),
  );
  return int.parse((tile.trailing as Text).data!);
}

Future<void> _openSheet(
  WidgetTester tester,
  SyncStatusSnapshot snapshot,
) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark,
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showSyncStatusSheet(
              context: context,
              snapshot: snapshot,
              attemptSync: _sync,
              onChanged: () async {},
            ),
            child: const Text('Abrir status'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Abrir status'));
  await tester.pumpAndSettle();
}

late AttemptSyncService _sync;

void main() {
  testWidgets('sync sheet reflects the local store and reconciles on demand', (
    tester,
  ) async {
    final store = AttemptQueueStore(storage: _MemoryQueueStorage());
    _sync = AttemptSyncService(store: store);

    await store.saveStartedExam(_exam('started-a'));
    await store.saveStartedExam(_exam('started-b'));
    await store.completeLocal(
      'done-1',
      ExamResult(
        exam: _exam('local-1', isLocal: true),
        answers: const {},
        markedForReview: const {},
        durationSeconds: 10,
        finishedAt: DateTime.utc(2026, 1, 1),
      ),
    );
    await store.enqueue(
      AttemptSubmission(
        clientAttemptId: 'att-1',
        exam: _exam('pending-1'),
        answers: const {},
        markedForReview: const {},
        durationSeconds: 10,
        finishedAt: DateTime.utc(2026, 1, 1),
      ),
    );
    final pending = (await store.find('att-1'))!
        .copyWith(nextAttemptAt: DateTime.now().add(const Duration(hours: 1)));
    await store.update(pending);

    final initial = SyncStatusSnapshot(
      pending: await store.pending(),
      started: await store.startedExams(),
      completed: await store.completed(),
    );
    await _openSheet(tester, initial);

    expect(_count(tester, 'Respostas aguardando correção'), 1);
    expect(_count(tester, 'Provas em andamento'), 2);
    expect(_count(tester, 'Provas concluídas'), 1);

    await store.saveStartedExam(_exam('started-c'));
    await tester.tap(find.text('Atualizar agora'));
    await tester.pumpAndSettle();

    expect(_count(tester, 'Provas em andamento'), 3);
    expect(tester.takeException(), isNull);
  });
}
