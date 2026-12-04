import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prova_social/core/backend/community_repository.dart';
import 'package:prova_social/core/theme/app_theme.dart';
import 'package:prova_social/features/community/communities_page.dart';

class _FakeStore implements CommunityStore {
  _FakeStore(this.items);

  List<Community> items;
  bool joined = false;
  bool left = false;
  Community? created;
  String? mergedSource;
  String? mergedTarget;
  String? dismissedCandidate;

  @override
  Future<List<Community>> list({
    bool onlyMine = false,
    bool includePublic = true,
  }) async => items;

  @override
  Future<Community> create({
    required String name,
    required String description,
  }) async {
    created = Community(
      id: 'new',
      slug: name.toLowerCase().replaceAll(' ', '-'),
      name: name,
      description: description,
      status: CommunityStatus.suggested,
      memberCount: 1,
      isMember: true,
    );
    return created!;
  }

  @override
  Future<void> join(String communityId) async => joined = true;

  @override
  Future<void> leave(String communityId) async => left = true;

  @override
  Future<void> setStatus(String communityId, CommunityStatus status) async {}

  @override
  Future<void> updateLastActivity(String communityId) async {}

  @override
  Future<Community?> getById(String communityId) async =>
      items.firstWhere((c) => c.id == communityId);

  @override
  Future<void> mergeCommunities(String sourceId, String targetId) async {
    mergedSource = sourceId;
    mergedTarget = targetId;
  }

  @override
  Future<List<CommunityCandidate>> pendingCandidates({
    int minSignals = 2,
  }) async => [];

  @override
  Future<void> promoteCandidate(
    String candidateId,
    String ownerId,
    String slug,
    String name,
    String description,
  ) async {}

  @override
  Future<void> dismissCandidate(String candidateId) async =>
      dismissedCandidate = candidateId;

  @override
  Future<void> recordIntentSignal({
    required String entityType,
    required String entityId,
    required String entityName,
    required String signalType,
  }) async {}
}

Community _community({
  String id = 'c1',
  String name = 'Comunidade de Matemática',
  CommunityStatus status = CommunityStatus.active,
  int memberCount = 3,
  bool isMember = false,
}) => Community(
  id: id,
  slug: id,
  name: name,
  description: 'Discussões e provas.',
  status: status,
  memberCount: memberCount,
  isMember: isMember,
);

Future<void> _pump(
  WidgetTester tester, {
  required CommunityStore store,
  bool signedIn = false,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark,
      home: CommunitiesPage(
        store: store,
        isSignedIn: signedIn,
        onSignIn: () {},
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('empty state is honest for a signed-out visitor', (tester) async {
    await _pump(tester, store: _FakeStore([]), signedIn: false);

    expect(find.text('Nenhuma comunidade ainda'), findsOneWidget);
    expect(
      find.text('Entre na sua conta para criar e participar de comunidades.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('list shows status and members and joins on tap', (tester) async {
    final store = _FakeStore([_community()]);
    await _pump(tester, store: store, signedIn: true);

    expect(find.text('Comunidade de Matemática'), findsOneWidget);
    expect(find.text('Ativa · 3 membros'), findsOneWidget);
    expect(find.text('Entrar'), findsOneWidget);

    await tester.tap(find.text('Entrar'));
    await tester.pumpAndSettle();

    expect(store.joined, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('signed-in user can create a community', (tester) async {
    final store = _FakeStore([]);
    await _pump(tester, store: store, signedIn: true);

    await tester.tap(find.byTooltip('Nova comunidade'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'Minha Comunidade');
    await tester.tap(find.text('Criar'));
    await tester.pumpAndSettle();

    expect(store.created?.name, 'Minha Comunidade');
    expect(tester.takeException(), isNull);
  });
}
