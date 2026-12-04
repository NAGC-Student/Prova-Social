import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:prova_social/core/theme/app_theme.dart';
import 'package:prova_social/features/publish/publish_page.dart';

void main() {
  testWidgets('publish choices use the card radius token', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: const Scaffold(body: PublishPage()),
      ),
    );
    await tester.pumpAndSettle();

    final cardRadius = BorderRadius.circular(AppRadius.card);
    final choiceWells = tester
        .widgetList<InkWell>(find.byType(InkWell))
        .where((well) => well.borderRadius == cardRadius)
        .toList();

    expect(choiceWells, hasLength(3));
    expect(tester.takeException(), isNull);
  });
}
