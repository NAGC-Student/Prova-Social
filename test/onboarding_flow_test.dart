import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:prova_social/core/theme/app_theme.dart';
import 'package:prova_social/features/onboarding/onboarding_page.dart';

Widget _app({Future<void> Function({required bool login})? onFinish}) =>
    MaterialApp(
      theme: AppTheme.dark,
      home: OnboardingPage(onFinish: onFinish),
    );

Future<void> _next(WidgetTester tester) async {
  await tester.tap(find.text('Continuar'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('onboarding não tem campo de texto nem rádio falsos', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    for (var step = 0; step < 4; step++) {
      expect(find.byType(TextField), findsNothing);
      expect(find.byIcon(Icons.radio_button_checked), findsNothing);
      expect(find.byIcon(Icons.radio_button_unchecked), findsNothing);
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is Radio ||
              widget is Checkbox ||
              widget is Switch ||
              widget is Slider,
        ),
        findsNothing,
      );
      if (step < 3) await _next(tester);
    }
  });

  testWidgets('onboarding tem quatro slides na ordem do ciclo', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    expect(find.text('Encontre ou importe uma prova'), findsOneWidget);
    await _next(tester);
    expect(find.text('Resolva sem distrações'), findsOneWidget);
    await _next(tester);
    expect(find.text('Entenda seus erros'), findsOneWidget);
    await _next(tester);
    expect(find.text('Refaça as questões que errou'), findsOneWidget);
    expect(find.textContaining('publica'), findsNothing);
  });

  testWidgets('o slide do Modo Foco não mostra questão fictícia', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    await _next(tester);

    expect(find.text('Modo Foco'), findsOneWidget);
    expect(find.text('80 vagas'), findsNothing);
    expect(find.text('16 vagas'), findsNothing);
    // A ilustração do Modo Foco não deve conter elementos interativos de questão.
    // Os indicadores de página (InkResponse) ficam na barra inferior, fora da ilustração.
    final illustration = find.byWidgetPredicate(
      (w) =>
          w is Semantics &&
          w.properties.label?.contains('Exemplo ilustrativo') == true,
    );
    expect(illustration, findsOneWidget);
    expect(
      find.descendant(of: illustration, matching: find.byType(InkWell)),
      findsNothing,
    );
    expect(find.text('Resolva sem distrações'), findsOneWidget);
  });

  testWidgets('indicadores são acessíveis e levam ao último slide', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    final lastIndicator = find.bySemanticsLabel('Ir para a etapa 4 de 4');
    expect(tester.getSize(lastIndicator), const Size(48, 48));

    await tester.tap(lastIndicator);
    await tester.pumpAndSettle();
    expect(find.text('Refaça as questões que errou'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('voltar aparece das etapas 2 a 4 e volta um slide', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    await _next(tester);
    expect(find.text('Voltar'), findsOneWidget);
    await tester.tap(find.text('Voltar'));
    await tester.pumpAndSettle();
    expect(find.text('Encontre ou importe uma prova'), findsOneWidget);

    await _next(tester);
    await _next(tester);
    expect(find.text('Voltar'), findsOneWidget);
    await _next(tester);
    expect(find.text('Voltar'), findsOneWidget);
  });

  testWidgets('pular introdução grava conclusão e não pede login', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    bool? receivedLogin;
    await tester.pumpWidget(
      _app(
        onFinish: ({required bool login}) async {
          receivedLogin = login;
        },
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Pular introdução'));
    await tester.pumpAndSettle();

    expect(receivedLogin, isFalse);
    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getBool('onboarding_complete'), isTrue);
  });

  testWidgets('CTA final escolhe explorar sem conta', (tester) async {
    SharedPreferences.setMockInitialValues({});
    bool? receivedLogin;
    await tester.pumpWidget(
      _app(
        onFinish: ({required bool login}) async {
          receivedLogin = login;
        },
      ),
    );
    await tester.pumpAndSettle();

    await _next(tester);
    await _next(tester);
    await _next(tester);
    await tester.tap(find.text('Começar a explorar'));
    await tester.pumpAndSettle();

    expect(receivedLogin, isFalse);
  });

  testWidgets('CTA final escolhe entrar na conta', (tester) async {
    SharedPreferences.setMockInitialValues({});
    bool? receivedLogin;
    await tester.pumpWidget(
      _app(
        onFinish: ({required bool login}) async {
          receivedLogin = login;
        },
      ),
    );
    await tester.pumpAndSettle();

    await _next(tester);
    await _next(tester);
    await _next(tester);
    await tester.tap(find.text('Entrar na minha conta'));
    await tester.pumpAndSettle();

    expect(receivedLogin, isTrue);
  });
}
