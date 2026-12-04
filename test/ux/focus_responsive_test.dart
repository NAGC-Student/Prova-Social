import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prova_social/core/backend/attempt_draft_store.dart';
import 'package:prova_social/core/backend/attempt_sync_service.dart';
import 'package:prova_social/domain/models/exam.dart';
import 'package:prova_social/features/quiz/quiz_page.dart';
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

void main() {
  testWidgets('Focus Mode keeps long content reachable at 2x text scale', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    SharedPreferences.setMockInitialValues({
      'focus_timer_settings_v1': '{"limit":"none","totalMinutes":60,"questionSeconds":90,"timerVisible":true}',
    });
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const longOption =
        'Alternativa um com texto suficientemente longo para ocupar várias '
        'linhas quando o tamanho da fonte está ampliado e validar a rolagem '
        'do conteúdo em um celular estreito.';
    final store = AttemptDraftStore(storage: _MemoryDraftStorage());
    final syncService = AttemptSyncService(
      store: AttemptQueueStore(storage: _MemoryQueueStorage()),
    );
    const exam = Exam(
      id: 'small-phone',
      category: 'Geral',
      title: 'Prova de leitura em tela pequena',
      description: '',
      author: 'Fonte',
      durationMinutes: 30,
      attempts: 0,
      questions: [
        Question(
          id: 'q1',
          topic: 'Geral',
          statement:
              'Leia o enunciado com atenção. Este texto extenso verifica se '
              'uma questão longa pode ser lida e percorrida sem cortar o '
              'conteúdo ou impedir o acesso às alternativas em uma tela '
              'estreita, mesmo quando o texto do sistema está ampliado.',
          options: [
            longOption,
            'Alternativa dois com conteúdo adicional para confirmar que as '
                'respostas também podem ocupar mais de uma linha.',
          ],
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 800),
            textScaler: TextScaler.linear(2.0),
          ),
          child: QuizPage(
            exam: exam,
            draftStore: store,
            syncService: syncService,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Questão 1 de 1'), findsOneWidget);
    expect(find.text('Revisar entrega'), findsOneWidget);
    final visibleTimer = find.bySemanticsLabel('Ocultar cronômetro');
    expect(visibleTimer, findsOneWidget);
    final timerTarget = tester.getRect(visibleTimer);
    expect(timerTarget.width, greaterThanOrEqualTo(48));
    expect(timerTarget.height, greaterThanOrEqualTo(48));
    await tester.tap(visibleTimer);
    await tester.pumpAndSettle();
    final hiddenTimer = find.bySemanticsLabel('Revelar cronômetro');
    expect(hiddenTimer, findsOneWidget);
    await tester.tap(hiddenTimer);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Ocultar cronômetro'), findsOneWidget);

    final moreOptions = find.byTooltip('Mais opções da prova');
    expect(moreOptions, findsOneWidget);
    final moreOptionsTarget = tester.getRect(moreOptions);
    expect(moreOptionsTarget.width, greaterThanOrEqualTo(48));
    expect(moreOptionsTarget.height, greaterThanOrEqualTo(48));
    await tester.tap(moreOptions);
    await tester.pumpAndSettle();
    expect(find.text('Copiar link desta questão'), findsOneWidget);
    await tester.tap(find.text('Configurar tempo da prova'));
    await tester.pumpAndSettle();
    expect(find.text('Salvar tempo'), findsOneWidget);
    expect(tester.takeException(), isNull);
    // O botão "Cancelar" pode estar fora da tela em celulares pequenos com
    // escala de texto ampliada; rolar até ele antes de tocar.
    await tester.dragUntilVisible(
      find.text('Cancelar'),
      find.byType(SingleChildScrollView).last,
      const Offset(0, -200),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();

    final longOptionFinder = find.text(longOption);
    // Usar o primeiro SingleChildScrollView (o da questão), não o da folha inferior.
    final questionScrollView = find.byType(SingleChildScrollView).first;
    await tester.dragUntilVisible(
      longOptionFinder,
      questionScrollView,
      const Offset(0, -100),
    );
    await tester.pumpAndSettle();
    final visibleOption = tester
        .getRect(longOptionFinder)
        .intersect(tester.getRect(find.byType(SingleChildScrollView)));
    expect(visibleOption.height, greaterThan(0));
    await tester.tapAt(visibleOption.center);
    await tester.pump();
    final optionSemantics = tester
        .getSemantics(longOptionFinder)
        .getSemanticsData();
    expect(optionSemantics.label, contains('Alternativa A'));
    expect(optionSemantics.flagsCollection.isButton, isTrue);
    expect(optionSemantics.flagsCollection.isSelected, Tristate.isTrue);
    await store.flush();
    expect((await store.load('small-phone'))?.answers['q1'], 0);
    expect(tester.takeException(), isNull);

    semantics.dispose();
    await tester.pumpWidget(const SizedBox());
    store.dispose();
  });

  testWidgets('Focus Mode explains the current discursive response limit', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final store = AttemptDraftStore(storage: _MemoryDraftStorage());
    final syncService = AttemptSyncService(
      store: AttemptQueueStore(storage: _MemoryQueueStorage()),
    );
    const exam = Exam(
      id: 'discursive-focus',
      category: 'História',
      title: 'Prova discursiva',
      description: '',
      author: 'Fonte',
      durationMinutes: 30,
      attempts: 0,
      questions: [
        Question(
          id: 'q1',
          topic: 'História',
          statement: 'Explique a relação entre os eventos.',
          options: [],
          type: QuestionType.discursive,
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: QuizPage(exam: exam, draftStore: store, syncService: syncService),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Questão discursiva. A resposta textual não pode ser registrada nesta versão.',
      ),
      findsOneWidget,
    );
    expect(find.text('Explique a relação entre os eventos.'), findsOneWidget);
    expect(find.text('Alternativa A'), findsNothing);
    expect(tester.takeException(), isNull);

    await store.flush();
    store.dispose();
  });
}
