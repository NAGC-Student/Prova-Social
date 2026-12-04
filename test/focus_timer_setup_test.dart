import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prova_social/core/backend/attempt_draft_store.dart';
import 'package:prova_social/core/backend/attempt_sync_service.dart';
import 'package:prova_social/core/backend/focus_timer_settings.dart';
import 'package:prova_social/core/theme/app_theme.dart';
import 'package:prova_social/domain/models/exam.dart';
import 'package:prova_social/features/quiz/focus_setup_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _MemoryDraftStorage implements DraftStorage {
  final values = <String, String>{};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<void> remove(String key) async => values.remove(key);
}

class _MemoryQueueStorage implements AttemptQueueStorage {
  String? value;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String value) async => this.value = value;
}

Exam _exam() => const Exam(
  id: 'setup-exam',
  category: 'Geral',
  title: 'Prova com configuração prévia',
  description: '',
  author: 'Fonte',
  durationMinutes: 30,
  attempts: 0,
  questions: [
    Question(
      id: 'q1',
      topic: 'Geral',
      statement: 'Enunciado de exemplo.',
      options: ['A', 'B'],
    ),
  ],
);

Future<void> _pumpSetup(WidgetTester tester) async {
  final store = AttemptDraftStore(storage: _MemoryDraftStorage());
  final sync = AttemptSyncService(
    store: AttemptQueueStore(storage: _MemoryQueueStorage()),
  );
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark,
      home: FocusSetupPage(exam: _exam(), draftStore: store, syncService: sync),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('pre-exam setup starts the quiz without a timer', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await _pumpSetup(tester);

    // "Tempo da prova" aparece no AppBar e no título do FocusTimerFields
    expect(find.text('Tempo da prova'), findsNWidgets(2));
    expect(find.text('Começar prova'), findsOneWidget);
    expect(find.text('Começar sem cronômetro'), findsOneWidget);

    await tester.tap(find.text('Começar sem cronômetro'));
    await tester.pumpAndSettle();

    expect(find.text('Questão 1 de 1'), findsOneWidget);
    final saved = await FocusTimerSettings.load();
    expect(saved.limit, FocusTimeLimit.none);
    expect(tester.takeException(), isNull);
  });

  testWidgets('pre-exam setup persists a total limit and starts the quiz', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await _pumpSetup(tester);

    final totalSegment = find.descendant(
      of: find.byType(SegmentedButton<FocusTimeLimit>),
      matching: find.text('Prova'),
    );
    await tester.tap(totalSegment);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Começar prova'));
    await tester.pumpAndSettle();

    expect(find.text('Questão 1 de 1'), findsOneWidget);
    final saved = await FocusTimerSettings.load();
    expect(saved.limit, FocusTimeLimit.total);
    expect(tester.takeException(), isNull);
  });
}
