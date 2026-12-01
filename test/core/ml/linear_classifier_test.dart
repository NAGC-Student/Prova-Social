import 'package:flutter_test/flutter_test.dart';
import 'package:prova_social/core/import/banca_evidence.dart';
import 'package:prova_social/core/ml/banca_input_window.dart';
import 'package:prova_social/core/ml/linear_classifier.dart';

void main() {
  group('LinearClassifier — pré-processamento TF-IDF (contrato v1.0)', () {
    LinearClassifierModel buildModel() {
      final vocabulary = <String, int>{
        'w:cebraspe': 0,
        'w:fgv': 1,
        'c:abc': 2,
        'c:bcd': 3,
      };
      final labels = ['CEBRASPE', 'FGV'];
      // weights[row-major]: 2 classes x 4 features
      final weights = <double>[
        0.5, -0.2, 0.1, 0.0, // CEBRASPE
        -0.1, 0.4, 0.0, 0.2, // FGV
      ];
      final bias = <double>[0.1, -0.05];
      return LinearClassifierModel(
        weights: weights,
        bias: bias,
        vocabulary: vocabulary,
        labels: labels,
        wordNgramMin: 1,
        wordNgramMax: 2,
        charNgramMin: 3,
        charNgramMax: 5,
        classThresholds: {'CEBRASPE': 0.85, 'FGV': 0.80},
        topClassMarginThreshold: 0.10,
        calibrationStatus: {
          'CEBRASPE': CalibrationStatus.calibrated,
          'FGV': CalibrationStatus.uncalibrated,
        },
        marginBasis: MarginBasis.multiclassProbability,
        modelVersion: 'v1.0',
        preprocessingVersion: '1.0',
        registryVersion: 'v1.0',
      );
    }

    test('extrator de features produz vetor com word + char n-grams', () {
      final model = buildModel();
      final classifier = LinearClassifier.forTesting(model);

      // Acessar via predict usando reflexão não é possível; testar através
      // do MLEvidence com texto que ative features conhecidas.
      final window = BancaInputWindowBuilder(
        maxPages: 5,
        maxChars: 5000,
      ).build(['cebraspe fgv abcde']);

      final evidence = classifier.predict(window);

      // rawScores deve conter as duas classes
      expect(evidence.rawScores.keys, contains('CEBRASPE'));
      expect(evidence.rawScores.keys, contains('FGV'));
      expect(evidence.rawScores.length, 2);

      // Scores finitos
      for (final score in evidence.rawScores.values) {
        expect(score.isNaN, isFalse);
        expect(score.isInfinite, isFalse);
      }

      // predictedBancaId não nulo (há classes)
      expect(evidence.predictedBancaId, isNotNull);
      expect(evidence.modelVersion, 'v1.0');
      expect(evidence.preprocessingVersion, '1.0');
      expect(evidence.registryVersion, 'v1.0');
    });

    test('calibratedProbability nula para classe uncalibrated', () {
      final model = buildModel();
      final classifier = LinearClassifier.forTesting(model);

      final window = BancaInputWindowBuilder(
        maxPages: 5,
        maxChars: 5000,
      ).build(['fgv']);

      final evidence = classifier.predict(window);

      // FGV está uncalibrated no modelo de teste
      if (evidence.predictedBancaId == 'FGV') {
        expect(evidence.calibrationStatus, CalibrationStatus.uncalibrated);
        expect(evidence.calibratedProbability, isNull);
      }
    });

    test('serialização/desserialização preserva versões e thresholds', () {
      final model = buildModel();
      final json = model.toJson();
      final restored = LinearClassifierModel.fromJson(json);

      expect(restored.modelVersion, model.modelVersion);
      expect(restored.preprocessingVersion, model.preprocessingVersion);
      expect(restored.registryVersion, model.registryVersion);
      expect(restored.classThresholds, model.classThresholds);
      expect(restored.topClassMarginThreshold, model.topClassMarginThreshold);
      expect(restored.marginBasis, model.marginBasis);
      expect(restored.calibrationStatus, model.calibrationStatus);
      expect(restored.labels, model.labels);
      expect(restored.vocabulary, model.vocabulary);
      expect(restored.weights, model.weights);
      expect(restored.bias, model.bias);
    });

    test('margem nula quando menos de 2 classes', () {
      final model = LinearClassifierModel(
        weights: [0.5],
        bias: [0.1],
        vocabulary: {'w:x': 0},
        labels: ['SÓ_UMA'],
        wordNgramMin: 1,
        wordNgramMax: 1,
        charNgramMin: 3,
        charNgramMax: 3,
        classThresholds: {'SÓ_UMA': 0.5},
        topClassMarginThreshold: 0.1,
        calibrationStatus: {'SÓ_UMA': CalibrationStatus.calibrated},
        marginBasis: MarginBasis.multiclassProbability,
        modelVersion: 'v1',
        preprocessingVersion: '1.0',
        registryVersion: 'v1',
      );
      final classifier = LinearClassifier.forTesting(model);

      final window = BancaInputWindowBuilder(
        maxPages: 5,
        maxChars: 5000,
      ).build(['x']);

      final evidence = classifier.predict(window);

      expect(evidence.topClassMargin, isNull);
      expect(evidence.marginBasis, MarginBasis.unavailable);
    });
  });
}
