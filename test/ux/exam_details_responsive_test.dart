import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:prova_social/core/theme/app_theme.dart';
import 'package:prova_social/domain/models/exam.dart';
import 'package:prova_social/features/home/exam_details.dart';

Exam _exam() => Exam(
  id: 'tablet-detail',
  category: 'Polícia',
  title: 'Prova para tablet com texto ampliado',
  description: 'Descrição da prova para conferir a leitura em tela grande.',
  author: 'Banca de exemplo',
  durationMinutes: 90,
  attempts: 12,
  year: 2024,
  questions: const [
    Question(
      id: 'q1',
      topic: 'Geral',
      statement: 'Enunciado de exemplo.',
      options: ['A', 'B'],
    ),
  ],
);

Future<void> _pumpTablet(WidgetTester tester) async {
  tester.view.physicalSize = const Size(800, 1280);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final exam = _exam();
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark,
      home: MediaQuery(
        data: const MediaQueryData(
          size: Size(800, 1280),
          textScaler: TextScaler.linear(2.0),
        ),
        child: ExamDetails(exam: exam),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('exam details fit a 800x1280 tablet at 2x text', (tester) async {
    await _pumpTablet(tester);

    expect(find.text('Prova para tablet com texto ampliado'), findsOneWidget);
    expect(find.text('Começar prova'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
