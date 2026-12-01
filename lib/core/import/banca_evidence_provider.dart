/// Provider de evidências para decisão de banca (desacoplamento).
library;

import 'banca_evidence.dart';
import 'exam_metadata_suggester.dart';
import '../ml/linear_classifier.dart' as ml;
import '../ml/banca_input_window.dart';
import '../banca/banca_contracts.dart' as contracts;

/// Interface para provedores de evidência.
abstract class BancaEvidenceProvider {
  /// Obtém evidência regex a partir do texto das páginas.
  Future<RegexEvidence?> getRegexEvidence(List<String> pages);

  /// Obtém evidência ML a partir do texto.
  Future<contracts.MLEvidence?> getMLEvidence(String text);
}

/// Provedor de evidência regex (usa ExamMetadataSuggester interno).
class RegexEvidenceProvider implements BancaEvidenceProvider {
  final ExamMetadataSuggester _suggester;

  RegexEvidenceProvider(this._suggester);

  @override
  Future<RegexEvidence?> getRegexEvidence(List<String> pages) async {
    // Usar o sugeridor existente para encontrar assinaturas
    final suggestion = _suggester.suggestExamMetadata(
      fileName: '',
      firstPageText: pages.isNotEmpty ? pages[0] : '',
      pages: pages.length > 1 ? pages.sublist(1) : null,
    );

    if (suggestion.board == null) return null;

    // Determinar qualidade e contexto
    final match = _findSignatureWithContext(pages, suggestion.board!);
    if (match == null) return null;

    return RegexEvidence(
      bancaId: match.bancaId,
      quality: match.quality,
      page: match.page,
      matchedText: match.matchedText,
      isExclusiveContext: match.isExclusiveContext,
      isStandalone: match.isStandalone,
    );
  }

  @override
  Future<contracts.MLEvidence?> getMLEvidence(String text) async => null;

  /// Encontra assinatura com análise de contexto.
  _SignatureMatch? _findSignatureWithContext(List<String> pages, String banca) {
    // Implementação simplificada - usar lógica existente do ExamMetadataSuggester
    // e adicionar análise de contexto (posição, região, standalone)
    // Por enquanto retorna null - implementação completa depois
    return null;
  }
}

/// Estrutura auxiliar para match com contexto.
class _SignatureMatch {
  final String bancaId;
  final RegexMatchQuality quality;
  final int page;
  final String matchedText;
  final bool isExclusiveContext;
  final bool isStandalone;

  _SignatureMatch({
    required this.bancaId,
    required this.quality,
    required this.page,
    required this.matchedText,
    required this.isExclusiveContext,
    required this.isStandalone,
  });
}

/// Provedor de evidência ML local.
class LocalMLEvidenceProvider implements BancaEvidenceProvider {
  final ml.LinearClassifier _classifier;

  LocalMLEvidenceProvider(this._classifier);

  @override
  Future<RegexEvidence?> getRegexEvidence(List<String> pages) async => null;

  @override
  Future<contracts.MLEvidence?> getMLEvidence(String text) async {
    // Usar LinearClassifier se disponível
    return _classifier.predict(
      BancaInputWindowBuilder(maxPages: 5, maxChars: 5000).build([text]),
    );
  }
}

/// Provider composto que agrega regex + ML.
class CompositeBancaEvidenceProvider implements BancaEvidenceProvider {
  final RegexEvidenceProvider _regexProvider;
  final LocalMLEvidenceProvider _mlProvider;

  CompositeBancaEvidenceProvider({
    required this._regexProvider,
    required this._mlProvider,
  });

  @override
  Future<RegexEvidence?> getRegexEvidence(List<String> pages) async =>
      _regexProvider.getRegexEvidence(pages);

  @override
  Future<contracts.MLEvidence?> getMLEvidence(String text) async =>
      _mlProvider.getMLEvidence(text);
}
