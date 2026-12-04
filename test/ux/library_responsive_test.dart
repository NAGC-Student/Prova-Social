import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:prova_social/core/backend/attempt_sync_service.dart';
import 'package:prova_social/core/theme/app_theme.dart';
import 'package:prova_social/domain/models/exam.dart';
import 'package:prova_social/features/home/library_page.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://example.test',
      publishableKey: 'public-key',
      httpClient: MockClient(
        (request) async => http.Response('{}', 200, request: request),
      ),
      authOptions: const FlutterAuthClientOptions(autoRefreshToken: false),
    );
  });
  tearDownAll(() => Supabase.instance.dispose());

  testWidgets('library empty state remains usable at 2x on a narrow phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(
          body: MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 800),
              textScaler: TextScaler.linear(2.0),
            ),
            child: LibraryPage(
              signedIn: true,
              exams: const [],
              localExams: const [],
              localError: null,
              onRetryLocal: () {},
              onRemoveDownload: (_) async {},
              onExplore: () {},
              onPublish: () {},
              saved: const {},
              onOpen: (_) {},
              onSignIn: () {},
              onSave: (_) {},
              pendingAttempts: const <PendingAttempt>[],
              startedExams: const [
                Exam(
                  id: 'in-progress',
                  title: 'Prova em andamento',
                  category: 'Matemática',
                  description: '',
                  author: 'Criação local',
                  durationMinutes: 30,
                  attempts: 0,
                  questions: [],
                ),
              ],
              onContinue: (_) {},
              completedAttempts: const <String, ExamResult>{},
              onPending: (_) {},
              onResult: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Provas privadas'), findsOneWidget);
    final continueLabel = find.text('Continuar prova em andamento');
    await tester.ensureVisible(continueLabel);
    expect(continueLabel, findsOneWidget);
    final importAction = find.widgetWithText(
      FilledButton,
      'Importar ou criar prova',
    );
    expect(tester.getRect(importAction).height, greaterThanOrEqualTo(48));
    await tester.ensureVisible(find.text('Provas salvas'));
    await tester.pumpAndSettle();
    expect(find.text('Provas salvas'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
