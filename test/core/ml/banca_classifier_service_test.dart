import 'dart:convert' as convert;

import 'package:flutter_test/flutter_test.dart';
import 'package:prova_social/core/import/banca_evidence.dart' hide MLEvidence;
import 'package:prova_social/core/banca/banca_contracts.dart' show MLEvidence;
import 'package:prova_social/core/ml/banca_classifier_service.dart';
import 'package:prova_social/core/ml/banca_input_window.dart';
import 'package:prova_social/core/ml/linear_classifier.dart';

void main() {
  group('BancaClassifierService — carregamento lazy, timeout e fallback', () {
    LinearClassifierModel buildModel() {
      return LinearClassifierModel(
        // weights[row-major]: 2 classes x 2 features
        weights: [0.5, -0.2, -0.1, 0.4],
        bias: [0.1, -0.05],
        vocabulary: {'w:a': 0, 'w:b': 1},
        labels: ['CEBRASPE', 'FGV'],
        wordNgramMin: 1,
        wordNgramMax: 1,
        charNgramMin: 3,
        charNgramMax: 3,
        classThresholds: {'CEBRASPE': 0.85},
        topClassMarginThreshold: 0.10,
        calibrationStatus: {'CEBRASPE': CalibrationStatus.calibrated},
        marginBasis: MarginBasis.multiclassProbability,
        modelVersion: 'v1',
        preprocessingVersion: '1.0',
        registryVersion: 'v1',
      );
    }

    String modelJson() {
      return convert.jsonEncode(buildModel().toJson());
    }

    test('estado inicial: idle, não carregado', () {
      final service = BancaClassifierService();
      expect(service.isLoaded, isFalse);
      expect(service.loadState, ClassifierLoadState.idle);
      service.dispose();
    });

    test('carregamento bem-sucedido e reutilização', () async {
      final service = BancaClassifierService();
      final json = modelJson();

      final c1 = await service.loadModel(jsonString: json);
      expect(service.isLoaded, isTrue);
      expect(service.loadState, ClassifierLoadState.loaded);

      final c2 = await service.loadModel(jsonString: json);
      expect(identical(c1, c2), isTrue); // mesma instância reutilizada

      service.dispose();
    });

    test('inferência após carregamento produz MLEvidence', () async {
      final service = BancaClassifierService();
      await service.loadModel(jsonString: modelJson());

      final window = BancaInputWindowBuilder(
        maxPages: 5,
        maxChars: 5000,
      ).build(['a b']);

      final evidence = await service.predict(requestId: 'req1', window: window);

      expect(evidence, isA<MLEvidence>());
      expect(evidence.predictedBancaId, isNotNull);
      expect(evidence.rawScores.length, 2);

      service.dispose();
    });

    test('inferência sem carregamento lança StateError', () async {
      final service = BancaClassifierService();
      final window = BancaInputWindowBuilder(
        maxPages: 5,
        maxChars: 5000,
      ).build(['a']);

      expect(
        () => service.predict(requestId: 'req1', window: window),
        throwsA(isA<StateError>()),
      );

      service.dispose();
    });

    test('cancelamento por requisição não afeta outras requisições', () async {
      final service = BancaClassifierService();
      await service.loadModel(jsonString: modelJson());

      final window = BancaInputWindowBuilder(
        maxPages: 5,
        maxChars: 5000,
      ).build(['a b']);

      // Cancelar req1 antes de prever
      service.cancelInference('req1');

      // req2 deve funcionar normalmente
      final evidence = await service.predict(requestId: 'req2', window: window);
      expect(evidence, isA<MLEvidence>());

      service.dispose();
    });

    test('dispose limpa estado', () async {
      final service = BancaClassifierService();
      await service.loadModel(jsonString: modelJson());
      expect(service.isLoaded, isTrue);

      service.dispose();
      expect(service.isLoaded, isFalse);
      expect(service.loadState, ClassifierLoadState.idle);
    });

    test('carregamento concorrente compartilha mesma operação', () async {
      final service = BancaClassifierService();
      final json = modelJson();

      final futures = <Future<LinearClassifier>>[];
      for (var i = 0; i < 5; i++) {
        futures.add(service.loadModel(jsonString: json));
      }
      final results = await Future.wait(futures);

      // Todos retornam a mesma instância
      for (var i = 1; i < results.length; i++) {
        expect(identical(results[0], results[i]), isTrue);
      }

      service.dispose();
    });
  });
}
