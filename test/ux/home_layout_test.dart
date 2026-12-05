import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:prova_social/core/backend/search_repository.dart';
import 'package:prova_social/core/theme/app_theme.dart';
import 'package:prova_social/core/widgets/emerald_backdrop.dart';
import 'package:prova_social/domain/models/exam.dart';
import 'package:prova_social/features/home/home_common.dart';
import 'package:prova_social/features/home/home_feed.dart';
import 'package:prova_social/features/home/home_page.dart';
import 'package:prova_social/features/search/search_page.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _FakeSearchRepository implements SearchRepository {
  _FakeSearchRepository(this._exams);

  final List<Exam> _exams;

  @override
  Future<List<Exam>> searchExamsAsModels({
    required String query,
    String? category,
    int? year,
    String? board,
    String? sourceType,
    String? disciplina,
    String? institution,
    String? instance,
    String? author,
    int limit = 20,
    int offset = 0,
  }) async {
    if (query.isEmpty) return _exams;
    return _exams
        .where(
          (exam) =>
              exam.title.toLowerCase().contains(query.toLowerCase()) ||
              exam.category.toLowerCase().contains(query.toLowerCase()) ||
              exam.questions.any(
                (q) => q.topic.toLowerCase().contains(query.toLowerCase()),
              ),
        )
        .toList();
  }
}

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

HomeFeed _homeFeed({
  List<Exam> exams = const [],
  List<Exam> startedExams = const [],
}) => HomeFeed(
  exams: exams,
  filters: const ExamSearchFilters(),
  startedExams: startedExams,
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
  signedIn: false,
);

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  Size size = const Size(1200, 900),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark,
      home: MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(textScale),
        ),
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
        (request) async => http.Response('[]', 200, request: request),
      ),
      authOptions: const FlutterAuthClientOptions(autoRefreshToken: false),
    );
  });

  setUp(() async {
    await Supabase.instance.client.auth.signOut();
    SharedPreferences.setMockInitialValues({});
  });

  tearDownAll(() => Supabase.instance.dispose());

  testWidgets('home content stays within 1200 px and is not one big card', (
    tester,
  ) async {
    await _pump(
      tester,
      _homeFeed(exams: [_exam('a', title: 'Prova A')]),
      size: const Size(1600, 1000),
    );

    final pageScroll = tester.widget<PageScroll>(find.byType(PageScroll));
    expect(pageScroll.maxWidth, 1200);
    expect(
      tester.getSize(find.byKey(const ValueKey('home-content'))).width,
      lessThanOrEqualTo(1200),
    );
    expect(find.byType(StudySurface), findsNothing);
  });

  testWidgets('home fits 320x568 with 2x text and still scrolls to the list', (
    tester,
  ) async {
    await _pump(
      tester,
      _homeFeed(
        exams: [
          _exam('a', title: 'Prova A'),
          _exam('b', title: 'Prova B'),
        ],
        startedExams: [_exam('started', title: 'Prova em andamento')],
      ),
      size: const Size(320, 568),
      textScale: 2,
    );

    expect(tester.takeException(), isNull);
    expect(find.text('Continuar de onde parou'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Prova A'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    expect(find.text('Prova A'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('home uses the new copy without a duplicated Explorar title', (
    tester,
  ) async {
    await _pump(tester, _homeFeed(exams: [_exam('a', title: 'Prova A')]));

    expect(
      find.text('Encontre provas e confira de onde vieram.'),
      findsOneWidget,
    );
    expect(find.byTooltip('Filtrar provas'), findsOneWidget);
    expect(find.text('Continuar de onde parou'), findsNothing);
  });

  for (final mobile in [true, false]) {
    testWidgets('HomePage shows Explorar only as the navigation label '
        '(${mobile ? 'mobile' : 'desktop'})', (tester) async {
      final size = mobile ? const Size(390, 844) : const Size(1280, 900);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: MediaQuery(
            data: MediaQueryData(size: size),
            child: const HomePage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final navigation = mobile
          ? find.byKey(const ValueKey('mobile-navbar'))
          : find.byKey(const ValueKey('desktop-sidebar'));
      expect(navigation, findsOneWidget);
      expect(find.text('Explorar'), findsOneWidget);
      expect(
        find.descendant(of: navigation, matching: find.text('Explorar')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('explore keeps a single primary heading', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await _pump(
      tester,
      SearchPage(onOpen: (_) {}, repository: _FakeSearchRepository([])),
    );

    expect(find.text('O que você quer estudar?'), findsOneWidget);
    expect(find.text('Explorar'), findsNothing);
  });

  testWidgets('StudySurface uses the 12 px card radius', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: StudySurface(child: SizedBox(height: 80))),
      ),
    );

    final container = tester.widget<Container>(find.byType(Container).first);
    final decoration = container.decoration! as BoxDecoration;
    final radius = decoration.borderRadius! as BorderRadius;
    expect(radius.topLeft.x, AppRadius.card);
  });
}
