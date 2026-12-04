import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:prova_social/core/theme/app_theme.dart';
import 'package:prova_social/features/onboarding/onboarding_page.dart';

Future<void> _pumpOnboarding(
  WidgetTester tester, {
  Size? size,
  double ratio = 1,
  TextScaler textScaler = TextScaler.noScaling,
}) async {
  SharedPreferences.setMockInitialValues({});
  final viewSize = size ?? tester.view.physicalSize;
  tester.view.physicalSize = viewSize;
  tester.view.devicePixelRatio = ratio;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark,
      home: MediaQuery(
        data: MediaQueryData(size: viewSize, textScaler: textScaler),
        child: const OnboardingPage(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('onboarding desktop keeps a readable width and advances', (
    tester,
  ) async {
    await _pumpOnboarding(tester, size: const Size(1600, 1000));

    expect(tester.getSize(find.byType(PageView)).width, lessThanOrEqualTo(960));
    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();

    expect(find.text('Resolva sem distrações'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('onboarding fits a landscape phone without overflow', (
    tester,
  ) async {
    await _pumpOnboarding(tester, size: const Size(1600, 720), ratio: 2);

    expect(tester.takeException(), isNull);
    expect(find.text('Encontre ou importe uma prova'), findsOneWidget);
    expect(
      find.text(
        'Encontre provas por concurso, banca ou matéria — ou traga seu PDF. '
        'Confira a origem antes de começar.',
      ),
      findsOneWidget,
    );
    expect(find.text('Continuar'), findsOneWidget);

    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Resolva sem distrações'), findsOneWidget);
    expect(find.text('Voltar'), findsOneWidget);

    await tester.tap(find.text('Voltar'));
    await tester.pumpAndSettle();
    expect(find.text('Encontre ou importe uma prova'), findsOneWidget);

    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Refaça as questões que errou'), findsOneWidget);
    expect(find.text('Começar a explorar'), findsOneWidget);
  });

  testWidgets('onboarding fits 360x640 without overflow', (tester) async {
    await _pumpOnboarding(tester, size: const Size(360, 640));

    expect(tester.takeException(), isNull);
    await _nextThroughAll(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('onboarding cabe em 320x568 com texto 2x', (tester) async {
    await _pumpOnboarding(
      tester,
      size: const Size(320, 568),
      textScaler: const TextScaler.linear(2),
    );

    expect(tester.takeException(), isNull);
    await tester.scrollUntilVisible(
      find.text('Continuar'),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Continuar'), findsOneWidget);
    expect(tester.takeException(), isNull);

    for (var step = 0; step < 3; step++) {
      await tester.tap(find.text('Continuar'));
      await tester.pumpAndSettle();
      expect(
        tester.takeException(),
        isNull,
        reason: 'overflow na etapa ${step + 2}',
      );
    }
    expect(find.text('Começar a explorar'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

Future<void> _nextThroughAll(WidgetTester tester) async {
  for (var step = 0; step < 3; step++) {
    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }
}
