/// Contratos compartilhados do domínio de identificação de bancas.
///
/// Esta biblioteca é independente tanto do módulo de ML quanto do módulo de
/// importação. Serve de contrato comum para:
/// - evidências (regex e ML),
/// - decisão de fusão,
/// - estados e origens de decisão.
/// Qualquer módulo (ML, importação, UI) pode depender dela sem criar
/// dependência circular ou arquitetural invertida.
library;

/// Qualidade da correspondência regex.
enum RegexMatchQuality { exact, partial, none }

/// Estado da decisão final.
enum DecisionState { accepted, needsReview, abstained }

/// Origem da evidência que determinou a decisão.
enum EvidenceSource { ml, regex, fused, conflict, none }

/// Motivo da revisão.
enum ReviewReason {
  weakRegex,
  evidenceConflict,
  insufficientCalibration,
  ambiguousSignature,
}

/// Status de calibração do classificador.
enum CalibrationStatus { calibrated, uncalibrated }

/// Base da margem de decisão.
enum MarginBasis { multiclassProbability, rawDecisionScore, unavailable }

/// Evidência baseada em regex (regras heurísticas).
class RegexEvidence {
  final String bancaId;
  final RegexMatchQuality quality;
  final int page;
  final String matchedText;
  final bool isExclusiveContext; // contexto identificador comprovado
  final bool isStandalone; // linha contém SÓ a assinatura

  const RegexEvidence({
    required this.bancaId,
    required this.quality,
    required this.page,
    required this.matchedText,
    required this.isExclusiveContext,
    required this.isStandalone,
  });

  /// Evidência regex forte: exata + contexto exclusivo + standalone.
  bool get isStrong =>
      quality == RegexMatchQuality.exact && isExclusiveContext && isStandalone;

  /// Evidência regex exclusiva (exata + contexto exclusivo).
  bool get isExclusive =>
      quality == RegexMatchQuality.exact && isExclusiveContext;

  Map<String, Object?> toJson() => {
    'banca_id': bancaId,
    'quality': quality.name,
    'page': page,
    'matched_text': matchedText,
    'is_exclusive_context': isExclusiveContext,
    'is_standalone': isStandalone,
  };

  factory RegexEvidence.fromJson(Map<String, dynamic> json) => RegexEvidence(
    bancaId: json['banca_id'] as String,
    quality: RegexMatchQuality.values.byName(json['quality'] as String),
    page: json['page'] as int,
    matchedText: json['matched_text'] as String,
    isExclusiveContext: json['is_exclusive_context'] as bool,
    isStandalone: json['is_standalone'] as bool,
  );

  @override
  String toString() =>
      'RegexEvidence(bancaId=$bancaId, quality=$quality, page=$page, '
      'exclusiveContext=$isExclusiveContext, standalone=$isStandalone)';
}

/// Evidência produzida pelo classificador ML.
class MLEvidence {
  final String? predictedBancaId;
  final String? secondBancaId;
  final Map<String, double> rawScores;
  final double? calibratedProbability;
  final CalibrationStatus calibrationStatus;
  final double? topClassMargin;
  final MarginBasis marginBasis;
  final String modelVersion;
  final String preprocessingVersion;
  final String registryVersion;

  const MLEvidence({
    this.predictedBancaId,
    this.secondBancaId,
    required this.rawScores,
    this.calibratedProbability,
    required this.calibrationStatus,
    this.topClassMargin,
    required this.marginBasis,
    required this.modelVersion,
    required this.preprocessingVersion,
    required this.registryVersion,
  });

  Map<String, Object?> toJson() => {
    'predicted_banca_id': predictedBancaId,
    'second_banca_id': secondBancaId,
    'raw_scores': rawScores,
    'calibrated_probability': calibratedProbability,
    'calibration_status': calibrationStatus.name,
    'top_class_margin': topClassMargin,
    'margin_basis': marginBasis.name,
    'model_version': modelVersion,
    'preprocessing_version': preprocessingVersion,
    'registry_version': registryVersion,
  };

  factory MLEvidence.fromJson(Map<String, dynamic> json) => MLEvidence(
    predictedBancaId: json['predicted_banca_id'] as String?,
    secondBancaId: json['second_banca_id'] as String?,
    rawScores: (json['raw_scores'] as Map<String, dynamic>).map(
      (k, v) => MapEntry(k, v as double),
    ),
    calibratedProbability: json['calibrated_probability'] as double?,
    calibrationStatus: CalibrationStatus.values.byName(
      json['calibration_status'] as String,
    ),
    topClassMargin: json['top_class_margin'] as double?,
    marginBasis: MarginBasis.values.byName(json['margin_basis'] as String),
    modelVersion: json['model_version'] as String,
    preprocessingVersion: json['preprocessing_version'] as String,
    registryVersion: json['registry_version'] as String,
  );

  @override
  String toString() =>
      'MLEvidence(predictedBancaId=$predictedBancaId, '
      'calibrationStatus=$calibrationStatus, calibratedProbability=$calibratedProbability, '
      'topClassMargin=$topClassMargin, marginBasis=$marginBasis)';
}

/// Decisão final da fusão de evidências.
class BancaDecision {
  final String? bancaId;
  final DecisionState decisionState;
  final EvidenceSource source;
  final RegexEvidence? regexEvidence;
  final MLEvidence? mlEvidence;
  final String policyVersion;
  final ReviewReason? reviewReason;

  const BancaDecision({
    this.bancaId,
    required this.decisionState,
    required this.source,
    this.regexEvidence,
    this.mlEvidence,
    required this.policyVersion,
    this.reviewReason,
  });

  bool get needsReview => decisionState == DecisionState.needsReview;
  bool get isAccepted => decisionState == DecisionState.accepted;
  bool get isAbstained => decisionState == DecisionState.abstained;

  Map<String, Object?> toJson() => {
    'banca_id': bancaId,
    'decision_state': decisionState.name,
    'source': source.name,
    'regex_evidence': regexEvidence?.toJson(),
    'ml_evidence': mlEvidence?.toJson(),
    'policy_version': policyVersion,
    'review_reason': reviewReason?.name,
  };

  factory BancaDecision.fromJson(Map<String, dynamic> json) => BancaDecision(
    bancaId: json['banca_id'] as String?,
    decisionState: DecisionState.values.byName(
      json['decision_state'] as String,
    ),
    source: EvidenceSource.values.byName(json['source'] as String),
    regexEvidence: json['regex_evidence'] != null
        ? RegexEvidence.fromJson(json['regex_evidence'])
        : null,
    mlEvidence: json['ml_evidence'] != null
        ? MLEvidence.fromJson(json['ml_evidence'])
        : null,
    policyVersion: json['policy_version'] as String,
    reviewReason: json['review_reason'] != null
        ? ReviewReason.values.byName(json['review_reason'] as String)
        : null,
  );

  @override
  String toString() =>
      'BancaDecision(bancaId=$bancaId, decisionState=$decisionState, '
      'source=$source, reviewReason=$reviewReason)';
}

/// Thresholds por classe para aceitação automática.
///
/// Os valores devem ser definidos no conjunto de validação, nunca hardcoded
/// como 0.7 default para classes sem calibração.
class ClassThresholds {
  final Map<String, double> thresholds; // bancaId -> probability threshold
  final double topClassMarginThreshold; // margem mínima entre top-2

  const ClassThresholds({
    required this.thresholds,
    required this.topClassMarginThreshold,
  });

  double? thresholdFor(String bancaId) => thresholds[bancaId];

  bool hasCalibratedThreshold(String bancaId) =>
      thresholds.containsKey(bancaId);

  Map<String, Object?> toJson() => {
    'thresholds': thresholds,
    'top_class_margin_threshold': topClassMarginThreshold,
  };

  factory ClassThresholds.fromJson(Map<String, dynamic> json) =>
      ClassThresholds(
        thresholds: (json['thresholds'] as Map<String, dynamic>).map(
          (k, v) => MapEntry(k, v as double),
        ),
        topClassMarginThreshold: json['top_class_margin_threshold'] as double,
      );
}

/// Funções puras de elegibilidade e fusão.
class BancaEvidenceFusion {
  /// Verifica se a evidência regex é forte.
  static bool isRegexStrong(RegexEvidence evidence) =>
      evidence.quality == RegexMatchQuality.exact &&
      evidence.isExclusiveContext &&
      evidence.isStandalone;

  /// Verifica se ML é elegível para aceitação automática.
  ///
  /// Requer: calibração válida + probabilidade ≥ threshold da classe +
  /// margem ≥ topClassMarginThreshold.
  static bool isMlEligibleForAcceptance(
    MLEvidence? ml,
    ClassThresholds thresholds,
  ) {
    if (ml == null) return false;
    if (ml.calibrationStatus != CalibrationStatus.calibrated) return false;
    if (ml.predictedBancaId == null) return false;
    if (ml.calibratedProbability == null) return false;

    final thresh = thresholds.thresholdFor(ml.predictedBancaId!);
    if (thresh == null) return false; // classe sem calibração -> abstenção

    if (ml.calibratedProbability! < thresh) return false;

    // Verificar margem
    if (ml.topClassMargin == null) return false;
    if (ml.marginBasis == MarginBasis.unavailable) return false;
    if (ml.topClassMargin! < thresholds.topClassMarginThreshold) return false;

    return true;
  }

  /// Tabela de decisão completa.
  ///
  /// Estados de entrada:
  ///   Regex: ausente | fraca | forte (regexStrong = exact + exclusiveContext + standalone)
  ///   ML: ausente | não elegível | elegível
  static BancaDecision resolve({
    required RegexEvidence? regexEvidence,
    required MLEvidence? mlEvidence,
    required ClassThresholds classThresholds,
    required String policyVersion,
  }) {
    final regexEv = regexEvidence;
    final mlEv = mlEvidence;

    final regexStrong = regexEv != null && isRegexStrong(regexEv);
    final mlEligible = isMlEligibleForAcceptance(mlEv, classThresholds);

    // 1. Ausente / Ausente
    if (regexEv == null && mlEv == null) {
      return BancaDecision(
        bancaId: null,
        decisionState: DecisionState.abstained,
        source: EvidenceSource.none,
        policyVersion: policyVersion,
      );
    }

    // 2. Só REGEX
    if (regexEv != null && mlEv == null) {
      if (regexStrong) {
        return BancaDecision(
          bancaId: regexEv.bancaId,
          decisionState: DecisionState.accepted,
          source: EvidenceSource.regex,
          regexEvidence: regexEv,
          policyVersion: policyVersion,
        );
      }
      // Regex fraca nunca produz aceitação automática isoladamente
      return BancaDecision(
        bancaId: regexEv.bancaId,
        decisionState: DecisionState.needsReview,
        source: EvidenceSource.regex,
        regexEvidence: regexEv,
        reviewReason: ReviewReason.weakRegex,
        policyVersion: policyVersion,
      );
    }

    // 3. Só ML
    if (regexEv == null && mlEv != null) {
      if (mlEligible) {
        return BancaDecision(
          bancaId: mlEv.predictedBancaId,
          decisionState: DecisionState.accepted,
          source: EvidenceSource.ml,
          mlEvidence: mlEv,
          policyVersion: policyVersion,
        );
      }
      return BancaDecision(
        bancaId: null,
        decisionState: DecisionState.abstained,
        source: EvidenceSource.none,
        mlEvidence: mlEv,
        policyVersion: policyVersion,
      );
    }

    // 4. AMBOS existem
    if (regexEv != null && mlEv != null) {
      final sameBanca = regexEv.bancaId == mlEv.predictedBancaId;

      if (sameBanca) {
        // CONCORDAM
        if (mlEligible) {
          return BancaDecision(
            bancaId: mlEv.predictedBancaId,
            decisionState: DecisionState.accepted,
            source: EvidenceSource.fused,
            regexEvidence: regexEv,
            mlEvidence: mlEv,
            policyVersion: policyVersion,
          );
        }
        if (regexStrong) {
          return BancaDecision(
            bancaId: regexEv.bancaId,
            decisionState: DecisionState.accepted,
            source: EvidenceSource.regex,
            regexEvidence: regexEv,
            mlEvidence: mlEv,
            policyVersion: policyVersion,
          );
        }
        return BancaDecision(
          bancaId: null,
          decisionState: DecisionState.needsReview,
          source: EvidenceSource.conflict,
          regexEvidence: regexEv,
          mlEvidence: mlEv,
          reviewReason: ReviewReason.evidenceConflict,
          policyVersion: policyVersion,
        );
      } else {
        // DISCORDAM
        if (mlEligible) {
          return BancaDecision(
            bancaId: null,
            decisionState: DecisionState.needsReview,
            source: EvidenceSource.conflict,
            regexEvidence: regexEv,
            mlEvidence: mlEv,
            reviewReason: ReviewReason.evidenceConflict,
            policyVersion: policyVersion,
          );
        }
        if (regexStrong) {
          // Regex forte pode vencer ML não elegível, inclusive quando discordam.
          return BancaDecision(
            bancaId: regexEv.bancaId,
            decisionState: DecisionState.accepted,
            source: EvidenceSource.regex,
            regexEvidence: regexEv,
            mlEvidence: mlEv,
            policyVersion: policyVersion,
          );
        }
        // Regex fraca + ML não elegível + discordam -> revisão
        return BancaDecision(
          bancaId: null,
          decisionState: DecisionState.needsReview,
          source: EvidenceSource.conflict,
          regexEvidence: regexEv,
          mlEvidence: mlEv,
          reviewReason: ReviewReason.evidenceConflict,
          policyVersion: policyVersion,
        );
      }
    }

    // Nenhum (fallback)
    return BancaDecision(
      bancaId: null,
      decisionState: DecisionState.abstained,
      source: EvidenceSource.none,
      policyVersion: policyVersion,
    );
  }
}
