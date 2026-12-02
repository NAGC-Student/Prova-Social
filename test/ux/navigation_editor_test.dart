import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:prova_social/core/backend/local_exam_store.dart';
import 'package:prova_social/core/backend/local_exam_payload_store.dart';
import 'package:prova_social/core/theme/app_theme.dart';
import 'package:prova_social/core/backend/exam_publication_service.dart';
import 'package:prova_social/core/backend/attempt_repository.dart';
import 'package:prova_social/core/backend/attempt_submission.dart';
import 'package:prova_social/core/import/question_parser.dart';
import 'package:prova_social/features/home/home_feed.dart';
import 'package:prova_social/features/home/library_page.dart';
import 'package:prova_social/features/home/home_page.dart';
import 'package:prova_social/features/home/profile_page.dart';
import 'package:prova_social/features/search/search_page.dart';
import 'package:prova_social/features/auth/auth_page.dart';
import 'package:prova_social/features/publish/publish_page.dart';
import 'package:prova_social/features/quiz/quiz_page.dart';

final requests = <http.Request>[];
bool failCatalogRequest = false;
bool provideHomeCatalog = false;
final homeCatalogRows = [
  {
    'id': 'filter-one',
    'title': 'Prova 2024',
    'description': 'Prova de seleção',
    'category': 'Polícia',
    'source_name': 'VUNESP',
    'source_type': 'official',
    'source_url': null,
    'year': 2024,
    'duration_minutes': 60,
    'attempts_count': 0,
    'created_at': '2026-01-02T00:00:00Z',
    'profiles': {'display_name': 'Ana'},
    'questions': <dynamic>[],
    'exam_media': <dynamic>[],
  },
  {
    'id': 'filter-two',
    'title': 'Prova 2023',
    'description': 'Prova de seleção',
    'category': 'Fiscal',
    'source_name': 'Cebraspe',
    'source_type': 'community',
    'source_url': null,
    'year': 2023,
    'duration_minutes': 90,
    'attempts_count': 0,
    'created_at': '2026-01-01T00:00:00Z',
    'profiles': {'display_name': 'Bruno'},
    'questions': <dynamic>[],
    'exam_media': <dynamic>[],
  },
];

class FailingPayloadStore implements ExamPayloadStorage {
  String? current;
  String? backup;

  @override
  bool get fileBacked => true;

  @override
  Future<String?> read() async => current;
  @override
  Future<String?> readBackup() async => backup;
  @override
  Future<bool> migrate(String payload) async => false;
  @override
  Future<bool> write(String payload, {String? backupPayload}) async =>
      throw StateError('offline');
}

class PreferencesPayloadStore implements ExamPayloadStorage {
  @override
  bool get fileBacked => false;

  @override
  Future<String?> read() async =>
      (await SharedPreferences.getInstance()).getString(LocalExamStore.key);
  @override
  Future<String?> readBackup() async => (await SharedPreferences.getInstance())
      .getString('${LocalExamStore.key}_backup');
  @override
  Future<bool> migrate(String payload) async => write(payload);
  @override
  Future<bool> write(String payload, {String? backupPayload}) async => false;
}

final user = {
  'id': '00000000-0000-4000-8000-000000000001',
  'aud': 'authenticated',
  'role': 'authenticated',
  'email': 'test@example.test',
  'created_at': '2026-01-01T00:00:00Z',
  'app_metadata': <String, dynamic>{},
  'user_metadata': {'display_name': 'Pessoa Teste'},
};
Future<void> login() async {
  await Supabase.instance.client.auth.recoverSession(
    jsonEncode({
      'access_token': 'test-token',
      'refresh_token': 'test-refresh',
      'token_type': 'bearer',
      'expires_in': 3600,
      'expires_at': DateTime.now().millisecondsSinceEpoch ~/ 1000 + 3600,
      'user': user,
    }),
  );
}

ImportReviewPage editor({
  String? localId,
  List<ImportedQuestion>? questions,
  int reviewIndex = 0,
  String? board,
  String? institution,
  String? instance,
  int? year,
}) => ImportReviewPage(
  title: 'Prova privada',
  category: 'Matemática',
  source: 'Criação própria',
  board: board,
  institution: institution,
  instance: instance,
  year: year,
  durationMinutes: 30,
  localId: localId,
  reviewIndex: reviewIndex,
  questions:
      questions ??
      [
        ImportedQuestion(
          statement: 'Quanto é dois mais dois?',
          options: ['Quatro', 'Cinco'],
          correctIndex: 0,
          confidence: 1,
        ),
      ],
);
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://example.test',
      publishableKey: 'public-key',
      httpClient: MockClient((request) async {
        requests.add(request);
        if (failCatalogRequest && request.url.path.endsWith('/exams')) {
          throw http.ClientException(
            'Failed to fetch, uri=${request.url}',
            request.url,
          );
        }
        if (request.url.path.endsWith('/logout')) {
          return http.Response('{}', 200, request: request);
        }
        if (request.url.path.endsWith('/user')) {
          return http.Response(jsonEncode(user), 200, request: request);
        }
        if (provideHomeCatalog && request.url.path.endsWith('/exams')) {
          return http.Response(
            jsonEncode(homeCatalogRows),
            200,
            request: request,
          );
        }
        if (request.url.path.endsWith('/questions')) {
          return http.Response(
            jsonEncode([
              {'id': 'published-question-id', 'position': 1},
            ]),
            200,
            request: request,
          );
        }
        if (request.url.path.endsWith('/exams')) {
          return http.Response(
            jsonEncode({'current_version_id': 'published-version-id'}),
            200,
            request: request,
          );
        }
        if (request.url.path.contains('/rpc/')) {
          return http.Response(
            jsonEncode('published-exam-id'),
            200,
            request: request,
          );
        }
        if (request.url.path.endsWith('/functions/v1/turso-packages')) {
          final upload = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({
              'id': upload['originalName'],
              'provider': 'turso',
              'sha256': upload['sha256'],
              'exam_id': upload['examId'],
              'exam_version_id': upload['examVersionId'],
              'status': 'ready',
            }),
            201,
            headers: const {'content-type': 'application/json'},
            request: request,
          );
        }
        return http.Response('[]', 200, request: request);
      }),
      authOptions: const FlutterAuthClientOptions(autoRefreshToken: false),
    );
  });
  setUp(() async {
    await Supabase.instance.client.auth.signOut();
    SharedPreferences.setMockInitialValues({});
    LocalExamStore.storageOverride = PreferencesPayloadStore();
    requests.clear();
    failCatalogRequest = false;
    provideHomeCatalog = false;
  });
  tearDownAll(() => Supabase.instance.dispose());

  testWidgets('editor offers exit using last saved version after save fails', (
    tester,
  ) async {
    final storage = FailingPayloadStore();
    storage.current = jsonEncode([
      LocalExam(
        id: 'local-exit-test',
        title: 'Prova privada',
        category: 'Matemática',
        source: 'Criação própria',
        durationMinutes: 30,
        questions: editor().questions,
      ).toJson(),
    ]);
    LocalExamStore.storageOverride = storage;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.push<void>(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => editor(localId: 'local-exit-test'),
                ),
              ),
              child: const Text('Abrir editor'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Abrir editor'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Não foi possível salvar'), findsOneWidget);
    await tester.tap(find.text('Sair com a última versão salva'));
    await tester.pumpAndSettle();
    expect(find.text('Editar e revisar prova'), findsNothing);
  });
  testWidgets(
    '200-question review builds one question and restores its cursor',
    (tester) async {
      final questions = List.generate(
        200,
        (index) => ImportedQuestion(
          statement: 'Enunciado da questão ${index + 1}?',
          options: const ['Primeira', 'Segunda'],
          confidence: .80,
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: editor(questions: questions),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();

      expect(find.text('Questão 1 de 200'), findsOneWidget);
      final editorScroll = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(
        find.text('Enunciado'),
        300,
        scrollable: editorScroll,
      );
      await tester.pumpAndSettle();
      expect(find.byType(Card), findsOneWidget);
      expect(find.text('Questão 200'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Confirmar questão revisada'),
        300,
        scrollable: editorScroll,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirmar questão revisada'));
      await tester.pumpAndSettle();

      await tester.drag(editorScroll, const Offset(0, 600));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ir para questão'));
      await tester.pumpAndSettle();
      final target = find.text('200 ○');
      await tester.scrollUntilVisible(
        target,
        400,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.text('Questão 200 de 200'), findsOneWidget);
      expect(find.byType(Card), findsOneWidget);
      final restored = (await LocalExamStore().load()).single;
      expect(restored.reviewIndex, 199);
      expect(
        restored.questions.first.reviewState,
        QuestionReviewState.reviewed,
      );
      expect(restored.questions.last.reviewState, QuestionReviewState.inReview);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets('Agora não fecha o login quando ele é a rota inicial', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        darkTheme: AppTheme.dark,
        home: const AuthPage(closeAfterAuth: true),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Agora não'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Agora não'));
    await tester.pumpAndSettle();

    expect(find.byType(AuthPage), findsNothing);
    expect(find.byType(HomePage), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  for (final width in [320.0, 1280.0]) {
    testWidgets(
      'all destinations work and publish returns after login at $width',
      (tester) async {
        tester.view.physicalSize = Size(width, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final mobile = width < 900;
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.dark,
            darkTheme: AppTheme.dark,
            home: MediaQuery(
              data: MediaQueryData(
                size: Size(width, 800),
                textScaler: TextScaler.linear(mobile ? 2 : 1),
              ),
              child: const HomePage(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final publishDestination = mobile
            ? find.byTooltip('Publicar')
            : find.text('Publicar').last;
        await tester.tap(publishDestination);
        await tester.pumpAndSettle();
        expect(find.text('Entrar para publicar'), findsOneWidget);
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Entrar'),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(AuthPage), findsOneWidget);

        await tester.runAsync(login);
        await tester.pumpAndSettle();
        expect(find.byType(AuthPage), findsNothing);
        expect(find.byType(PublishPage), findsOneWidget);
        expect(tester.takeException(), isNull);

        final destinations = <(String, Type)>[
          ('Início', HomeFeed),
          ('Explorar', SearchPage),
          ('Publicar', PublishPage),
          ('Biblioteca', LibraryPage),
          ('Perfil', ProfilePage),
        ];
        for (final (label, pageType) in destinations) {
          final destination = mobile
              ? find.byTooltip(label)
              : find.text(label).last;
          await tester.ensureVisible(destination);
          await tester.tap(destination);
          await tester.pumpAndSettle();
          expect(find.byType(pageType), findsOneWidget, reason: label);
          expect(tester.takeException(), isNull, reason: label);
        }

        final exploreDestination = mobile
            ? find.byTooltip('Explorar')
            : find.text('Explorar').last;
        await tester.tap(exploreDestination);
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).first, 'constitucional');
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pumpAndSettle();
        final homeDestination = mobile
            ? find.byTooltip('Início')
            : find.text('Início').first;
        await tester.tap(homeDestination);
        await tester.pumpAndSettle();
        await tester.tap(exploreDestination);
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<TextField>(find.byType(TextField).first)
              .controller!
              .text,
          'constitucional',
        );
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  testWidgets('sair da conta atualiza o perfil para visitante', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        darkTheme: AppTheme.dark,
        home: const HomePage(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.runAsync(login);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Perfil'));
    await tester.pumpAndSettle();
    expect(find.text('Pessoa Teste'), findsOneWidget);

    await tester.ensureVisible(find.text('Sair da conta'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sair da conta'));
    await tester.pumpAndSettle();

    expect(Supabase.instance.client.auth.currentUser, isNull);
    // After logout, ProfilePage should show "Visitante"
    await tester.tap(find.byTooltip('Perfil'));
    await tester.pumpAndSettle();
    expect(find.text('Visitante'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('visitor can open a truthful profile without signing in', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        darkTheme: AppTheme.dark,
        home: const HomePage(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Perfil'));
    await tester.pumpAndSettle();
    expect(find.text('Visitante'), findsOneWidget);
    expect(find.byType(AuthPage), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('profile actions open real destinations', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        darkTheme: AppTheme.dark,
        home: const HomePage(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.runAsync(login);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Perfil'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Sincronização'));
    await tester.pumpAndSettle();
    expect(find.byType(LibraryPage), findsOneWidget);

    await tester.tap(find.byTooltip('Perfil'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sobre o Prova Social'));
    await tester.pumpAndSettle();
    expect(find.byType(AboutDialog), findsOneWidget);
    expect(find.text('Central de ajuda'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('catalog network failure shows a friendly retry message', (
    tester,
  ) async {
    failCatalogRequest = true;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        darkTheme: AppTheme.dark,
        home: const HomePage(),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Verifique sua conexão e tente carregar novamente.'),
      findsOneWidget,
    );
    expect(
      find.textContaining('https://example.test/rest/v1/exams'),
      findsNothing,
    );
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('home filters loaded exams and can clear the selection', (
    tester,
  ) async {
    provideHomeCatalog = true;
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.dark, home: const HomePage()),
    );
    await tester.pumpAndSettle();
    expect(find.text('Prova 2024'), findsOneWidget);
    expect(find.text('Prova 2023'), findsOneWidget);

    await tester.tap(find.byTooltip('Filtrar provas carregadas'));
    await tester.pumpAndSettle();
    final yearDropdown = find.byType(DropdownButtonFormField<String>).first;
    await tester.tap(yearDropdown);
    await tester.pumpAndSettle();
    await tester.tap(find.text('2024').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aplicar filtros'));
    await tester.pumpAndSettle();

    expect(find.text('Prova 2024'), findsOneWidget);
    expect(find.text('Prova 2023'), findsNothing);
    expect(
      find.text('Filtros aplicados às 2 provas já carregadas.'),
      findsOneWidget,
    );

    await tester.tap(find.byTooltip('Filtrar provas carregadas'));
    await tester.pumpAndSettle();
    final categoryDropdown = find.byType(DropdownButtonFormField<String>).at(1);
    await tester.tap(categoryDropdown);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fiscal').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aplicar filtros'));
    await tester.pumpAndSettle();
    expect(find.text('Nenhuma prova combina com os filtros'), findsOneWidget);
    expect(find.text('Prova 2023'), findsNothing);

    final clearFilters = find.widgetWithText(OutlinedButton, 'Limpar filtros');
    expect(clearFilters, findsOneWidget);
    await tester.ensureVisible(clearFilters);
    await tester.pumpAndSettle();
    await tester.tap(clearFilters);
    await tester.pumpAndSettle();
    expect(find.text('Prova 2023'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
  for (final width in [320.0, 1280.0]) {
    testWidgets('avatar guest and signed-in, layout $width', (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          darkTheme: AppTheme.dark,
          home: const HomePage(),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final isMobile = width < 900;
      if (isMobile) {
        await tester.tap(find.byTooltip('Perfil'));
      } else {
        await tester.tap(find.text('Perfil').last);
      }
      await tester.pumpAndSettle();
      // On mobile, ProfilePage is shown directly. On desktop, it's in the IndexedStack.
      expect(find.text('Visitante'), findsWidgets);
      expect(tester.takeException(), isNull);
      // Go back to home
      if (isMobile) {
        await tester.tap(find.byTooltip('Início'));
      } else {
        await tester.tap(find.text('Início').first);
      }
      await tester.pumpAndSettle();
      // Login via header/sidebar
      if (isMobile) {
        await tester.tap(find.byTooltip('Perfil'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Entrar'));
      } else {
        await tester.tap(find.byTooltip('Mais opções'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Entrar').last);
      }
      await tester.pumpAndSettle();
      expect(find.byType(AuthPage), findsOneWidget);
      await tester.runAsync(() async {
        await login();
      });
      await tester.pumpAndSettle();
      expect(find.byType(AuthPage), findsNothing);
      // Go to profile to verify user is logged in
      if (isMobile) {
        await tester.tap(find.byTooltip('Perfil'));
      } else {
        await tester.tap(find.text('Perfil').last);
      }
      await tester.pumpAndSettle();
      expect(find.text('Pessoa Teste'), findsWidgets);
      // Open profile again
      if (isMobile) {
        await tester.tap(find.byTooltip('Perfil'));
      } else {
        await tester.tap(find.text('Perfil').last);
      }
      await tester.pumpAndSettle();
      final profileException = tester.takeException();
      expect(profileException, isNull);
      expect(find.text('Pessoa Teste'), findsWidgets);
      await tester.pumpWidget(const SizedBox());
    });
  }
  testWidgets('desktop navigation respects dark theme surfaces', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.dark, home: const HomePage()),
    );
    await tester.pumpAndSettle();

    final sidebar = tester.widget<NavigationRail>(
      find.byKey(const ValueKey('desktop-sidebar')),
    );
    expect(sidebar.backgroundColor, AppTheme.dark.colorScheme.surface);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('desktop menu closes on Escape, outside click and selection', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        darkTheme: AppTheme.dark,
        home: const HomePage(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.runAsync(login);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Mais opções').last);
    await tester.pumpAndSettle();
    expect(find.text('Ajuda / sobre'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Ajuda / sobre'), findsNothing);
    await tester.tap(find.byTooltip('Mais opções').last);
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(600, 100));
    await tester.pumpAndSettle();
    expect(find.text('Ajuda / sobre'), findsNothing);
    await tester.tap(find.byTooltip('Mais opções').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ajuda / sobre'));
    await tester.pumpAndSettle();
    expect(find.byType(AboutDialog), findsOneWidget);
    expect(find.text('Ajuda / sobre'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
    'guest creates, persists, restores and login preserves private publication',
    (tester) async {
      await tester.pumpWidget(MaterialApp(home: editor()));
      await tester.pumpAndSettle();
      expect((await LocalExamStore().load()).single.title, 'Prova privada');
      expect(requests.where((r) => r.method == 'POST'), isEmpty);
      final publishButton = find.text('Publicar para todos');
      await tester.scrollUntilVisible(
        publishButton,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(publishButton);
      await tester.pumpAndSettle();
      expect(find.byType(AuthPage), findsOneWidget);
      expect((await LocalExamStore().load()).single.pendingPublication, isTrue);
      await tester.runAsync(() async {
        await login();
      });
      await tester.pumpAndSettle();
      expect(find.text('Publicar para todos?'), findsOneWidget);
      expect(
        (await LocalExamStore().load()).single.questions.single.statement,
        'Quanto é dois mais dois?',
      );
      expect(requests.where((r) => r.url.path.contains('/rpc/')), isEmpty);
      await tester.tap(find.text('Manter privada'));
      await tester.pumpAndSettle();
      expect(
        (await LocalExamStore().load()).single.pendingPublication,
        isFalse,
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          darkTheme: AppTheme.dark,
          home: const HomePage(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Biblioteca').last);
      await tester.pumpAndSettle();
      expect(find.text('Prova privada'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'metadata corrections persist and appear in the publication confirmation',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: editor(
            board: 'VUNESP',
            institution: 'Polícia Militar de São Paulo',
            instance: 'Parte I',
            year: 2024,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dados da prova'));
      await tester.pumpAndSettle();

      Finder field(String label) => find.byWidgetPredicate(
        (widget) =>
            widget is TextField && widget.decoration?.labelText == label,
        description: 'TextField labeled $label',
      );

      expect(field('Título'), findsOneWidget);
      expect(field('Concurso / matéria'), findsOneWidget);
      expect(field('Banca'), findsOneWidget);
      expect(field('Instituição responsável'), findsOneWidget);
      expect(field('Etapa / caderno (opcional)'), findsOneWidget);
      expect(field('Ano (opcional)'), findsOneWidget);

      await tester.enterText(field('Banca'), 'VUNESP confirmada');
      await tester.enterText(field('Ano (opcional)'), '2025');
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pumpAndSettle();

      final saved = (await LocalExamStore().load()).single;
      expect(saved.board, 'VUNESP confirmada');
      expect(saved.institution, 'Polícia Militar de São Paulo');
      expect(saved.instance, 'Parte I');
      expect(saved.year, 2025);

      final publishButton = find.text('Publicar para todos');
      await tester.scrollUntilVisible(
        publishButton,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(publishButton);
      await tester.pumpAndSettle();
      expect(find.byType(AuthPage), findsOneWidget);
      await tester.runAsync(() async {
        await login();
      });
      await tester.pumpAndSettle();

      expect(find.text('Publicar para todos?'), findsOneWidget);
      expect(find.text('Banca: VUNESP confirmada'), findsOneWidget);
      expect(
        find.text('Instituição responsável: Polícia Militar de São Paulo'),
        findsOneWidget,
      );
      expect(find.text('Etapa / caderno: Parte I'), findsOneWidget);
      expect(find.text('Ano da prova: 2025'), findsOneWidget);
      await tester.tap(find.text('Manter privada'));
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets('publication waits for human confirmation below 99%', (
    tester,
  ) async {
    final question = ImportedQuestion(
      statement: 'Questão com confiança intermediária?',
      options: const ['Sim', 'Não'],
      correctIndex: 0,
      confidence: .80,
    );
    await tester.pumpWidget(MaterialApp(home: editor(questions: [question])));
    await tester.pumpAndSettle();

    final publishButton = find.text('Publicar para todos');
    await tester.scrollUntilVisible(
      publishButton,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(publishButton);
    await tester.pumpAndSettle();
    await tester.tap(publishButton);
    await tester.pumpAndSettle();

    expect(find.byType(AuthPage), findsNothing);
    expect(find.text('Publicar para todos?'), findsNothing);
    expect(requests.where((request) => request.method == 'POST'), isEmpty);
    expect(
      (await LocalExamStore().load()).single.questions.single.reviewState,
      QuestionReviewState.inReview,
    );
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
    'starts with complete identified questions while incomplete ones stay in the draft',
    (tester) async {
      final questions = [
        ImportedQuestion(
          statement: 'Questão identificada, ainda sem revisão?',
          options: const ['Primeira alternativa', 'Segunda alternativa'],
          confidence: .55,
        ),
        ImportedQuestion(statement: '', options: const ['', ''], confidence: 0),
      ];
      await tester.pumpWidget(MaterialApp(home: editor(questions: questions)));
      await tester.pumpAndSettle();

      final startButton = find.byKey(const ValueKey('start-local-exam'));
      expect(find.text('Começar prova · 1 questão'), findsOneWidget);
      await tester.tap(startButton);
      await tester.pumpAndSettle();

      expect(find.text('Começar com questões completas?'), findsOneWidget);
      await tester.tap(find.text('Iniciar com 1 questão'));
      for (
        var attempt = 0;
        attempt < 50 && find.byType(QuizPage).evaluate().isEmpty;
        attempt++
      ) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(find.byType(QuizPage), findsOneWidget);
      expect(
        tester.widget<QuizPage>(find.byType(QuizPage)).exam.questions,
        hasLength(1),
      );
      expect(
        tester
            .widget<QuizPage>(find.byType(QuizPage))
            .exam
            .questions
            .single
            .statement,
        'Questão identificada, ainda sem revisão?',
      );
      expect(requests.where((request) => request.method == 'POST'), isEmpty);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'OAuth reload restores pending draft but never publishes automatically',
    (tester) async {
      await LocalExamStore().save(
        LocalExam(
          id: 'local-reload',
          title: 'Recuperada',
          category: 'Matemática',
          source: 'Origem',
          durationMinutes: 30,
          questions: editor().questions,
          pendingPublication: true,
        ),
      );
      await login();
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          darkTheme: AppTheme.dark,
          home: const HomePage(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ImportReviewPage), findsOneWidget);
      expect(find.text('Publicar para todos?'), findsOneWidget);
      expect(requests.where((r) => r.url.path.contains('/rpc/')), isEmpty);
      await tester.tap(find.text('Manter privada'));
      await tester.pumpAndSettle();
      expect(
        (await LocalExamStore().load()).single.pendingPublication,
        isFalse,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );
  test(
    'public publication is rejected before any network request for guest',
    () async {
      await expectLater(
        ExamPublicationService().publish(
          title: 'Prova',
          category: 'Matéria',
          source: 'Origem',
          durationMinutes: 20,
          questions: editor().questions,
        ),
        throwsA(isA<AuthException>()),
      );
      expect(requests, isEmpty);
    },
  );
  test('publication validates forged answer indices before RPC', () async {
    await login();
    final invalidQuestion = ImportedQuestion(
      statement: 'Enunciado válido?',
      options: const ['Primeira', 'Segunda'],
      correctIndex: 2,
    );
    await expectLater(
      ExamPublicationService().publish(
        title: 'Prova válida',
        category: 'Matéria',
        source: 'Origem',
        durationMinutes: 30,
        questions: [invalidQuestion],
      ),
      throwsFormatException,
    );
    await expectLater(
      ExamPublicationService().publish(
        title: 'x',
        category: 'Matéria',
        source: 'Origem',
        durationMinutes: 30,
        questions: editor().questions,
      ),
      throwsFormatException,
    );
    expect(
      requests.where((request) => request.url.path.contains('/rpc/')),
      isEmpty,
    );
  });
  test('publication preserves an optional HTTPS source URL', () async {
    await login();
    await expectLater(
      ExamPublicationService().publish(
        title: 'Prova válida',
        category: 'Matéria',
        source: 'Instituição',
        sourceUrl: 'http://example.org/prova',
        durationMinutes: 30,
        questions: editor().questions,
      ),
      throwsFormatException,
    );
    expect(
      requests.where((request) => request.url.path.contains('/rpc/')),
      isEmpty,
    );

    final examId = await ExamPublicationService().publish(
      title: 'Prova válida',
      category: 'Matéria',
      source: 'Instituição',
      sourceUrl: '  https://example.org/prova/2026  ',
      durationMinutes: 30,
      questions: editor().questions,
    );
    expect(examId, 'published-exam-id');
    final request = requests.singleWhere(
      (request) =>
          request.url.path.endsWith('/rpc/publish_exam_with_source_url'),
    );
    expect(
      jsonDecode(request.body)['p_source_url'],
      'https://example.org/prova/2026',
    );
  });
  test('local exam answers cannot be sent to backend', () async {
    final local = LocalExam(
      id: 'local-1',
      title: 'Privada',
      category: 'Matéria',
      source: 'Origem',
      durationMinutes: 20,
      questions: editor().questions,
    );
    await expectLater(
      AttemptRepository().submit(
        AttemptSubmission(
          clientAttemptId: 'id',
          exam: local.exam,
          answers: {'q0': 0},
          markedForReview: {},
          durationSeconds: 3,
          finishedAt: DateTime.now(),
        ),
      ),
      throwsStateError,
    );
    expect(requests, isEmpty);
  });
  for (final width in [320.0, 1280.0]) {
    testWidgets('manual editor works without account and fits $width', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(Size(width, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: MediaQuery(
            data: MediaQueryData(
              size: Size(width, 800),
              textScaler: const TextScaler.linear(2.0),
            ),
            child: const PublishPage(),
          ),
        ),
      );
      final createManually = find.text('Criar manualmente');
      await tester.scrollUntilVisible(
        createManually,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(createManually);
      await tester.pumpAndSettle();
      final titleField = find.widgetWithText(TextField, 'Título da prova');
      await tester.ensureVisible(titleField);
      await tester.pumpAndSettle();
      await tester.enterText(titleField, 'Minha criação');
      await tester.scrollUntilVisible(
        find.text('Continuar para questões'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(requests, isEmpty);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
