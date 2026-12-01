// ignore_for_file: avoid_print

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:prova_social/core/import/pdf_text_extractor.dart';

final _esaPdf = File(
  'build/qa/military-exams/exercito/esa-2024-prova-geral.pdf',
);

void main() {
  test(
    'extrair texto ESA 2024 para analise de layout',
    () async {
      final stopwatch = Stopwatch()..start();
      final result = await const PdfTextExtractor().extract(
        await _esaPdf.readAsBytes(),
        sourceName: _esaPdf.path,
      );
      stopwatch.stop();
      expect(result.pageCount, greaterThan(0));
      expect(result.pagesWithText, greaterThan(0));

      final output = StringBuffer(
        'pages=${result.pageCount} pagesWithText=${result.pagesWithText} '
        'unreadable=${result.unreadablePages} elapsedMs=${stopwatch.elapsedMilliseconds}\n',
      );
      for (final page in result.pages) {
        output
          ..writeln(
            '--- page ${page.pageNumber} source=${page.source} '
            'chars=${page.text.length} warning=${page.warning} ---',
          )
          ..writeln(page.text);
      }

      final report = File('build/qa/esa-2024-extract.txt')
        ..parent.createSync(recursive: true);
      await report.writeAsString(output.toString());
      print('Extração ESA salva em ${report.path} (${stopwatch.elapsed}).');
    },
    timeout: const Timeout(Duration(minutes: 10)),
    skip: Platform.environment['PROVA_SOCIAL_RUN_ESA_PROBE'] == '1'
        ? _esaPdf.existsSync()
              ? null
              : 'ESA 2024 ausente; execute python3 qa/update_corpus.py para preparar o corpus local.'
        : 'Probe de diagnóstico opt-in: defina PROVA_SOCIAL_RUN_ESA_PROBE=1.',
  );
}
