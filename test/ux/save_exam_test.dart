import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:prova_social/core/theme/app_theme.dart';
import 'package:prova_social/domain/models/exam.dart';
import 'package:prova_social/features/auth/auth_page.dart';
import 'package:prova_social/features/home/exam_details.dart';
import 'package:prova_social/features/home/home_page.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final requests = <http.Request>[];
final favoriteIds = <String>{};
var failSaveRequest = false;

const _user = {
  'id': '00000000-0000-4000-8000-000000000001',
  'aud': 'authenticated',
  'role': 'authenticated',
  'email': 'test@example.test',
  'created_at': '2026-01-01T00:00:00Z',
  'app_metadata': <String, dynamic>{},
  'user_metadata': {'display_name': 'Pessoa Teste'},
};

final _catalogRow = <String, dynamic>{
  'id': 'exam-one',
  'title': 'Prova de confiança',
  'description': 'Descrição real da prova.',
  'category': 'Polícia',
  'source_name': 'Banca Oficial',
  'source_type': 'official',
  'source_url': null,
  'year': 2024,
  'board': 'Banca Oficial',
  'institution': null,
  'instance': null,
  'duration_minutes': 60,
  'attempts_count': 12,
  'created_at': '2026-01-02T00:00:00Z',
  'current_version_id': null,
  'profiles': {'display_name': 'Ana'},
  'questions': <dynamic>[],
  'exam_media': <dynamic>[],
};

http.Response _json(Object? value, {int status = 200, http.Request? request}) =>
    http.Response(
      jsonEncode(value),
      status,
      headers: const {'content-type': 'application/json'},
      request: request,
    );

String? _examIdFromBody(String body) {
  final decoded = jsonDecode(body);
  final map = decoded is List
      ? Map<String, dynamic>.from(decoded.first as Map)
      : Map<String, dynamic>.from(decoded as Map);
  return map['exam_id'] as String?;
}

Future<http.Response> _handler(http.Request request) async {
  requests.add(request);
  final path = request.url.path;

  if (path.endsWith('/auth/v1/user')) {
    return _json(_user, request: request);
  }
  if (path.endsWith('/auth/v1/logout')) {
    return _json(<String, dynamic>{}, request: request);
  }
  if (path.endsWith('/rest/v1/exams')) {
    return _json([_catalogRow], request: request);
  }
  if (path.endsWith('/rest/v1/favorites')) {
    if (request.method == 'GET') {
      final select = request.url.queryParameters['select'] ?? '';
      if (select.contains('exam_id')) {
        return _json([
          for (final id in favoriteIds) {'exam_id': id},
        ], request: request);
      }
      return _json([
        for (final _ in favoriteIds) {'exams': _catalogRow},
      ], request: request);
    }
    if (request.method == 'POST') {
      if (failSaveRequest) {
        return _json(
          {'message': 'falha simulada'},
          status: 500,
          request: request,
        );
      }
      final id = _examIdFromBody(request.body);
      if (id != null) favoriteIds.add(id);
      return _json(<String, dynamic>{}, status: 201, request: request);
    }
    if (request.method == 'DELETE') {
      final id = request.url.queryParameters['exam_id']?.replaceFirst(
        'eq.',
        '',
      );
      if (id != null) favoriteIds.remove(id);
      return http.Response('', 204, request: request);
    }
  }
  return _json(<dynamic>[], request: request);
}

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

Future<void> _pumpHome(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1280, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(theme: AppTheme.dark, home: const HomePage()),
  );
  await tester.pumpAndSettle();
}

List<http.Request> get _favoriteWrites => requests
    .where(
      (request) =>
          request.url.path.endsWith('/rest/v1/favorites') &&
          (request.method == 'POST' || request.method == 'DELETE'),
    )
    .toList();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://example.test',
      publishableKey: 'public-key',
      httpClient: MockClient(_handler),
      authOptions: const FlutterAuthClientOptions(autoRefreshToken: false),
    );
  });

  setUp(() async {
    await Supabase.instance.client.auth.signOut();
    SharedPreferences.setMockInitialValues({});
    requests.clear();
    favoriteIds.clear();
    failSaveRequest = false;
  });

  tearDownAll(() => Supabase.instance.dispose());

  testWidgets(
    'visitor tapping bookmark opens login and sends no favorite POST',
    (tester) async {
      await _pumpHome(tester);
      expect(find.byTooltip('Salvar'), findsOneWidget);

      await tester.tap(find.byTooltip('Salvar'));
      await tester.pumpAndSettle();

      expect(find.byType(AuthPage), findsOneWidget);
      expect(_favoriteWrites, isEmpty);
    },
  );

  testWidgets(
    'dismissing login leaves the bookmark unchanged and sends no POST',
    (tester) async {
      await _pumpHome(tester);

      await tester.tap(find.byTooltip('Salvar'));
      await tester.pumpAndSettle();
      expect(find.byType(AuthPage), findsOneWidget);

      await tester.tap(find.byTooltip('Fechar'));
      await tester.pumpAndSettle();

      expect(find.byType(AuthPage), findsNothing);
      expect(find.byTooltip('Salvar'), findsOneWidget);
      expect(find.byTooltip('Remover dos salvos'), findsNothing);
      expect(_favoriteWrites, isEmpty);
    },
  );

  testWidgets('visitor login resumes the save and survives a reload', (
    tester,
  ) async {
    await _pumpHome(tester);
    expect(find.byTooltip('Salvar'), findsOneWidget);

    await tester.tap(find.byTooltip('Salvar'));
    await tester.pumpAndSettle();
    expect(find.byType(AuthPage), findsOneWidget);
    expect(_favoriteWrites, isEmpty);

    await tester.runAsync(_login);
    await tester.pumpAndSettle();

    expect(find.byType(AuthPage), findsNothing);
    expect(_favoriteWrites, hasLength(1));
    expect(_favoriteWrites.single.method, 'POST');
    expect(find.byTooltip('Remover dos salvos'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await _pumpHome(tester);
    expect(find.byTooltip('Remover dos salvos'), findsOneWidget);
  });

  testWidgets('signed-in save posts the favorite and survives a reload', (
    tester,
  ) async {
    await tester.runAsync(_login);
    await _pumpHome(tester);

    await tester.tap(find.byTooltip('Salvar'));
    await tester.pump();
    await tester.pumpAndSettle();

    expect(_favoriteWrites, hasLength(1));
    expect(_favoriteWrites.single.method, 'POST');
    expect(find.byTooltip('Remover dos salvos'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await _pumpHome(tester);

    expect(find.byTooltip('Remover dos salvos'), findsOneWidget);
  });

  testWidgets('failed save reverts the icon and shows an honest snackbar', (
    tester,
  ) async {
    await tester.runAsync(_login);
    failSaveRequest = true;
    await _pumpHome(tester);

    await tester.tap(find.byTooltip('Salvar'));
    await tester.pumpAndSettle();

    expect(find.byTooltip('Salvar'), findsOneWidget);
    expect(find.byTooltip('Remover dos salvos'), findsNothing);
    expect(
      find.text('Não foi possível salvar a prova. Tente novamente.'),
      findsOneWidget,
    );
  });

  testWidgets('exam details save button flips its label after saving', (
    tester,
  ) async {
    var saveCalls = 0;
    final exam = Exam(
      id: 'detail-exam',
      category: 'Polícia',
      title: 'Prova detalhada',
      description: '',
      author: 'Banca',
      durationMinutes: 60,
      attempts: 0,
      questions: const [],
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: ExamDetails(
          exam: exam,
          saved: false,
          onSave: () async {
            saveCalls++;
            return true;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    final save = find.widgetWithText(OutlinedButton, 'Salvar na biblioteca');
    expect(save, findsOneWidget);
    expect(tester.widget<OutlinedButton>(save).onPressed, isNotNull);
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(saveCalls, 1);
    expect(
      find.widgetWithText(OutlinedButton, 'Salva na biblioteca'),
      findsOneWidget,
    );
    expect(
      find.widgetWithText(OutlinedButton, 'Salvar na biblioteca'),
      findsNothing,
    );

    await tester.tap(
      find.widgetWithText(OutlinedButton, 'Salva na biblioteca'),
    );
    await tester.pumpAndSettle();

    expect(saveCalls, 2);
    expect(
      find.widgetWithText(OutlinedButton, 'Salvar na biblioteca'),
      findsOneWidget,
    );
  });

  testWidgets('exam details save reverts the label when the flow fails', (
    tester,
  ) async {
    final exam = Exam(
      id: 'detail-exam',
      category: 'Polícia',
      title: 'Prova detalhada',
      description: '',
      author: 'Banca',
      durationMinutes: 60,
      attempts: 0,
      questions: const [],
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: ExamDetails(exam: exam, saved: false, onSave: () async => false),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(
      find.widgetWithText(OutlinedButton, 'Salvar na biblioteca'),
    );
    await tester.pumpAndSettle();

    expect(
      find.widgetWithText(OutlinedButton, 'Salvar na biblioteca'),
      findsOneWidget,
    );
    expect(
      find.widgetWithText(OutlinedButton, 'Salva na biblioteca'),
      findsNothing,
    );
  });

  group('honest exam details', () {
    Exam exam({
      String description = '',
      String author = 'Banca Oficial',
      String? uploaderName,
      String? sourceUrl,
      ExamSourceType sourceType = ExamSourceType.official,
    }) => Exam(
      id: 'honest-exam',
      category: 'Polícia',
      title: 'Prova honesta',
      description: description,
      author: author,
      uploaderName: uploaderName,
      durationMinutes: 60,
      attempts: 0,
      sourceType: sourceType,
      sourceUrl: sourceUrl,
      questions: const [],
    );

    Future<void> pump(WidgetTester tester, Exam value) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: ExamDetails(exam: value),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets(
      'hides Sobre and the whole origin block when there is nothing',
      (tester) async {
        await pump(tester, exam());

        expect(find.text('Sobre'), findsNothing);
        expect(find.text('Origem'), findsNothing);
        expect(find.byType(Divider), findsNothing);
      },
    );

    testWidgets('shows secondary uploader without repeating the author', (
      tester,
    ) async {
      await pump(
        tester,
        exam(
          description: 'Descrição.',
          author: 'Banca Oficial',
          uploaderName: 'Ana',
        ),
      );

      expect(find.text('Sobre'), findsOneWidget);
      expect(find.text('Enviado por Ana.'), findsOneWidget);
      expect(find.text('Fonte: Banca Oficial'), findsOneWidget);
      expect(find.text('Origem'), findsOneWidget);
    });

    testWidgets('only shows Abrir fonte when a safe source URL exists', (
      tester,
    ) async {
      await pump(tester, exam(description: 'Descrição.'));
      expect(find.text('Abrir fonte'), findsNothing);

      await pump(
        tester,
        exam(
          description: 'Descrição.',
          sourceUrl: 'https://example.test/prova',
        ),
      );
      expect(find.text('Abrir fonte'), findsOneWidget);
    });

    testWidgets('warns about an unverified source without a URL', (
      tester,
    ) async {
      await pump(tester, exam(sourceType: ExamSourceType.unverified));

      expect(
        find.text('Fonte não verificada. Confira o material antes de estudar.'),
        findsOneWidget,
      );
    });
  });
}
