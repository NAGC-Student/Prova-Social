import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../domain/models/exam.dart';
import '../import/question_parser.dart';

/// Identidade canônica da revisão de conteúdo de uma prova.
///
/// O hash cobre a posição, o enunciado, as alternativas, o gabarito, o tópico
/// e o formato. Conteúdo de correção discursiva também invalida a versão.
///
/// A posição faz parte do hash porque as respostas do rascunho são posicionais:
/// reordenar questões invalida a tentativa mesmo que o conjunto seja o mesmo.
abstract final class ContentVersion {
  static String ofQuestions(List<Question> questions) => _digest([
    for (var position = 0; position < questions.length; position++)
      {
        'position': position,
        'statement': questions[position].statement.trim(),
        'options': [
          for (final option in questions[position].options) option.trim(),
        ],
        'correctIndex': questions[position].correctIndex,
        'topic': _normalizeTopic(questions[position].topic),
        if (questions[position].isDiscursive) ...{
          'type': questions[position].type.name,
          'explanation': questions[position].explanation,
          'expectedAnswer': questions[position].expectedAnswer,
          'rubric': questions[position].rubric,
        },
      },
  ]);

  static String ofImportedQuestions(List<ImportedQuestion> questions) =>
      _digest([
        for (var position = 0; position < questions.length; position++)
          {
            'position': position,
            'statement': questions[position].statement.trim(),
            'options': [
              for (final option in questions[position].options) option.trim(),
            ],
            'correctIndex': questions[position].correctIndex,
            'topic': _normalizeTopic(questions[position].topic),
            'format': questions[position].format.name,
            if (questions[position].format == QuestionFormat.openEnded) ...{
              'explanation': questions[position].explanation,
              'expectedAnswer': questions[position].expectedAnswer,
              'rubric': questions[position].rubric,
            },
          },
      ]);

  static String _digest(List<Map<String, Object?>> payload) =>
      sha256.convert(utf8.encode(jsonEncode(payload))).toString();

  static String _normalizeTopic(String? topic) {
    final normalized = topic?.trim() ?? '';
    return normalized.isEmpty ? 'Geral' : normalized;
  }
}
