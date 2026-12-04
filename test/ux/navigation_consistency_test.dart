import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:prova_social/core/backend/attempt_sync_service.dart';
import 'package:prova_social/core/backend/local_exam_store.dart';
import 'package:prova_social/core/theme/app_theme.dart';
import 'package:prova_social/domain/models/exam.dart';
import 'package:prova_social/features/home/about_dialog.dart';
import 'package:prova_social/features/home/home_common.dart';
import 'package:prova_social/features/home/home_feed.dart';
import 'package:prova_social/features/home/library_page.dart';
import 'package:prova_social/features/home/profile_page.dart';
import 'package:prova_social/features/home/sync_status_sheet.dart';
import 'package:prova_social/features/search/search_page.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _user = {
  'id': '00000000-0000-4000-8000-000000000001',
  'aud': 'authenticated',
  'role': 'authenticated',
  'email': 'test@example.test',
  'created_at': '2026-01-01T00:00:00Z',
  'app_metadata': <String, dynamic>{},
  'user_metadata': {'display_name': 'Pessoa Teste'},
};

Future<void> _login() => Supabase.instance.client.auth.recoverSession(
  jsonEncode({
    'access_token': 'test-token',
    'refresh_token': 'test-refresh',
    'token_type': 'bearer',
    'expires_in': 3600,
    'expires_at': DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600,
    'user': _user,
  }),
);

Exam _exam(String id, {String title = 'Prova'}) => Exam(
  id: id,
  category: 'Polícia',
  title: title,
  description: '',
  author: 'Banca',
  durationMinutes: 60,
  attempts: 0,
  questions: const [],
);

ExamResult _result(String id) => ExamResult(
  exam: _exam(id, title: 'Concluída $id'),
  answers: const {},
  markedForReview: const {},
  durationSeconds: 60,
  finishedAt: DateTime.utc(2026, 1, 1),
);

HomeFeed _homeFeed({required bool signedIn, List<Exam> exams = const []}) =>
    HomeFeed(
      exams: exams,
      filters: const ExamSearchFilters(),
      startedExams: const [],
      loading: false,
      error: null,
      onRetry: () {},
      hasMore: false,
      loadingMore: false,
      loadMoreError: null,
      onLoadMore: () {},
      saved: const {},
      onSave: (_) {},
      onOpen: (_) {},
      onPublish: () {},
      onContinue: (_) {},
      onFiltersChanged: () {},
      onClearFilters: () {},
      signedIn: signedIn,
    );

LibraryPage _library({
  Key? key,
  bool signedIn = false,
  List<Exam> exams = const [],
  Set<String> saved = const {},
  List<LocalExam> localExams = const [],
  List<Exam> startedExams = const [],
  List<PendingAttempt> pendingAttempts = const [],
  Map<String, ExamResult> completedAttempts = const {},
}) => LibraryPage(
  key: key,
  signedIn: signedIn,
  exams: exams,
  localExams: localExams,
  localError: null,
  onRetryLocal: () {},
  onRemoveDownload: (_) async {},
  onExplore: () {},
  onPublish: () {},
  saved: saved,
  onOpen: (_) {},
  onSignIn: () {},
  onSave: (_) {},
  pendingAttempts: pendingAttempts,
  startedExams: startedExams,
  onContinue: (_) {},
  completedAttempts: completedAttempts,
  onPending: (_) {},
  onResult: (_) {},
);

Future<void> _pumpPhone(WidgetTester tester, Widget child) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark,
      home: MediaQuery(
        data: const MediaQueryData(size: Size(390, 844)),
        child: Scaffold(body: child),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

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

  setUp(() async {
    await Supabase.instance.client.auth.signOut();
    SharedPreferences.setMockInitialValues({});
  });

  tearDownAll(() => Supabase.instance.dispose());

  group('empty states', () {
    testWidgets('visitor sees an action they can actually take first', (
      tester,
    ) async {
      await _pumpPhone(tester, _homeFeed(signedIn: false));

      final primary = find.widgetWithText(FilledButton, 'Explorar provas');
      final secondary = find.widgetWithText(OutlinedButton, 'Importar PDF');
      expect(primary, findsOneWidget);
      expect(secondary, findsOneWidget);
      expect(
        tester.getTopLeft(primary).dy,
        lessThanOrEqualTo(tester.getTopLeft(secondary).dy),
      );
    });

    testWidgets('signed-in user sees import as the primary action', (
      tester,
    ) async {
      await _pumpPhone(tester, _homeFeed(signedIn: true));

      expect(find.widgetWithText(FilledButton, 'Importar PDF'), findsOneWidget);
      expect(
        find.widgetWithText(OutlinedButton, 'Explorar provas'),
        findsOneWidget,
      );
    });

    testWidgets('visitor library offers local import and explore', (
      tester,
    ) async {
      await _pumpPhone(tester, _library(signedIn: false));

      expect(
        find.widgetWithText(FilledButton, 'Importar ou criar prova'),
        findsOneWidget,
      );
      expect(
        find.widgetWithText(OutlinedButton, 'Explorar provas'),
        findsWidgets,
      );
      expect(find.text('Entrar para importar'), findsNothing);
    });

    testWidgets('signed-in library offers import or create', (tester) async {
      await _pumpPhone(tester, _library(signedIn: true));

      expect(
        find.widgetWithText(FilledButton, 'Importar ou criar prova'),
        findsOneWidget,
      );
      expect(find.text('Entrar para importar'), findsNothing);
    });
  });

  group('profile destinations', () {
    testWidgets('saved and offline rows call their real destinations', (
      tester,
    ) async {
      var saved = 0;
      var offline = 0;
      await _pumpPhone(
        tester,
        ProfilePage(
          onSaved: () => saved++,
          onOffline: () => offline++,
          onSync: () {},
          onSignIn: () {},
          onSignOut: () async {},
          signingOut: false,
        ),
      );

      await tester.tap(find.text('Provas salvas'));
      await tester.pumpAndSettle();
      expect(saved, 1);

      await tester.tap(find.text('Provas baixadas'));
      await tester.pumpAndSettle();
      expect(offline, 1);
    });

    testWidgets('visitor does not see progress sync controls', (tester) async {
      await _pumpPhone(
        tester,
        ProfilePage(
          onSaved: () {},
          onOffline: () {},
          onSync: () {},
          onSignIn: () {},
          onSignOut: () async {},
          signingOut: false,
        ),
      );

      expect(find.text('Atualizar meus dados'), findsNothing);
    });

    testWidgets('signed-in user opens the sync destination', (tester) async {
      await tester.runAsync(_login);
      var sync = 0;
      await _pumpPhone(
        tester,
        ProfilePage(
          onSaved: () {},
          onOffline: () {},
          onSync: () => sync++,
          onSignIn: () {},
          onSignOut: () async {},
          signingOut: false,
        ),
      );

      expect(find.text('Atualizar meus dados'), findsOneWidget);
      await tester.tap(find.text('Atualizar meus dados'));
      await tester.pumpAndSettle();
      expect(sync, 1);
    });

    testWidgets('library scrolls to the offline and saved sections', (
      tester,
    ) async {
      final key = GlobalKey<LibraryPageState>();
      final started = [
        for (var index = 0; index < 12; index++)
          _exam('started-$index', title: 'Em andamento $index'),
      ];
      final downloaded = LocalExam(
        id: 'downloaded-exam',
        title: 'Baixada para estudar sem internet',
        category: 'Polícia',
        source: 'Banca',
        durationMinutes: 60,
        questions: const [],
        downloaded: true,
      );
      final savedExam = _exam('saved-exam', title: 'Salva na biblioteca');

      await _pumpPhone(
        tester,
        _library(
          key: key,
          signedIn: true,
          exams: [savedExam],
          saved: {'saved-exam'},
          localExams: [downloaded],
          startedExams: started,
        ),
      );

      key.currentState!.scrollTo(LibrarySection.offline);
      await tester.pumpAndSettle();
      var offline = tester.getRect(find.text('Disponíveis sem internet'));
      expect(offline.bottom, greaterThan(0));
      expect(offline.top, lessThan(844));

      key.currentState!.scrollTo(LibrarySection.saved);
      await tester.pumpAndSettle();
      final saved = tester.getRect(find.text('Provas salvas'));
      expect(saved.bottom, greaterThan(0));
      expect(saved.top, lessThan(844));
      expect(tester.takeException(), isNull);
    });
  });

  group('sync status sheet', () {
    testWidgets('shows the three real counters', (tester) async {
      final snapshot = SyncStatusSnapshot(
        pending: const [],
        started: [_exam('started-1'), _exam('started-2'), _exam('started-3')],
        completed: {
          'a': _result('a'),
          'b': _result('b'),
          'c': _result('c'),
          'd': _result('d'),
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showSyncStatusSheet(
                  context: context,
                  snapshot: snapshot,
                  attemptSync: AttemptSyncService(),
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

      expect(find.text('Respostas aguardando correção'), findsOneWidget);
      expect(find.text('Provas em andamento'), findsOneWidget);
      expect(find.text('Provas concluídas'), findsOneWidget);
      expect(find.text('0'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
      expect(find.text('4'), findsOneWidget);
      expect(find.text('Atualizar agora'), findsOneWidget);
    });

    testWidgets('is honest when there is nothing pending', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showSyncStatusSheet(
                  context: context,
                  snapshot: const SyncStatusSnapshot(
                    pending: [],
                    started: [],
                    completed: {},
                  ),
                  attemptSync: AttemptSyncService(),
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

      expect(find.text('Tudo em dia.'), findsOneWidget);
    });
  });

  group('about', () {
    testWidgets('shows the real package version and current year', (
      tester,
    ) async {
      PackageInfo.setMockInitialValues(
        appName: 'Prova Social',
        packageName: 'prova_social',
        version: '0.7.5',
        buildNumber: '15',
        buildSignature: '',
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showAppAboutDialog(context),
                child: const Text('Abrir sobre'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Abrir sobre'));
      await tester.pumpAndSettle();

      expect(find.text('0.7.5'), findsOneWidget);
      expect(
        find.text('© ${DateTime.now().year} Prova Social'),
        findsOneWidget,
      );
    });

    testWidgets('UserTile about item is no longer a no-op', (tester) async {
      var about = 0;
      await _pumpPhone(
        tester,
        UserTile(
          onLogin: () {},
          onAbout: () => about++,
          onSignOut: () async {},
          signingOut: false,
        ),
      );

      await tester.tap(find.byTooltip('Mais opções'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ajuda / sobre'));
      await tester.pumpAndSettle();

      expect(about, 1);
    });
  });
}
