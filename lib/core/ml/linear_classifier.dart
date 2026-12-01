/// Classificador linear (TF-IDF + Logistic Regression) para identificação de bancas.
///
/// Implementação pura Dart, sem dependências nativas. O modelo é carregado
/// a partir de pesos exportados (JSON) e executa inferência localmente.
library;

import 'dart:convert';
import 'dart:math' as math;

import 'banca_input_window.dart';
import '../banca/banca_contracts.dart';

/// Modelo do classificador linear (pesos + vocabulário + metadados).
class LinearClassifierModel {
  final List<double> weights;
  final List<double> bias;
  final Map<String, int> vocabulary;
  final List<String> labels;
  final int wordNgramMin;
  final int wordNgramMax;
  final int charNgramMin;
  final int charNgramMax;
  final Map<String, double> classThresholds;
  final double topClassMarginThreshold;
  final Map<String, CalibrationStatus> calibrationStatus;
  final MarginBasis marginBasis;
  final String modelVersion;
  final String preprocessingVersion;
  final String registryVersion;

  const LinearClassifierModel({
    required this.weights,
    required this.bias,
    required this.vocabulary,
    required this.labels,
    required this.wordNgramMin,
    required this.wordNgramMax,
    required this.charNgramMin,
    required this.charNgramMax,
    required this.classThresholds,
    required this.topClassMarginThreshold,
    required this.calibrationStatus,
    required this.marginBasis,
    required this.modelVersion,
    required this.preprocessingVersion,
    required this.registryVersion,
  });

  int get numClasses => labels.length;
  int get numFeatures => vocabulary.length;

  Map<String, Object?> toJson() => {
    'weights': weights,
    'bias': bias,
    'vocabulary': vocabulary,
    'labels': labels,
    'word_ngram_min': wordNgramMin,
    'word_ngram_max': wordNgramMax,
    'char_ngram_min': charNgramMin,
    'char_ngram_max': charNgramMax,
    'class_thresholds': classThresholds,
    'top_class_margin_threshold': topClassMarginThreshold,
    'calibration_status': calibrationStatus.map((k, v) => MapEntry(k, v.name)),
    'margin_basis': marginBasis.name,
    'model_version': modelVersion,
    'preprocessing_version': preprocessingVersion,
    'registry_version': registryVersion,
  };

  factory LinearClassifierModel.fromJson(Map<String, dynamic> json) =>
      LinearClassifierModel(
        weights: (json['weights'] as List).cast<double>(),
        bias: (json['bias'] as List).cast<double>(),
        vocabulary: (json['vocabulary'] as Map<String, dynamic>).map(
          (k, v) => MapEntry(k, v as int),
        ),
        labels: (json['labels'] as List).cast<String>(),
        wordNgramMin: json['word_ngram_min'] as int,
        wordNgramMax: json['word_ngram_max'] as int,
        charNgramMin: json['char_ngram_min'] as int,
        charNgramMax: json['char_ngram_max'] as int,
        classThresholds: (json['class_thresholds'] as Map<String, dynamic>).map(
          (k, v) => MapEntry(k, v as double),
        ),
        topClassMarginThreshold: json['top_class_margin_threshold'] as double,
        calibrationStatus: (json['calibration_status'] as Map<String, dynamic>)
            .map((k, v) => MapEntry(k, CalibrationStatus.values.byName(v))),
        marginBasis: MarginBasis.values.byName(json['margin_basis'] as String),
        modelVersion: json['model_version'] as String,
        preprocessingVersion: json['preprocessing_version'] as String,
        registryVersion: json['registry_version'] as String,
      );

  @override
  String toString() =>
      'LinearClassifierModel(classes=${labels.length}, features=${vocabulary.length}, version=$modelVersion)';
}

/// Classificador linear (TF-IDF + Logistic Regression) para identificação de bancas.
class LinearClassifier {
  LinearClassifier._(this._model);

  /// Construtor para testes (injeção direta de modelo).
  LinearClassifier.forTesting(this._model);

  final LinearClassifierModel _model;

  static Future<LinearClassifier> loadFromJson(String jsonString) async {
    final map = json.decode(jsonString) as Map<String, dynamic>;
    final model = LinearClassifierModel.fromJson(map);
    return LinearClassifier._(model);
  }

  static Future<LinearClassifier> loadFromAsset(String assetPath) async {
    throw UnimplementedError('Use loadFromJson com o conteúdo do asset');
  }

  MLEvidence predict(BancaInputWindow window) {
    final features = _extractFeatures(window.text);
    final scores = _computeScores(features);

    // Encontrar top-2 classes
    final scoredLabels = <_ScoredLabel>[];
    for (var i = 0; i < _model.labels.length; i++) {
      scoredLabels.add(_ScoredLabel(_model.labels[i], scores[i]));
    }
    scoredLabels.sort((a, b) => b.score.compareTo(a.score));

    // Probabilidades via softmax
    final probs = _softmax(scores);
    final probMap = <String, double>{};
    for (var i = 0; i < _model.labels.length; i++) {
      probMap[_model.labels[i]] = probs[i];
    }

    final predictedLabel = probMap.keys.isNotEmpty
        ? probMap.entries.reduce((a, b) => a.value > b.value ? a : b).key
        : null;
    final secondLabel = scoredLabels.length > 1 ? scoredLabels[1].label : null;

    // Margem entre top-2
    double? margin;
    MarginBasis marginBasis = MarginBasis.unavailable;
    if (scoredLabels.length >= 2) {
      final probsSorted = probMap.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      if (probsSorted.length >= 2) {
        margin = probsSorted[0].value - probsSorted[1].value;
        marginBasis = MarginBasis.multiclassProbability;
      }
    }

    // Status de calibração da classe predita
    final calibrationStatus = _calibrationStatusFor(predictedLabel!);

    // Probabilidade calibrada (apenas se calibrado)
    final double? calibratedProb =
        (calibrationStatus == CalibrationStatus.calibrated)
        ? probMap[predictedLabel]
        : null;

    return MLEvidence(
      predictedBancaId: predictedLabel,
      secondBancaId: secondLabel,
      rawScores: _model.labels.asMap().map(
        (i, label) => MapEntry(label, scores[i]),
      ),
      calibratedProbability: calibratedProb,
      calibrationStatus: calibrationStatus,
      topClassMargin: _model.marginBasis == MarginBasis.multiclassProbability
          ? margin
          : null,
      marginBasis: marginBasis,
      modelVersion: _model.modelVersion,
      preprocessingVersion: _model.preprocessingVersion,
      registryVersion: _model.registryVersion,
    );
  }

  CalibrationStatus _calibrationStatusFor(String label) {
    return _model.calibrationStatus[label] ?? CalibrationStatus.uncalibrated;
  }

  /// Extrai features TF-IDF do texto.
  List<double> _extractFeatures(String text) {
    final features = List<double>.filled(_model.vocabulary.length, 0.0);

    // Word n-grams (1-2)
    final words = text
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    for (var n = 1; n <= 2; n++) {
      for (var i = 0; i <= words.length - n; i++) {
        final ngram = words.skip(i).take(n).join(' ');
        final idx = _model.vocabulary['w:$ngram'];
        if (idx != null) {
          features[idx] += 1.0;
        }
      }
    }

    // Char n-grams (3-5)
    final chars = text.replaceAll(RegExp(r'\s+'), '');
    for (var n = 3; n <= 5; n++) {
      for (var i = 0; i <= chars.length - n; i++) {
        final ngram = chars.substring(i, i + n);
        final key = 'c:$ngram';
        final idx = _model.vocabulary[key];
        if (idx != null) {
          features[idx] += 1.0;
        }
      }
    }

    // Normalização L2
    final norm = math.sqrt(features.map((v) => v * v).reduce((a, b) => a + b));
    if (norm > 0) {
      for (var i = 0; i < features.length; i++) {
        features[i] /= norm;
      }
    }

    return features;
  }

  List<double> _computeScores(List<double> features) {
    final scores = List<double>.filled(_model.numClasses, 0.0);
    for (var c = 0; c < _model.numClasses; c++) {
      double sum = _model.bias[c];
      final weightOffset = c * _model.numFeatures;
      for (var f = 0; f < _model.numFeatures; f++) {
        sum += features[f] * _model.weights[weightOffset + f];
      }
      scores[c] = sum;
    }
    return scores;
  }

  List<double> _softmax(List<double> scores) {
    final maxScore = scores.reduce(math.max);
    final exps = scores.map((s) => math.exp(s - maxScore)).toList();
    final sum = exps.reduce((a, b) => a + b);
    return exps.map((e) => e / sum).toList();
  }
}

class _ScoredLabel {
  final String label;
  final double score;
  _ScoredLabel(this.label, this.score);
}
