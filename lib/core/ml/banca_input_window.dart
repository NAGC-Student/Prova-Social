/// Componente compartilhado (treino/inferência) que prepara a janela de texto
/// para o classificador de bancas.
///
/// Regras:
/// - Processa páginas sequencialmente até 5 páginas não vazias OU N chars úteis.
/// - Pula páginas vazias.
/// - Para no meio de uma página se atingir N chars (trunca por code points).
/// - Adiciona separador determinístico entre páginas não vazias SOMENTE se a
///   próxima página contribuir com conteúdo.
/// - Prioridade de parada: 1) chars, 2) pages, 3) end_of_document.
/// - Contagem em code points Unicode (não UTF-16).
/// - Mesmo código/lógica no script de treino (Python) e na inferência (Dart).
library;

/// Resultado da construção da janela de entrada para o classificador.
class BancaInputWindow {
  /// Texto normalizado concatenado (prefixo até N chars).
  final String text;

  /// Páginas não vazias efetivamente usadas.
  final int pagesUsed;

  /// Code points Unicode úteis após normalização (inclui separadores).
  final int charsUsed;

  /// Motivo da parada: 'pages' | 'chars' | 'end_of_document'.
  final String stopReason;

  const BancaInputWindow({
    required this.text,
    required this.pagesUsed,
    required this.charsUsed,
    required this.stopReason,
  });

  Map<String, Object?> toJson() => {
    'text': text,
    'pages_used': pagesUsed,
    'chars_used': charsUsed,
    'stop_reason': stopReason,
  };

  @override
  String toString() =>
      'BancaInputWindow(text.length=${text.length}, pagesUsed=$pagesUsed, '
      'charsUsed=$charsUsed, stopReason=$stopReason)';
}

/// Constrói a janela de texto para o classificador de bancas.
///
/// Processa páginas sequencialmente até 5 páginas não vazias OU N chars úteis
/// (o que ocorrer primeiro). Pula páginas vazias. Trunca por code points.
/// Adiciona separador determinístico entre páginas SOMENTE se a próxima
/// página contribuir com conteúdo.
class BancaInputWindowBuilder {
  final int maxPages;
  final int maxChars;

  BancaInputWindowBuilder({required this.maxPages, required this.maxChars});

  /// Constrói a janela a partir de páginas brutas do PDF.
  ///
  /// [pages] - lista de strings brutas de cada página do PDF.
  /// Retorna [BancaInputWindow] com texto normalizado, contadores e motivo.
  BancaInputWindow build(List<String> pages) {
    final buffer = StringBuffer();
    var pagesUsed = 0;
    var charsUsed = 0;
    var stopReason = 'end_of_document';
    var closed = false;

    for (var i = 0; i < pages.length && !closed; i++) {
      final rawPage = pages[i];
      final normalized = BancaTextNormalizer.normalize(rawPage);
      if (normalized.trim().isEmpty) {
        // Página vazia não conta e não recebe separador.
        continue;
      }

      // Prioridade 1: limite de chars
      if (charsUsed >= maxChars) {
        stopReason = 'chars';
        closed = true;
        break;
      }

      // Prioridade 2: limite de páginas (após consumir a página)
      if (pagesUsed >= maxPages) {
        stopReason = 'pages';
        closed = true;
        break;
      }

      final remaining = maxChars - charsUsed;

      // Calcular quantos caracteres desta página cabem (após separador, se
      // houver buffer). Uma página só conta se contribuir com >= 1 caractere.
      var availableForContent = remaining;

      if (buffer.isNotEmpty) {
        const separator = '\n\n';
        final sepCodePoints = separator.runes.length;
        final afterSeparator = remaining - sepCodePoints;
        if (sepCodePoints > remaining || afterSeparator <= 0) {
          // Separador não cabe ou não deixa espaço para conteúdo:
          // encerrar por chars, sem separador terminal, sem contar página.
          stopReason = 'chars';
          closed = true;
          break;
        }
        buffer.write(separator);
        charsUsed += sepCodePoints;
        availableForContent = afterSeparator;
      }

      // Quantos caracteres desta página cabem?
      final fit = normalized.runes.length <= availableForContent
          ? normalized.runes.length
          : availableForContent;

      if (fit <= 0) {
        // Não cabe nenhum caractere da página: encerrar por chars.
        stopReason = 'chars';
        closed = true;
        break;
      }

      // Esta página contribui com conteúdo -> conta como página usada.
      pagesUsed++;

      final runes = normalized.runes.toList();
      final toWrite = String.fromCharCodes(runes.take(fit));
      buffer.write(toWrite);
      charsUsed += toWrite.length;

      if (charsUsed >= maxChars) {
        stopReason = 'chars';
        closed = true;
        break;
      }

      // Verificar limite de páginas APÓS consumir a página inteira.
      if (pagesUsed >= maxPages && !closed) {
        stopReason = 'pages';
        closed = true;
      }
    }

    if (!closed) {
      // Documento terminou exatamente no limite de caracteres -> prevalece chars.
      if (charsUsed >= maxChars) {
        stopReason = 'chars';
      } else {
        stopReason = 'end_of_document';
      }
    }

    return BancaInputWindow(
      text: buffer.toString(),
      pagesUsed: pagesUsed,
      charsUsed: charsUsed,
      stopReason: stopReason,
    );
  }
}

/// Normalizador independente para o classificador de bancas.
///
/// Contrato independente do `ExamTextNormalizer` do importador.
/// Preserva informações relevantes para identificar bancas.
/// Não remove indiscriminadamente cabeçalhos, siglas, números, símbolos
/// ou referências institucionais.
class BancaTextNormalizer {
  static const _ligatures = {
    'ﬀ': 'ff',
    'ﬁ': 'fi',
    'ﬂ': 'fl',
    'ﬃ': 'ffi',
    'ﬄ': 'ffl',
    'ﬅ': 'st',
    'ﬆ': 'st',
    'Ĳ': 'IJ',
    'ĳ': 'ij',
    'œ': 'oe',
    'Œ': 'OE',
    'Æ': 'AE',
    'æ': 'ae',
  };

  static const _quotes = {
    '‘': "'",
    '’': "'",
    '‚': "'",
    '‛': "'",
    '“': '"',
    '”': '"',
    '„': '"',
    '…': '...',
    '™': 'TM',
  };

  static const _dashes = {
    '‐': '-',
    '‑': '-',
    '‒': '-',
    '–': '-',
    '—': '-',
    '―': '-',
    '−': '-',
    '➖': '-',
  };

  /// Tabela de composição NFC limitada para combinação base + marca diacrítica.
  ///
  /// Cobrimos os casos comuns de NFC (base + combining mark -> caractere
  /// composto). Isso garante equivalência com Python nos casos de teste sem
  /// depender de tabelas Unicode completas. Para cobertura total, migrar para
  /// um pacote de normalização Unicode.
  static final Map<String, String> _nfcComposition = {
    // e + combining acute -> é
    '\u0065\u0301': '\u00e9',
    // a + combining grave -> à
    '\u0061\u0300': '\u00e0',
    // a + combining acute -> á
    '\u0061\u0301': '\u00e1',
    // a + combining circumflex -> â
    '\u0061\u0302': '\u00e2',
    // a + combining tilde -> ã
    '\u0061\u0303': '\u00e3',
    // o + combining grave -> ò
    '\u006f\u0300': '\u00f2',
    // o + combining acute -> ó
    '\u006f\u0301': '\u00f3',
    // o + combining circumflex -> ô
    '\u006f\u0302': '\u00f4',
    // o + combining tilde -> õ
    '\u006f\u0303': '\u00f5',
    // c + combining cedilla -> ç
    '\u0063\u0327': '\u00e7',
    // n + combining tilde -> ñ
    '\u006e\u0303': '\u00f1',
    // u + combining grave -> ù
    '\u0075\u0300': '\u00f9',
    // u + combining acute -> ú
    '\u0075\u0301': '\u00fa',
    // u + combining circumflex -> û
    '\u0075\u0302': '\u00fb',
    // u + combining diaeresis -> ü
    '\u0075\u0308': '\u00fc',
    // Versões maiúsculas
    '\u0045\u0301': '\u00c9',
    '\u0041\u0300': '\u00c0',
    '\u0041\u0301': '\u00c1',
    '\u0041\u0302': '\u00c2',
    '\u0041\u0303': '\u00c3',
    '\u004f\u0300': '\u00d2',
    '\u004f\u0301': '\u00d3',
    '\u004f\u0302': '\u00d4',
    '\u004f\u0303': '\u00d5',
    '\u0043\u0327': '\u00c7',
    '\u004e\u0303': '\u00d1',
    '\u0055\u0300': '\u00d9',
    '\u0055\u0301': '\u00da',
    '\u0055\u0302': '\u00db',
    '\u0055\u0308': '\u00dc',
  };

  static String normalize(String source) {
    var text = source.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    text = text.replaceAll('\u2028', '\n').replaceAll('\u2029', '\n');

    // Forma canônica NFC (obrigatória para equivalência Python/Dart)
    text = _applyNfc(text);

    for (final entry in {..._ligatures, ..._quotes, ..._dashes}.entries) {
      text = text.replaceAll(entry.key, entry.value);
    }

    // Soft hyphen é instrução ao typesetter, nunca conteúdo.
    text = text.replaceAll('\u00ad', '');
    text = text.replaceAll(RegExp(r'[\u200b\u200c\u200d\u2060\ufeff]'), '');
    text = text.replaceAll(
      RegExp('[\u00a0\u2007\u202f\u2009\u200a\u2002\u2003\u2004\u2005\u2006]'),
      ' ',
    );
    text = text.replaceAll(
      RegExp(r'[\u0001-\u0008\u000b\f\u000e-\u001f\u007f]'),
      '',
    );
    text = text
        .split('\n')
        .map((line) => line.replaceAll(RegExp(r'[ \t]+'), ' ').trimRight())
        .join('\n');
    text = text.replaceAll(RegExp(r'\n{3,}'), '\n\n');

    // Normalização de espaços em branco (mas preserva quebras de linha)
    text = text
        .split('\n')
        .map((line) => line.replaceAll(RegExp(r'[ \t]+'), ' ').trimRight())
        .join('\n');

    return text.trim();
  }

  /// Aplica composição NFC limitada (base + combining mark -> caractere
  /// composto) para equivalência com Python.
  static String _applyNfc(String text) {
    var result = StringBuffer();
    var runes = text.runes.toList();
    var i = 0;
    while (i < runes.length) {
      final base = String.fromCharCode(runes[i]);
      if (i + 1 < runes.length) {
        final combined = base + String.fromCharCode(runes[i + 1]);
        final composed = _nfcComposition[combined];
        if (composed != null) {
          result.write(composed);
          i += 2;
          continue;
        }
      }
      result.write(base);
      i++;
    }
    return result.toString();
  }

  /// Normaliza uma única linha (útil para análise de regex).
  static String normalizeLine(String line) {
    var text = line.toLowerCase();
    for (final entry in {
      'ﬀ': 'ff',
      'ﬁ': 'fi',
      'ﬂ': 'fl',
      'ﬃ': 'ffi',
      'ﬄ': 'ffl',
      'ﬅ': 'st',
      'ﬆ': 'st',
      'Ĳ': 'IJ',
      'ĳ': 'ij',
      'œ': 'oe',
      'Œ': 'OE',
      'Æ': 'AE',
      'æ': 'ae',
      '‘': "'",
      '’': "'",
      '‚': "'",
      '‛': "'",
      '“': '"',
      '”': '"',
      '„': '"',
      '…': '...',
      '™': 'TM',
      '‐': '-',
      '‑': '-',
      '‒': '-',
      '–': '-',
      '—': '-',
      '―': '-',
      '−': '-',
      '➖': '-',
    }.entries) {
      text = text.replaceAll(entry.key, entry.value);
    }
    text = text
        .replaceAll('\u00ad', '')
        .replaceAll(RegExp(r'[\u200b\u200c\u200d\u2060\ufeff]'), '')
        .replaceAll(
          RegExp(
            r'[\u00a0\u2007\u202f\u2009\u200a\u2002\u2003\u2004\u2005\u2006]',
          ),
          ' ',
        )
        .replaceAll(RegExp(r'[\u0001-\u0008\u000b\f\u000e-\u001f\u007f]'), '')
        .replaceAll(RegExp(r'[ \t]+'), ' ')
        .trim();
    return text;
  }
}
