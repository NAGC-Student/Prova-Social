import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:prova_social/core/backend/media_rights_repository.dart';
import 'package:prova_social/core/theme/app_theme.dart';
import 'package:prova_social/features/publish/media_rights_form.dart';

class _FakeStore implements MediaRightsStore {
  MediaRights _rights = const MediaRights();

  @override
  Future<MediaRights> get(String id) async => _rights;

  @override
  Future<void> set(String id, MediaRights rights) async => _rights = rights;

  @override
  Future<void> delete(String id) async => _rights = const MediaRights();
}

class _FormWrapper extends StatefulWidget {
  const _FormWrapper({
    required this.initial,
    required this.onSaved,
    this.readOnly = false,
  });

  final MediaRights initial;
  final ValueChanged<MediaRights> onSaved;
  final bool readOnly;

  @override
  State<_FormWrapper> createState() => _FormWrapperState();
}

class _FormWrapperState extends State<_FormWrapper> {
  final _formKey = GlobalKey<MediaRightsFormState>();

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Expanded(
        child: MediaRightsForm(
          key: _formKey,
          initial: widget.initial,
          readOnly: widget.readOnly,
          onSaved: widget.onSaved,
        ),
      ),
      if (!widget.readOnly)
        TextButton(
          onPressed: () => _formKey.currentState?.save(),
          child: const Text('Salvar'),
        ),
    ],
  );
}

void main() {
  testWidgets('form shows empty state and validates required fields', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(
          body: _FormWrapper(
            initial: const MediaRights(),
            readOnly: false,
            onSaved: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Autoria (opcional)'), findsOneWidget);
    expect(find.text('Licença *'), findsOneWidget);
    expect(find.text('URL de origem *'), findsOneWidget);

    await tester.tap(find.text('Salvar'));
    await tester.pump();

    expect(find.textContaining('Informe a licença'), findsOneWidget);
    expect(find.textContaining('Informe a URL de origem'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('form accepts valid license and URL', (tester) async {
    MediaRights? saved;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(
          body: _FormWrapper(
            initial: const MediaRights(),
            onSaved: (r) => saved = r,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).at(1), 'CC BY 4.0');
    await tester.enterText(
      find.byType(TextFormField).at(2),
      'https://exemplo.com/img.png',
    );
    await tester.pump();

    await tester.tap(find.text('Salvar'));
    await tester.pumpAndSettle();

    expect(saved?.license, 'CC BY 4.0');
    expect(saved?.sourceUrl, 'https://exemplo.com/img.png');
    expect(tester.takeException(), isNull);
  });

  testWidgets('repository fake round-trips rights', (tester) async {
    final store = _FakeStore();
    await store.set(
      'asset-1',
      const MediaRights(
        authorName: 'Autor Teste',
        license: 'CC BY 4.0',
        sourceUrl: 'https://example.com/img.png',
      ),
    );
    final loaded = await store.get('asset-1');
    expect(loaded.authorName, 'Autor Teste');
    expect(loaded.license, 'CC BY 4.0');
    expect(loaded.sourceUrl, 'https://example.com/img.png');
    expect(loaded.hasRequiredFields, isTrue);
  });
}
