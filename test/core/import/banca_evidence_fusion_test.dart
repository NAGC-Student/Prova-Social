import 'package:flutter_test/flutter_test.dart';
import 'package:prova_social/core/import/banca_evidence.dart';

void main() {
  group('BancaEvidenceFusion — funções puras de elegibilidade', () {
    final thresholds = ClassThresholds(
      thresholds: {'CEBRASPE': 0.85, 'FUVEST': 0.80},
      topClassMarginThreshold: 0.10,
    );

    test('isMlEligibleForAcceptance retorna false para ML nulo', () {
      expect(
        BancaEvidenceFusion.isMlEligibleForAcceptance(null, thresholds),
        isFalse,
      );
    });

    test('isMlEligibleForAcceptance retorna false para ML não calibrado', () {
      final ml = MLEvidence(
        predictedBancaId: 'CEBRASPE',
        rawScores: {'CEBRASPE': 1.0, 'FUVEST': 0.0},
        calibrationStatus: CalibrationStatus.uncalibrated,
        marginBasis: MarginBasis.multiclassProbability,
        modelVersion: 'v1',
        preprocessingVersion: 'v1',
        registryVersion: 'v1',
      );
      expect(
        BancaEvidenceFusion.isMlEligibleForAcceptance(ml, thresholds),
        isFalse,
      );
    });

    test(
      'isMlEligibleForAcceptance retorna false para classe sem threshold',
      () {
        final ml = MLEvidence(
          predictedBancaId: 'DESCONHECIDA',
          rawScores: {'DESCONHECIDA': 1.0},
          calibratedProbability: 0.99,
          calibrationStatus: CalibrationStatus.calibrated,
          topClassMargin: 0.5,
          marginBasis: MarginBasis.multiclassProbability,
          modelVersion: 'v1',
          preprocessingVersion: 'v1',
          registryVersion: 'v1',
        );
        expect(
          BancaEvidenceFusion.isMlEligibleForAcceptance(ml, thresholds),
          isFalse,
        );
      },
    );

    test('isMlEligibleForAcceptance retorna false para probabilidade abaixo do threshold', () {
      final ml = MLEvidence(
        predictedBancaId: 'CEBRASPE',
        rawScores: {'CEBRASPE': 1.0},
        calibratedProbability: 0.5,
        calibrationStatus: CalibrationStatus.calibrated,
        topClassMargin: 0.5,
        marginBasis: MarginBasis.multiclassProbability,
        modelVersion: 'v1',
        preprocessingVersion: 'v1',
        registryVersion: 'v1',
      );
      expect(
        BancaEvidenceFusion.isMlEligibleForAcceptance(ml, thresholds),
        isFalse,
      );
    });

    test(
      'isMlEligibleForAcceptance retorna false para margem abaixo do threshold',
      () {
        final ml = MLEvidence(
          predictedBancaId: 'CEBRASPE',
          rawScores: {'CEBRASPE': 1.0},
          calibratedProbability: 0.9,
          calibrationStatus: CalibrationStatus.calibrated,
          topClassMargin: 0.05,
          marginBasis: MarginBasis.multiclassProbability,
          modelVersion: 'v1',
          preprocessingVersion: 'v1',
          registryVersion: 'v1',
        );
        expect(
          BancaEvidenceFusion.isMlEligibleForAcceptance(ml, thresholds),
          isFalse,
        );
      },
    );

    test('isMlEligibleForAcceptance retorna true quando todos os requisitos atendidos', () {
      final ml = MLEvidence(
        predictedBancaId: 'CEBRASPE',
        rawScores: {'CEBRASPE': 1.0, 'FUVEST': 0.0},
        calibratedProbability: 0.9,
        calibrationStatus: CalibrationStatus.calibrated,
        topClassMargin: 0.2,
        marginBasis: MarginBasis.multiclassProbability,
        modelVersion: 'v1',
        preprocessingVersion: 'v1',
        registryVersion: 'v1',
      );
      expect(
        BancaEvidenceFusion.isMlEligibleForAcceptance(ml, thresholds),
        isTrue,
      );
    });

    test('isRegexStrong exige exact + exclusive + standalone', () {
      final strong = RegexEvidence(
        bancaId: 'CEBRASPE',
        quality: RegexMatchQuality.exact,
        page: 1,
        matchedText: 'CEBRASPE',
        isExclusiveContext: true,
        isStandalone: true,
      );
      expect(BancaEvidenceFusion.isRegexStrong(strong), isTrue);

      final notStandalone = RegexEvidence(
        bancaId: 'CEBRASPE',
        quality: RegexMatchQuality.exact,
        page: 1,
        matchedText: 'CEBRASPE',
        isExclusiveContext: true,
        isStandalone: false,
      );
      expect(BancaEvidenceFusion.isRegexStrong(notStandalone), isFalse);

      final notExact = RegexEvidence(
        bancaId: 'CEBRASPE',
        quality: RegexMatchQuality.partial,
        page: 1,
        matchedText: 'CEBRASPE',
        isExclusiveContext: true,
        isStandalone: true,
      );
      expect(BancaEvidenceFusion.isRegexStrong(notExact), isFalse);
    });
  });

  group('BancaEvidenceFusion — tabela de decisão exaustiva', () {
    final thresholds = ClassThresholds(
      thresholds: {'CEBRASPE': 0.85, 'FUVEST': 0.80},
      topClassMarginThreshold: 0.10,
    );
    const policy = '1.0';

    RegexEvidence strongRegex(String banca) => RegexEvidence(
      bancaId: banca,
      quality: RegexMatchQuality.exact,
      page: 1,
      matchedText: banca,
      isExclusiveContext: true,
      isStandalone: true,
    );

    RegexEvidence weakRegex(String banca) => RegexEvidence(
      bancaId: banca,
      quality: RegexMatchQuality.partial,
      page: 1,
      matchedText: banca,
      isExclusiveContext: false,
      isStandalone: false,
    );

    MLEvidence mlEligible(String banca) => MLEvidence(
      predictedBancaId: banca,
      rawScores: {banca: 1.0},
      calibratedProbability: 0.9,
      calibrationStatus: CalibrationStatus.calibrated,
      topClassMargin: 0.2,
      marginBasis: MarginBasis.multiclassProbability,
      modelVersion: 'v1',
      preprocessingVersion: 'v1',
      registryVersion: 'v1',
    );

    MLEvidence mlNotEligible(String banca) => MLEvidence(
      predictedBancaId: banca,
      rawScores: {banca: 1.0},
      calibratedProbability: 0.5,
      calibrationStatus: CalibrationStatus.calibrated,
      topClassMargin: 0.05,
      marginBasis: MarginBasis.multiclassProbability,
      modelVersion: 'v1',
      preprocessingVersion: 'v1',
      registryVersion: 'v1',
    );

    test('ausente/ausente -> abstained, source none', () {
      final d = BancaEvidenceFusion.resolve(
        regexEvidence: null,
        mlEvidence: null,
        classThresholds: thresholds,
        policyVersion: policy,
      );
      expect(d.decisionState, DecisionState.abstained);
      expect(d.source, EvidenceSource.none);
      expect(d.bancaId, isNull);
      expect(d.reviewReason, isNull);
    });

    test('só regex forte -> accepted, source regex', () {
      final d = BancaEvidenceFusion.resolve(
        regexEvidence: strongRegex('CEBRASPE'),
        mlEvidence: null,
        classThresholds: thresholds,
        policyVersion: policy,
      );
      expect(d.decisionState, DecisionState.accepted);
      expect(d.source, EvidenceSource.regex);
      expect(d.bancaId, 'CEBRASPE');
    });

    test('só regex fraca -> needsReview, source regex, weakRegex', () {
      final d = BancaEvidenceFusion.resolve(
        regexEvidence: weakRegex('CEBRASPE'),
        mlEvidence: null,
        classThresholds: thresholds,
        policyVersion: policy,
      );
      expect(d.decisionState, DecisionState.needsReview);
      expect(d.source, EvidenceSource.regex);
      expect(d.bancaId, 'CEBRASPE');
      expect(d.reviewReason, ReviewReason.weakRegex);
    });

    test('só ML elegível -> accepted, source ml', () {
      final d = BancaEvidenceFusion.resolve(
        regexEvidence: null,
        mlEvidence: mlEligible('CEBRASPE'),
        classThresholds: thresholds,
        policyVersion: policy,
      );
      expect(d.decisionState, DecisionState.accepted);
      expect(d.source, EvidenceSource.ml);
      expect(d.bancaId, 'CEBRASPE');
    });

    test('só ML não elegível -> abstained, source none', () {
      final d = BancaEvidenceFusion.resolve(
        regexEvidence: null,
        mlEvidence: mlNotEligible('CEBRASPE'),
        classThresholds: thresholds,
        policyVersion: policy,
      );
      expect(d.decisionState, DecisionState.abstained);
      expect(d.source, EvidenceSource.none);
      expect(d.bancaId, isNull);
    });

    test('ambos elegíveis e concordam -> accepted, source fused', () {
      final d = BancaEvidenceFusion.resolve(
        regexEvidence: strongRegex('CEBRASPE'),
        mlEvidence: mlEligible('CEBRASPE'),
        classThresholds: thresholds,
        policyVersion: policy,
      );
      expect(d.decisionState, DecisionState.accepted);
      expect(d.source, EvidenceSource.fused);
      expect(d.bancaId, 'CEBRASPE');
    });

    test('ambos, regex forte + ML não elegível, concordam -> accepted, source regex', () {
      final d = BancaEvidenceFusion.resolve(
        regexEvidence: strongRegex('CEBRASPE'),
        mlEvidence: mlNotEligible('CEBRASPE'),
        classThresholds: thresholds,
        policyVersion: policy,
      );
      expect(d.decisionState, DecisionState.accepted);
      expect(d.source, EvidenceSource.regex);
      expect(d.bancaId, 'CEBRASPE');
    });

    test('ambos, ML não elegível + regex fraca, concordam -> needsReview, conflict', () {
      final d = BancaEvidenceFusion.resolve(
        regexEvidence: weakRegex('CEBRASPE'),
        mlEvidence: mlNotEligible('CEBRASPE'),
        classThresholds: thresholds,
        policyVersion: policy,
      );
      expect(d.decisionState, DecisionState.needsReview);
      expect(d.source, EvidenceSource.conflict);
      expect(d.reviewReason, ReviewReason.evidenceConflict);
    });

    test('discordam, ML elegível -> needsReview, conflict', () {
      final d = BancaEvidenceFusion.resolve(
        regexEvidence: weakRegex('CEBRASPE'),
        mlEvidence: mlEligible('FUVEST'),
        classThresholds: thresholds,
        policyVersion: policy,
      );
      expect(d.decisionState, DecisionState.needsReview);
      expect(d.source, EvidenceSource.conflict);
      expect(d.reviewReason, ReviewReason.evidenceConflict);
    });

    test(
      'discordam, regex forte vence ML não elegível -> accepted, source regex',
      () {
        final d = BancaEvidenceFusion.resolve(
          regexEvidence: strongRegex('CEBRASPE'),
          mlEvidence: mlNotEligible('FUVEST'),
          classThresholds: thresholds,
          policyVersion: policy,
        );
        expect(d.decisionState, DecisionState.accepted);
        expect(d.source, EvidenceSource.regex);
        expect(d.bancaId, 'CEBRASPE');
      },
    );

    test(
      'discordam, regex fraca + ML não elegível -> needsReview, conflict',
      () {
        final d = BancaEvidenceFusion.resolve(
          regexEvidence: weakRegex('CEBRASPE'),
          mlEvidence: mlNotEligible('FUVEST'),
          classThresholds: thresholds,
          policyVersion: policy,
        );
        expect(d.decisionState, DecisionState.needsReview);
        expect(d.source, EvidenceSource.conflict);
        expect(d.bancaId, isNull);
      },
    );
  });

  group('BancaDecision — invariantes', () {
    test('accepted requer bancaId não nulo', () {
      final d = BancaDecision(
        bancaId: 'CEBRASPE',
        decisionState: DecisionState.accepted,
        source: EvidenceSource.ml,
        policyVersion: '1.0',
      );
      expect(d.bancaId, isNotNull);
      expect(d.isAccepted, isTrue);
    });

    test('abstained requer bancaId nulo', () {
      final d = BancaDecision(
        bancaId: null,
        decisionState: DecisionState.abstained,
        source: EvidenceSource.none,
        policyVersion: '1.0',
      );
      expect(d.bancaId, isNull);
      expect(d.isAbstained, isTrue);
    });

    test('source == conflict => decisionState == needsReview', () {
      final d = BancaDecision(
        bancaId: null,
        decisionState: DecisionState.needsReview,
        source: EvidenceSource.conflict,
        reviewReason: ReviewReason.evidenceConflict,
        policyVersion: '1.0',
      );
      expect(d.source, EvidenceSource.conflict);
      expect(d.decisionState, DecisionState.needsReview);
    });

    test('source == none => decisionState == abstained', () {
      final d = BancaDecision(
        bancaId: null,
        decisionState: DecisionState.abstained,
        source: EvidenceSource.none,
        policyVersion: '1.0',
      );
      expect(d.source, EvidenceSource.none);
      expect(d.decisionState, DecisionState.abstained);
    });
  });
}
