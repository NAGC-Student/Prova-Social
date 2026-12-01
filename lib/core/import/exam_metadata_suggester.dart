/// Resultado da sugestão de metadados de exame.
class ExamMetadataSuggestion {
  const ExamMetadataSuggestion({
    this.title,
    this.year,
    this.category,
    this.board,
    this.institution,
    this.instance,
    this.evidencePages = const {},
    this.evidenceSources = const {},
    this.mlProbability,
    this.mlCalibrationStatus,
    this.needsReview,
  });

  final String? title;
  final int? year;
  final String? category;
  final String? board;
  final String? institution;
  final String? instance;
  final Map<String, int> evidencePages;
  final Map<String, String> evidenceSources;
  final double? mlProbability;
  final String? mlCalibrationStatus;
  final bool? needsReview;

  List<String> get fieldsNeedingAttention => [
    for (final field in const [
      'title',
      'board',
      'institution',
      'category',
      'year',
      'instance',
    ])
      if (!evidencePages.containsKey(field)) field,
  ];

  Map<String, Object?> toJson() => {
    'values': {
      'title': title,
      'year': year,
      'category': category,
      'board': board,
      'institution': institution,
      'instance': instance,
    },
    'evidence': {
      for (final field in evidenceSources.keys)
        field: {'source': evidenceSources[field], 'page': evidencePages[field]},
    },
    'fieldsNeedingAttention': fieldsNeedingAttention,
    'ml_probability': mlProbability,
    'ml_calibration_status': mlCalibrationStatus,
    'needs_review': needsReview,
  };
}

class _MetadataSignature {
  const _MetadataSignature(this.value, this.pattern);

  final String value;
  final RegExp pattern;
}

class _MetadataMatch {
  const _MetadataMatch(this.value, this.page);

  final String value;
  final int page;
}

final _boardSignatures = <_MetadataSignature>[
  _MetadataSignature('CEBRASPE', RegExp(r'\b(?:cebraspe|cespe)\b')),
  _MetadataSignature('VUNESP', RegExp(r'\bvunesp\b')),
  _MetadataSignature(
    'FGV',
    RegExp(r'\b(?:fgv(?: projetos| conhecimento)?|fundacao getulio vargas)\b'),
  ),
  _MetadataSignature('FCC', RegExp(r'\b(?:fcc|fundacao carlos chagas)\b')),
  _MetadataSignature('FUVEST', RegExp(r'\bfuvest\b')),
  _MetadataSignature(
    'COMVEST',
    RegExp(r'\bcomvest\b|comissao permanente (?:para|dos) vestibulares'),
  ),
  _MetadataSignature('IBFC', RegExp(r'\bibfc\b')),
  _MetadataSignature('FUNDATEC', RegExp(r'\bfundatec\b')),
  _MetadataSignature('Quadrix', RegExp(r'\bquadrix\b')),
  _MetadataSignature('Instituto AOCP', RegExp(r'\b(?:aocp|instituto aocp)\b')),
  _MetadataSignature('Consulplan', RegExp(r'\bconsulplan\b')),
  _MetadataSignature('NUPECE', RegExp(r'\bnupece\b')),
  _MetadataSignature('COMPERVE', RegExp(r'\bcomperve\b')),
  _MetadataSignature('IBADE', RegExp(r'\bibade\b')),
  _MetadataSignature(
    'INEP',
    RegExp(
      r'\binep\b|instituto nacional de estudos e pesquisas educacionais|'
      r'enem\s*20\d{2}|enem20\d{2}',
    ),
  ),
  _MetadataSignature(
    'ITA',
    RegExp(r'\binstituto tecnologico de aeronautica\b|\bvestibular ita\b'),
  ),
  _MetadataSignature(
    'AFA',
    RegExp(
      r'\bacademia da forca aerea\b|\bafa\b|'
      r'\bcfoav\b|\bcfoint\b|\bcfoinf\b',
    ),
  ),
  _MetadataSignature(
    'EPCAR',
    RegExp(r'\bescola preparatoria de cadetes do ar\b|\bepcar\b|\bcpcar\b'),
  ),
  _MetadataSignature(
    'EEAR',
    RegExp(r'\bescola de especialistas de aeronautica\b|\beear\b'),
  ),
  _MetadataSignature(
    'EsPCEx',
    RegExp(r'\bescola preparatoria de cadetes do exercito\b|\bespcex\b'),
  ),
  _MetadataSignature(
    'IME',
    RegExp(
      r'\binstituto militar de engenharia\b|\bime\b|'
      r'\bcomissao de exame intelectual\b',
    ),
  ),
  _MetadataSignature('Escola Naval', RegExp(r'\bescola naval\b')),
];

final _institutionSignatures = <_MetadataSignature>[
  _MetadataSignature(
    'Instituto Tecnológico de Aeronáutica (ITA)',
    RegExp(r'\binstituto tecnologico de aeronautica\b'),
  ),
  _MetadataSignature(
    'Academia da Força Aérea (AFA)',
    RegExp(
      r'\bacademia da forca aerea\b|\bafa\b|'
      r'\bcfoav\b|\bcfoint\b|\bcfoinf\b',
    ),
  ),
  _MetadataSignature(
    'Escola Preparatória de Cadetes do Ar (EPCAR)',
    RegExp(r'\bescola preparatoria de cadetes do ar\b|\bepcar\b|\bcpcar\b'),
  ),
  _MetadataSignature(
    'Escola de Especialistas de Aeronáutica (EEAR)',
    RegExp(r'\bescola de especialistas de aeronautica\b|\beear\b'),
  ),
  _MetadataSignature(
    'Instituto Militar de Engenharia (IME)',
    RegExp(
      r'\binstituto militar de engenharia\b|\bime\b|'
      r'\bcomissao de exame intelectual\b',
    ),
  ),
  _MetadataSignature(
    'Escola Preparatória de Cadetes do Exército (EsPCEx)',
    RegExp(r'\bescola preparatoria de cadetes do exercito\b|\bespcex\b'),
  ),
  _MetadataSignature('Escola Naval', RegExp(r'\bescola naval\b')),
  _MetadataSignature(
    'Escola de Formação de Oficiais da Marinha Mercante (EFOMM)',
    RegExp(r'\bescola de formacao de oficiais da marinha mercante\b|\befomm\b'),
  ),
  _MetadataSignature(
    'Escola de Sargentos das Armas (ESA)',
    RegExp(r'\bescola de sargentos das armas\b'),
  ),
  _MetadataSignature(
    'Instituto Nacional de Estudos e Pesquisas Educacionais (INEP)',
    RegExp(
      r'\binstituto nacional de estudos e pesquisas educacionais\b|\binep\b',
    ),
  ),
  _MetadataSignature(
    'Agência Espacial Brasileira (AEB)',
    RegExp(r'agencia espacial brasileira'),
  ),
  _MetadataSignature(
    'Agência Nacional de Mineração (ANM)',
    RegExp(r'\bcebraspe\s+anm\b'),
  ),
  _MetadataSignature(
    'Universidade de São Paulo (USP)',
    RegExp(r'universidade de sao paulo'),
  ),
  _MetadataSignature(
    'Universidade Estadual de Campinas (UNICAMP)',
    RegExp(r'universidade estadual de campinas'),
  ),
  _MetadataSignature(
    'Assembleia Legislativa do Estado do Maranhão (ALEMA)',
    RegExp(
      r'\bassembleia legislativa do estado do maranhao\b|'
      r'\bassembleia legislativa do maranhao\b',
    ),
  ),
];

final _categorySignatures = <_MetadataSignature>[
  _MetadataSignature(
    'Exame nacional',
    RegExp(r'^(?:exame nacional do ensino medio|enem\s*20\d{2}|enem20\d{2})'),
  ),
  _MetadataSignature(
    'Concurso de admissão',
    RegExp(r'^(?:concurso|exame|exames) de admissao\b'),
  ),
  _MetadataSignature(
    'Concurso público',
    RegExp(r'^(?:concurso publico|concurso para provimento)\b'),
  ),
  _MetadataSignature(
    'Vestibular',
    RegExp(
      r'^(?:concurso vestibular|vestibular(?:\s|$)|'
      r'(?:unicamp|fuvest)\s+vestibular(?:\s|$))',
    ),
  ),
  _MetadataSignature('Processo seletivo', RegExp(r'^processo seletivo\b')),
];

/// Normaliza texto para comparação e extração.
String _normalize(String text) {
  text = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  text = text.replaceAll('\u2028', '\n').replaceAll('\u2029', '\n');
  text = text.toLowerCase();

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

  text = text.replaceAll('\u00ad', '');
  text = text.replaceAll(RegExp(r'[\u200b\u200c\u200d\u2060\ufeff]'), '');
  text = text.replaceAll(
    RegExp(r'[\u00a0\u2007\u202f\u2009\u200a\u2002\u2003\u2004\u2005\u2006]'),
    ' ',
  );
  text = text.replaceAll(
    RegExp(r'[\u0001-\u0008\u000b\f\u000e-\u001f\u007f]'),
    '',
  );
  text = text.replaceAll(RegExp(r'[ \t]+'), ' ');
  text = text
      .split('\n')
      .map((line) => line.replaceAll(RegExp(r'[ \t]+'), ' ').trimRight())
      .join('\n');
  text = text.replaceAll(RegExp(r'\n{3,}'), '\n\n');

  for (final entry in {
    'á': 'a',
    'à': 'a',
    'â': 'a',
    'ã': 'a',
    'ä': 'a',
    'é': 'e',
    'è': 'e',
    'ê': 'e',
    'ë': 'e',
    'í': 'i',
    'ì': 'i',
    'î': 'i',
    'ï': 'i',
    'ó': 'o',
    'ò': 'o',
    'ô': 'o',
    'õ': 'o',
    'ö': 'o',
    'ú': 'u',
    'ù': 'u',
    'û': 'u',
    'ü': 'u',
    'ç': 'c',
    'ª': 'a',
    'º': 'o',
  }.entries) {
    text = text.replaceAll(entry.key, entry.value);
  }

  return text
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

/// Returns only metadata supported by text on the first five document pages.
/// A filename may suggest a title, but never a board, institution, or year.
ExamMetadataSuggestion _suggestExamMetadata({
  required String fileName,
  required String firstPageText,
  List<String>? pages,
}) {
  final inspectedPages = (pages ?? [firstPageText])
      .take(5)
      .toList(growable: false);
  final normalizedPages = inspectedPages.map(_normalize).toList();
  final evidencePages = <String, int>{};
  final evidenceSources = <String, String>{};

  final boardMatch = _findSignature(
    normalizedPages,
    _boardSignatures,
    inspectedPages,
  );
  final institutionMatch = _findInstitution(normalizedPages, inspectedPages);
  final categoryMatch = _findCategory(inspectedPages);
  final yearMatch = _findYear(
    inspectedPages,
    board: boardMatch?.value,
    institution: institutionMatch?.value,
  );
  final year = int.tryParse(yearMatch?.value ?? '');
  final instanceMatch = _findInstance(inspectedPages);

  for (final entry in {
    'board': boardMatch,
    'institution': institutionMatch,
    'category': categoryMatch,
    'year': yearMatch,
    'instance': instanceMatch,
  }.entries) {
    if (entry.value != null) {
      evidencePages[entry.key] = entry.value!.page;
      evidenceSources[entry.key] = 'document';
    }
  }

  final documentTitle = _findTitle(
    inspectedPages,
    normalizedPages,
    board: boardMatch?.value,
    institution: institutionMatch?.value,
    year: year,
    category: categoryMatch?.value,
    instance: instanceMatch?.value,
  );
  final fileTitle = _cleanTitle(
    fileName
        .split(RegExp(r'[/\\]'))
        .last
        .replaceFirst(RegExp(r'\.pdf$', caseSensitive: false), ''),
  );
  final title =
      documentTitle ??
      (fileTitle.length >= 5 && !_looksGenericTitle(fileTitle)
          ? fileTitle
          : null);
  if (documentTitle != null) {
    evidencePages['title'] = _titleEvidencePage(
      inspectedPages,
      normalizedPages,
      documentTitle,
    );
    evidenceSources['title'] = 'document';
  } else if (title != null) {
    evidenceSources['title'] = 'filename';
  }

  return ExamMetadataSuggestion(
    title: title,
    year: year,
    category: categoryMatch?.value,
    board: boardMatch?.value,
    institution: institutionMatch?.value,
    instance: instanceMatch?.value,
    evidencePages: Map.unmodifiable(evidencePages),
    evidenceSources: Map.unmodifiable(evidenceSources),
  );
}

ExamMetadataSuggestion suggestExamMetadata({
  required String fileName,
  required String firstPageText,
  List<String>? pages,
}) => _suggestExamMetadata(
  fileName: fileName,
  firstPageText: firstPageText,
  pages: pages,
);

class ExamMetadataSuggester {
  const ExamMetadataSuggester();

  ExamMetadataSuggestion suggestExamMetadata({
    required String fileName,
    required String firstPageText,
    List<String>? pages,
  }) => _suggestExamMetadata(
    fileName: fileName,
    firstPageText: firstPageText,
    pages: pages,
  );
}

_MetadataMatch? _findSignature(
  List<String> pages,
  List<_MetadataSignature> signatures,
  List<String> sourcePages,
) {
  for (var index = 0; index < pages.length; index++) {
    final matches = signatures
        .where(
          (signature) => _hasSignatureEvidence(
            signature,
            sourcePages[index],
            pages[index],
          ),
        )
        .map((signature) => signature.value)
        .toSet();
    if (matches.isEmpty) continue;
    if (matches.length != 1) return null;
    return _MetadataMatch(matches.single, index + 1);
  }
  return null;
}

_MetadataMatch? _findInstitution(
  List<String> normalizedPages,
  List<String> sourcePages,
) {
  final match = _findSignature(
    normalizedPages,
    _institutionSignatures,
    sourcePages,
  );
  if (match != null) return match;

  for (var index = 0; index < sourcePages.length; index++) {
    final lines = sourcePages[index].split(RegExp(r'\r?\n'));
    for (
      var lineIndex = 0;
      lineIndex < lines.length && lineIndex < 32;
      lineIndex++
    ) {
      final line = lines[lineIndex].trim();
      final direct = RegExp(
        r'^PREFEITURA MUNICIPAL\s+(?:DE|DO|DA)\s+'
        r'([A-ZÀ-Ú][A-ZÀ-Úa-zà-ÿ]*(?:\s+[A-ZÀ-Ú][A-ZÀ-Úa-zà-ÿ]*)?)$',
        caseSensitive: false,
      ).firstMatch(line);
      if (direct != null) {
        return _MetadataMatch(
          'Prefeitura Municipal de ${_titleCase(direct.group(1)!)}',
          index + 1,
        );
      }

      if (_normalize(line) != 'prefeitura municipal' ||
          lineIndex + 1 >= lines.length) {
        continue;
      }
      final next = RegExp(
        r'^\s*(?:DE|DO|DA)\s+'
        r'([A-ZÀ-Ú][A-ZÀ-Úa-zà-ÿ]*(?:\s+[A-ZÀ-Ú][A-ZÀ-Úa-zà-ÿ]*)?)\s*$',
        caseSensitive: false,
      ).firstMatch(lines[lineIndex + 1]);
      if (next != null) {
        return _MetadataMatch(
          'Prefeitura Municipal de ${_titleCase(next.group(1)!)}',
          index + 1,
        );
      }
    }

    for (
      var lineIndex = 0;
      lineIndex < lines.length && lineIndex < 32;
      lineIndex++
    ) {
      if (_normalize(lines[lineIndex]) != 'assembleia legislativo do' &&
          _normalize(lines[lineIndex]) != 'assembleia legislativa do') {
        continue;
      }
      if (lineIndex + 1 < lines.length &&
          RegExp(r'^\s*ESTADO\s+DO\s+MARANH[AÃ]O\s*$')
              .hasMatch(lines[lineIndex + 1])) {
        return _MetadataMatch(
          'Assembleia Legislativa do Estado do Maranhão (ALEMA)',
          index + 1,
        );
      }
    }

    for (final line in lines.take(32)) {
      if (RegExp(
        r'^\s*UNICAMP\s+VESTIBULAR\s+20\d{2}\b',
        caseSensitive: false,
      ).hasMatch(line)) {
        return _MetadataMatch(
          'Universidade Estadual de Campinas (UNICAMP)',
          index + 1,
        );
      }
    }
  }
  return null;
}

bool _hasSignatureEvidence(
  _MetadataSignature signature,
  String sourcePage,
  String normalizedPage,
) {
  if (!signature.pattern.hasMatch(normalizedPage)) return false;
  for (final line in sourcePage.split(RegExp(r'\r?\n'))) {
    if (RegExp(r'\b(?:https?://|www\.)', caseSensitive: false).hasMatch(line)) {
      continue;
    }
    final normalizedLine = _normalize(line);
    if (!signature.pattern.hasMatch(normalizedLine)) continue;
    if (RegExp(
      r'\b(?:adaptad[oa]|basead[oa]|elaboracao|fonte|referencia|'
      r'disponivel em|acesso em)\b',
    ).hasMatch(normalizedLine)) {
      continue;
    }
    if (signature.value.startsWith('Universidade de') &&
        !normalizedLine.startsWith(
          signature.value == 'Universidade de São Paulo (USP)'
              ? 'universidade de sao paulo'
              : 'universidade estadual de campinas',
        )) {
      continue;
    }
    if (signature.value.startsWith('Assembleia Legislativa') &&
        !normalizedLine.startsWith('assembleia legislativa do maranhao')) {
      continue;
    }
    if (signature.value == 'FGV' &&
        normalizedLine.trim() != 'fgv' &&
        !RegExp(r'\bfgv\s+(?:projetos|conhecimento)\b')
            .hasMatch(normalizedLine) &&
        !RegExp(r'\bfundacao getulio vargas\b').hasMatch(normalizedLine)) {
      continue;
    }
    return true;
  }
  return false;
}

_MetadataMatch? _findCategory(List<String> sourcePages) {
  for (var index = 0; index < sourcePages.length; index++) {
    for (final line in sourcePages[index].split(RegExp(r'\r?\n'))) {
      final normalizedLine = _normalize(line);
      for (final signature in _categorySignatures) {
        if (signature.pattern.hasMatch(normalizedLine)) {
          return _MetadataMatch(signature.value, index + 1);
        }
      }
    }
  }
  return null;
}

_MetadataMatch? _findYear(
  List<String> pages, {
  String? board,
  String? institution,
}) {
  final yearPattern = RegExp(r'(?<![\d])(19\d{2}|20\d{2}|21\d{2})(?![\d])');
  final enemPattern = RegExp(r'\benem\s*(20\d{2})\b|enem(20\d{2})');
  final examContext = RegExp(
    r'\b(?:vestibular|concurso|prova|exame|exames|admissao|processo seletivo|'
    r'certame|selecao|fuvest|unicamp|enem|ita|espcex|afa|epcar|eear|ime|'
    r'efomm|anm|aeb|cfoav|cfoint|cfoinf|cpcar|cfs)\b|'
    r'enem20\d{2}',
  );
  final strongYearPhrase = RegExp(
    r'(?:vestibular|concurso de admissao|exame[s]? de admissao|'
    r'processo seletivo|primeiro dia de prova de|segundo dia de prova de|'
    r'prova de|provas de|ano de ingresso|cpcar|cfs|enem)'
    r'\D{0,24}(?:19\d{2}|20\d{2}|21\d{2})|'
    r'(?:19\d{2}|20\d{2}|21\d{2})\D{0,16}'
    r'(?:vestibular|concurso|exame|prova|cpcar|cfs)',
  );
  // A year that follows a slash is usually a norm, a law, a census or the
  // founding year printed in the school name (PNAS/2004, Lei 15.100/2025,
  // Escola .../1940). A CFS edition (“CFS 1/2023”) is the exception.
  final legalOrCitationContext = RegExp(
    r'\b(?:pnas|loas|nob|suas|lei|leis|decreto|portaria|resolucao|instrucao|'
    r'ideb|censo|edital|publicad[oa]|atualizad[oa]|versao|copyright|arquivo|'
    r'fonte|disponivel em|acesso em)\b',
  );
  final foundingContext = RegExp(
    r'\b(?:fundad[oa]|criad[oa]|escola preparatoria de cadetes de sao paulo)\b',
  );
  final boardKey = board == null ? null : _normalize(board);
  final institutionKey = institution == null ? null : _normalize(institution);

  final candidates = <({int year, int page, int score, int order})>[];
  var order = 0;
  for (var index = 0; index < pages.length; index++) {
    final lines = pages[index].split(RegExp(r'\r?\n'));
    for (var lineIndex = 0; lineIndex < lines.length; lineIndex++) {
      // Keep line boundaries: a page-level normalization would mix a norm
      // citation in one column with the exam header in another.
      final line = _normalize(lines[lineIndex]);
      final enemYear = enemPattern.firstMatch(line);
      if (enemYear != null) {
        final year = int.tryParse(enemYear.group(1) ?? enemYear.group(2)!);
        if (year != null) {
          candidates.add((
            year: year,
            page: index + 1,
            score: 12,
            order: order++,
          ));
        }
      }
      if (legalOrCitationContext.hasMatch(line)) continue;
      for (final match in yearPattern.allMatches(line)) {
        final year = int.tryParse(match.group(1)!);
        if (year == null) continue;
        var score = 0;
        if (strongYearPhrase.hasMatch(line)) score += 6;
        if (examContext.hasMatch(line)) score += 3;
        if (lineIndex < 8) score += 1;
        if (index == 0) score += 1;
        if (boardKey != null && line.contains(boardKey)) score += 3;
        if (institutionKey != null && line.contains(institutionKey)) score += 2;
        // A range such as “2023/2024” or “2023-2024” is the academic year of
        // the edition; the manifest records the later year. Separators are
        // removed by normalization, so the two years arrive space-separated.
        final range = RegExp(r'\b((?:19|20)\d{2})\s+((?:19|20)\d{2})\b')
            .firstMatch(line);
        if (range != null) {
          final first = int.tryParse(range.group(1)!);
          final second = int.tryParse(range.group(2)!);
          if (first != null && second != null && second == first + 1) {
            if (year == second) score += 1;
          }
        }
        final windowStart = match.start > 70 ? match.start - 70 : 0;
        final windowEnd = match.end + 40 < line.length
            ? match.end + 40
            : line.length;
        if (foundingContext.hasMatch(line.substring(windowStart, windowEnd))) {
          score -= 5;
        }
        candidates.add((
          year: year,
          page: index + 1,
          score: score,
          order: order++,
        ));
      }
    }
  }
  if (candidates.isEmpty) return null;
  candidates.sort((a, b) {
    final byScore = b.score.compareTo(a.score);
    if (byScore != 0) return byScore;
    final byPage = a.page.compareTo(b.page);
    if (byPage != 0) return byPage;
    return a.order.compareTo(b.order);
  });
  final best = candidates.first;
  if (best.score < 2) return null;
  return _MetadataMatch(best.year.toString(), best.page);
}

_MetadataMatch? _findInstance(List<String> pages) {
  for (var index = 0; index < pages.length; index++) {
    final normalizedLines = pages[index]
        .split(RegExp(r'\r?\n'))
        .map(_normalize)
        .toList(growable: false);
    final page = normalizedLines.join(' ');
    final parts = <String>[];
    final phase = RegExp(
      r'\b(1|2|3|primeira|segunda|terceira)[ \t]*[ao]?[ \t]*fase\b',
    ).firstMatch(page);
    if (phase != null) {
      parts.add('${_ordinal(phase.group(1)!)} fase');
    }
    final dayPattern = RegExp(
      r'\b(1|2|3|primeiro|segundo|terceiro)[ \t]*[ao]?[ \t]*dia\b',
    );
    final headerDayMatches = <RegExpMatch>[];
    final standaloneDayMatches = <RegExpMatch>[];
    for (final line in normalizedLines.take(24)) {
      final matches = dayPattern.allMatches(line).toList(growable: false);
      if (matches.isEmpty) continue;
      final standaloneDay = RegExp(
        r'^(?:1|2|3|primeiro|segundo|terceiro)[ \t]*[ao]?[ \t]*dia$',
      ).hasMatch(line);
      if (line.contains('caderno') || line.contains('|')) {
        headerDayMatches.addAll(matches);
      } else if (standaloneDay) {
        standaloneDayMatches.addAll(matches);
      }
    }
    final dayMatches = headerDayMatches.isNotEmpty
        ? headerDayMatches
        : standaloneDayMatches;
    final dayNumbers = dayMatches.map((match) => match.group(1)).toSet();
    if (dayNumbers.length > 1) return null;
    if (dayMatches.isNotEmpty) {
      parts.add('${_ordinal(dayMatches.first.group(1)!, feminine: false)} dia');
    }
    final booklet = RegExp(
      r'\bcaderno[ \t]+(?:n[oa]?[ \t]*)?([0-9]+|azul|amarelo|branco|rosa|verde|laranja|cinza)\b'
      r'(?:[ \t]*(?:\|[ \t]*|[-—–][ \t]*|[ \t]+)'
      r'(azul|amarelo|branco|rosa|verde|laranja|cinza))?',
    ).firstMatch(page);
    if (booklet != null) {
      parts.add(
        'Caderno ${booklet.group(1)!.toUpperCase()}'
        '${booklet.group(2) == null ? '' : ' — ${_capitalize(booklet.group(2)!)}'}',
      );
    }
    final type = RegExp(
      r'\btipo(?:[ \t]+de[ \t]+prova)?[ \t]*:?[ \t]+([0-9]+|[a-z])'
      r'(?:[ \t]+(azul|amarelo|branco|rosa|verde|'
      r'laranja|cinza))?\b',
    ).firstMatch(page);
    if (type != null) {
      parts.add(
        'Tipo ${type.group(1)!.toUpperCase()}'
        '${type.group(2) == null ? '' : ' — ${_capitalize(type.group(2)!)}'}',
      );
    }
    final section = RegExp(r'\bparte[ \t]+(i{1,3}|[123])\b').firstMatch(page);
    if (section != null) {
      parts.add('Parte ${section.group(1)!.toUpperCase()}');
    }
    if (parts.isNotEmpty) {
      return _MetadataMatch(parts.toSet().join(' · '), index + 1);
    }
  }
  return null;
}

String? _findTitle(
  List<String> pages,
  List<String> normalizedPages, {
  required String? board,
  required String? institution,
  required int? year,
  required String? category,
  required String? instance,
}) {
  final allText = normalizedPages.join('\n');
  final isEnem = RegExp(r'\benem(?:\s*20\d{2})?\b|enem20\d{2}')
      .hasMatch(allText);
  if (isEnem && year != null) {
    return _joinTitle('ENEM $year', instance);
  }
  if (board == 'FUVEST' && year != null) {
    return _joinTitle('FUVEST $year', instance);
  }
  if (board == 'COMVEST' && year != null) {
    return _joinTitle('Vestibular Unicamp $year', instance);
  }
  final unicampTitle = RegExp(r'\bunicamp\s+vestibular\s+(20\d{2})\b')
      .firstMatch(allText);
  if (unicampTitle != null) {
    return _joinTitle('Vestibular Unicamp ${unicampTitle.group(1)}', instance);
  }
  if (board == 'CEBRASPE' &&
      RegExp(r'\bcebraspe\s+anm\b').hasMatch(allText) &&
      RegExp(r'\bprovas? objetivas?\b').hasMatch(allText)) {
    return _joinTitle('ANM — Provas objetivas', instance);
  }
  if (board == 'CEBRASPE' &&
      RegExp(r'\bcebraspe\s+aeb\b').hasMatch(allText) &&
      RegExp(r'\bprovas? objetivas?\b').hasMatch(allText)) {
    return _joinTitle('AEB — Provas objetivas', instance);
  }
  if (institution?.contains('(ITA)') == true &&
      RegExp(r'\bvestibular\b').hasMatch(allText)) {
    return _joinTitle(
      'Vestibular ITA${year == null ? '' : ' $year'}',
      instance,
    );
  }
  if (institution?.contains('(AFA)') == true) {
    return _joinTitle('Seleção AFA${year == null ? '' : ' $year'}', instance);
  }
  if (institution?.contains('(EPCAR)') == true) {
    return _joinTitle('CPCAR${year == null ? '' : ' $year'}', instance);
  }
  if (institution?.contains('(EEAR)') == true) {
    return _joinTitle('EEAR${year == null ? '' : ' $year'}', instance);
  }
  if (institution?.contains('(EsPCEx)') == true) {
    return _joinTitle('EsPCEx${year == null ? '' : ' $year'}', instance);
  }
  if (institution?.contains('(IME)') == true) {
    return _joinTitle(
      'IME — Concurso de Admissão${year == null ? '' : ' $year'}',
      instance,
    );
  }
  if (board == 'FGV' &&
      RegExp(r'\bjuiz substituto\b').hasMatch(allText) &&
      RegExp(r'\bprova escrita discursiva\b').hasMatch(allText)) {
    return _joinTitle('Juiz Substituto — Prova escrita discursiva', instance);
  }
  if (institution?.contains('(ANM)') == true &&
      RegExp(r'\bprova discursiva\b').hasMatch(allText)) {
    return _joinTitle('ANM — Prova discursiva', instance);
  }
  if (category == 'Concurso de admissão' && year != null) {
    return _joinTitle('Concurso de Admissão $year', instance);
  }

  for (var index = 0; index < pages.length; index++) {
    for (final line in pages[index].split(RegExp(r'\r?\n'))) {
      final cleaned = _cleanTitle(line);
      if (RegExp(r'[\u2022\u2023\u25e6\u2043\u25aa\u25cf\uF0B7]')
          .hasMatch(cleaned)) {
        continue;
      }
      final normalized = _normalize(cleaned);
      if (institution != null &&
          normalized ==
              _normalize(
                institution.replaceFirst(RegExp(r'\s*\([^)]*\)$'), ''),
              )) {
        continue;
      }
      if (!_isInformativeTitle(normalized)) continue;
      if (board == 'FGV' &&
          RegExp(r'\bjuiz substituto\b').hasMatch(normalized)) {
        return _joinTitle('Juiz Substituto — Prova discursiva', instance);
      }
      if (board != null && !normalized.contains(_normalize(board))) {
        return _joinTitle('$board — $cleaned', instance);
      }
      return _joinTitle(cleaned, instance);
    }
  }

  if (category != null && institution != null) {
    return _joinTitle('$institution — $category', instance);
  }
  return null;
}

int _titleEvidencePage(
  List<String> pages,
  List<String> normalizedPages,
  String title,
) {
  final firstPart = _normalize(title.split(' — ').last);
  for (var index = 0; index < normalizedPages.length; index++) {
    if (normalizedPages[index].contains(firstPart)) return index + 1;
    if (pages[index]
        .split(RegExp(r'\r?\n'))
        .any((line) => _normalize(line).contains(firstPart))) {
      return index + 1;
    }
  }
  return 1;
}

String _joinTitle(String title, String? instance) {
  if (instance == null || _normalize(title).contains(_normalize(instance))) {
    return title;
  }
  return '$title — $instance';
}

bool _isInformativeTitle(String value) {
  if (value.length < 7 ||
      value.length > 120 ||
      (value.split(RegExp(r'\s+')).length > 6 &&
          RegExp(r'[.!?;:]$').hasMatch(value)) ||
      RegExp(r'^(?:\d+|pagina \d+|questao \d+|caderno \d+)$').hasMatch(value) ||
      RegExp(
        r'^(?:concurso publico|prova|prova objetiva(?: parte (?:i|ii|iii|[123]))?|'
        r'prova discursiva|prova escrita discursiva|instrucoes|'
        r'informacoes gerais|exame nacional do ensino medio|vestibular|edital)'
        r'(?:\s+parte (?:i|ii|iii|[123]))?$',
      ).hasMatch(value)) {
    return false;
  }
  if (RegExp(
    r'^(?:fgv(?: projetos| conhecimento)?|cebraspe|cespe|vunesp|fcc|'
    r'fuvest|comvest|ibfc|fundatec|quadrix|instituto aocp|consulplan)$',
  ).hasMatch(value)) {
    return false;
  }
  if (RegExp(
    r'^caderno\s+(?:[0-9]+|azul|amarelo|branco|rosa|verde|laranja|cinza)'
    r'(?:\s+(?:azul|amarelo|branco|rosa|verde|laranja|cinza))?$',
  ).hasMatch(value)) {
    return false;
  }
  if (RegExp(
    r'\b(?:candidato|recebeu sua folha|abra este caderno|edital|'
    r'confira seus dados|leia atentamente|edital:|questao \d+|'
    r'respostas?|alternativas?|proibicoes|orientacoes continuam validas|'
    r'aguarde a ordem do fiscal|abrir este caderno|retirar se da sala|'
    r'levar o caderno de questoes|horas apos o inicio da prova|'
    r'nas questoes a seguir|nas questoes de lingua|marque para cada item|'
    r'cada um dos itens das provas objetivas|sua prova|tempo|'
    r'nao sera permitido|folha de respostas|eventuais espacos livres|'
    r'questoes objetivas|questoes discursivas|caderno contendo|'
    r'nivel superior|tipo de prova|assembleia legislativ[oa]|estado do maranhao|'
    r'inscricao escola sala lugar na sala)\b',
  ).hasMatch(value)) {
    return false;
  }
  if (RegExp(
    r'^(?:prefeitura municipal(?: de| do| da)?|'
    r'assembleia legislativa(?: do| de| da)?|'
    r'ministerio (?:da|do|de) [a-z ]+|exercito brasileiro|'
    r'marinha do brasil|forca aerea brasileira|'
    r'comando da aeronautica|diretoria de ensino|'
    r'academia da forca aerea|'
    r'escola preparatoria de cadetes (?:do ar|do exercito)|'
    r'escola de especialistas de aeronautica)$',
  ).hasMatch(value)) {
    return false;
  }
  return RegExp(r'[a-z]{3,}').allMatches(value).length >= 2;
}

bool _looksGenericTitle(String value) =>
    !_isInformativeTitle(_normalize(value.replaceAll(RegExp(r'[_-]+'), ' ')));

String _ordinal(String value, {bool feminine = true}) {
  final number = switch (value) {
    'primeira' || 'primeiro' => '1',
    'segunda' || 'segundo' => '2',
    'terceira' || 'terceiro' => '3',
    _ => value,
  };
  final suffix = feminine ? 'ª' : 'º';
  return '$number$suffix';
}

String _capitalize(String value) =>
    value.isEmpty ? value : '${value[0].toUpperCase()}${value.substring(1)}';

String _titleCase(String value) =>
    value.toLowerCase().split(RegExp(r'\s+')).map(_capitalize).join(' ');

String _cleanTitle(String value) => value
    .replaceAll(RegExp(r'^\s*\d+[.)-]\s*'), '')
    .replaceAll(RegExp(r'[_-]+'), ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .replaceAll(
      RegExp(r'\b(c[oó]pia|copy|scan|digitalizado)\b', caseSensitive: false),
      '',
    )
    .trim();
