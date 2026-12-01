import 'package:flutter_test/flutter_test.dart';
import 'package:prova_social/core/ml/banca_input_window.dart';

void main() {
  group('BancaInputWindowBuilder — golden cases (equivalência Python/Dart)', () {
    test('caso 1: limite atingido exatamente no fim de uma página', () {
      final window = BancaInputWindowBuilder(
        maxPages: 5,
        maxChars: 10,
      ).build(['ABCDEFGHIJ', 'KLMNOPQRST']);

      expect(window.text, 'ABCDEFGHIJ');
      expect(window.pagesUsed, 1);
      expect(window.charsUsed, 10);
      expect(window.stopReason, 'chars');
    });

    test('caso 2: limite atingido no meio de uma página', () {
      final window = BancaInputWindowBuilder(
        maxPages: 5,
        maxChars: 10,
      ).build(['ABCDEFGHIJKLMNOPQRST']);

      expect(window.text, 'ABCDEFGHIJ');
      expect(window.pagesUsed, 1);
      expect(window.charsUsed, 10);
      expect(window.stopReason, 'chars');
    });

    test('caso 3: limite atingido simultaneamente com max_pages', () {
      final window = BancaInputWindowBuilder(
        maxPages: 5,
        maxChars: 1000,
      ).build(['AAAA', 'BBBB', 'CCCC', 'DDDD', 'EEEE']);

      expect(window.text, 'AAAA\n\nBBBB\n\nCCCC\n\nDDDD\n\nEEEE');
      expect(window.pagesUsed, 5);
      expect(window.charsUsed, 28);
      expect(window.stopReason, 'pages');
    });

    test('caso 4: página vazia entre duas páginas válidas', () {
      final window = BancaInputWindowBuilder(
        maxPages: 5,
        maxChars: 1000,
      ).build(['AAAA', '', 'BBBB']);

      expect(window.text, 'AAAA\n\nBBBB');
      expect(window.pagesUsed, 2);
      expect(window.charsUsed, 10);
      expect(window.stopReason, 'end_of_document');
    });

    test('caso 5: separador consumindo os últimos caracteres disponíveis', () {
      final window = BancaInputWindowBuilder(
        maxPages: 5,
        maxChars: 10,
      ).build(['ABCDEFGH', 'IJKL']);

      // Após 'ABCDEFGH' (8 cp) restam 2. Separador '\n\n' (2 cp) preencheria o
      // limite, mas não deixaria espaço para conteúdo da próxima página, então
      // não há separador terminal. stop_reason = chars.
      expect(window.text, 'ABCDEFGH');
      expect(window.pagesUsed, 1);
      expect(window.charsUsed, 8);
      expect(window.stopReason, 'chars');
    });

    test('caso 6: documento terminando exatamente no limite', () {
      final window = BancaInputWindowBuilder(
        maxPages: 5,
        maxChars: 10,
      ).build(['ABCDEFGHIJ']);

      expect(window.text, 'ABCDEFGHIJ');
      expect(window.pagesUsed, 1);
      expect(window.charsUsed, 10);
      expect(window.stopReason, 'chars');
    });

    test('caso 7: caracteres acentuados (ç, ã, é, ü)', () {
      final window = BancaInputWindowBuilder(
        maxPages: 5,
        maxChars: 1000,
      ).build(['ça va bien', 'étape ümlaut']);

      expect(window.text, 'ça va bien\n\nétape ümlaut');
      expect(window.pagesUsed, 2);
      // 'ça va bien' (10) + '\n\n' (2) + 'étape ümlaut' (12) = 24
      expect(window.charsUsed, 24);
      expect(window.stopReason, 'end_of_document');
    });

    test('caso 8: símbolos matemáticos', () {
      final window = BancaInputWindowBuilder(
        maxPages: 5,
        maxChars: 1000,
      ).build(['∑ ∫ ≠ ≤ ≥ ±']);

      expect(window.text, '∑ ∫ ≠ ≤ ≥ ±');
      expect(window.pagesUsed, 1);
      expect(window.charsUsed, 11);
      expect(window.stopReason, 'end_of_document');
    });

    test('caso 9: múltiplos espaços e tabs', () {
      final window = BancaInputWindowBuilder(
        maxPages: 5,
        maxChars: 1000,
      ).build(['A   B\tC', 'D  E']);

      expect(window.text, 'A B C\n\nD E');
      expect(window.pagesUsed, 2);
      // 'A B C' (5) + '\n\n' (2) + 'D E' (3) = 10
      expect(window.charsUsed, 10);
      expect(window.stopReason, 'end_of_document');
    });

    test('caso 10: quebras de linha (\n, \r\n, \r)', () {
      final window = BancaInputWindowBuilder(
        maxPages: 5,
        maxChars: 1000,
      ).build(['linha1\nlinha2\r\nlinha3\rlinha4']);

      expect(window.text, 'linha1\nlinha2\nlinha3\nlinha4');
      expect(window.pagesUsed, 1);
      // 'linha1\nlinha2\nlinha3\nlinha4' = 27 cp
      expect(window.charsUsed, 27);
      expect(window.stopReason, 'end_of_document');
    });

    test('caso 11: cabeçalhos repetidos não removidos cegamente', () {
      final window = BancaInputWindowBuilder(maxPages: 5, maxChars: 1000).build(
        ['CABECALHO REPETIDO\nConteudo A', 'CABECALHO REPETIDO\nConteudo B'],
      );

      expect(
        window.text,
        'CABECALHO REPETIDO\nConteudo A\n\nCABECALHO REPETIDO\nConteudo B',
      );
      expect(window.pagesUsed, 2);
      expect(window.stopReason, 'end_of_document');
    });

    test('caso 12: texto OCR corrompido (l vs 1, O vs 0)', () {
      final window = BancaInputWindowBuilder(
        maxPages: 5,
        maxChars: 1000,
      ).build(['l1O0', '1l0O']);

      expect(window.text, 'l1O0\n\n1l0O');
      expect(window.pagesUsed, 2);
      expect(window.charsUsed, 10);
      expect(window.stopReason, 'end_of_document');
    });

    test('caso 13: páginas vazias ou só whitespace', () {
      final window = BancaInputWindowBuilder(
        maxPages: 5,
        maxChars: 1000,
      ).build(['   ', '\t\n', 'AAAA', '', 'BBBB']);

      expect(window.text, 'AAAA\n\nBBBB');
      expect(window.pagesUsed, 2);
      expect(window.charsUsed, 10);
      expect(window.stopReason, 'end_of_document');
    });

    test('caso 14: Unicode NFC vs NFD', () {
      final window = BancaInputWindowBuilder(
        maxPages: 5,
        maxChars: 1000,
      ).build(['\u00e9', '\u0065\u0301']);

      expect(window.text, '\u00e9\n\n\u00e9');
      expect(window.pagesUsed, 2);
      expect(window.charsUsed, 4);
      expect(window.stopReason, 'end_of_document');
    });

    test('caso 15: limite exato de caracteres com separador terminal não permitido', () {
      final window = BancaInputWindowBuilder(
        maxPages: 5,
        maxChars: 11,
      ).build(['ABCDEFGHI', 'JK']);

      // 'ABCDEFGHI' (9 cp) + separador '\n\n' (2 cp) = 11, mas não restaria
      // espaço para conteúdo da próxima página, então não há separador
      // terminal. stop_reason = chars.
      expect(window.text, 'ABCDEFGHI');
      expect(window.pagesUsed, 1);
      expect(window.charsUsed, 9);
      expect(window.stopReason, 'chars');
    });

    test('caso 16: documento vazio', () {
      final window = BancaInputWindowBuilder(
        maxPages: 5,
        maxChars: 1000,
      ).build(['', '', '']);

      expect(window.text, '');
      expect(window.pagesUsed, 0);
      expect(window.charsUsed, 0);
      expect(window.stopReason, 'end_of_document');
    });

    test('caso 17: lista de páginas vazia', () {
      final window = BancaInputWindowBuilder(
        maxPages: 5,
        maxChars: 1000,
      ).build([]);

      expect(window.text, '');
      expect(window.pagesUsed, 0);
      expect(window.charsUsed, 0);
      expect(window.stopReason, 'end_of_document');
    });

    test(
      'caso 18: truncamento no meio da página com separador já inserido',
      () {
        final window = BancaInputWindowBuilder(
          maxPages: 5,
          maxChars: 14,
        ).build(['AAAA', 'BBBBBBBBBBBBBBBBBBBB']);

        expect(window.text, 'AAAA\n\nBBBBBBBB');
        expect(window.pagesUsed, 2);
        expect(window.charsUsed, 14);
        expect(window.stopReason, 'chars');
      },
    );
  });

  group('BancaInputWindowBuilder — prioridade de limites', () {
    test(
      'chars tem precedência sobre pages quando atingidos na mesma operação',
      () {
        final window = BancaInputWindowBuilder(
          maxPages: 2,
          maxChars: 6,
        ).build(['AAAA', 'BBBB']);

        // 'AAAA' (4 cp). Separador '\n\n' (2 cp) preencheria o limite (6), mas
        // não deixaria espaço para conteúdo da próxima página, então não há
        // separador terminal. stop_reason = chars (precedência sobre pages).
        expect(window.pagesUsed, 1);
        expect(window.charsUsed, 4);
        expect(window.stopReason, 'chars');
      },
    );

    test('pages quando max_chars não atingido', () {
      final window = BancaInputWindowBuilder(
        maxPages: 2,
        maxChars: 1000,
      ).build(['AAAA', 'BBBB', 'CCCC']);

      expect(window.pagesUsed, 2);
      expect(window.stopReason, 'pages');
    });

    test('end_of_document quando nenhum limite atingido', () {
      final window = BancaInputWindowBuilder(
        maxPages: 10,
        maxChars: 1000,
      ).build(['AAAA', 'BBBB']);

      expect(window.pagesUsed, 2);
      expect(window.stopReason, 'end_of_document');
    });
  });

  group('BancaInputWindowBuilder — invariantes', () {
    test('chars_used nunca excede max_chars', () {
      final window = BancaInputWindowBuilder(
        maxPages: 5,
        maxChars: 20,
      ).build(['AAAAAAAAAA', 'BBBBBBBBBB']);

      expect(window.charsUsed, lessThanOrEqualTo(20));
    });

    test('pages_used nunca excede max_pages', () {
      final window = BancaInputWindowBuilder(
        maxPages: 3,
        maxChars: 1000,
      ).build(['A', 'B', 'C', 'D', 'E']);

      expect(window.pagesUsed, lessThanOrEqualTo(3));
    });

    test('chars_used inclui code points dos separadores', () {
      final window = BancaInputWindowBuilder(
        maxPages: 5,
        maxChars: 1000,
      ).build(['AAAA', 'BBBB']);

      // 'AAAA' (4) + '\n\n' (2) + 'BBBB' (4) = 10
      expect(window.charsUsed, 10);
    });

    test('texto não termina com separador solto', () {
      final window = BancaInputWindowBuilder(
        maxPages: 5,
        maxChars: 1000,
      ).build(['AAAA', 'BBBB']);

      expect(window.text, isNot(endsWith('\n\n')));
    });
  });
}
