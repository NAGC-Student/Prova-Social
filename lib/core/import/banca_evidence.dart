/// Evidências e fusão para decisão de banca no importador.
///
/// Este módulo depende dos contratos compartilhados em
/// `lib/core/banca/banca_contracts.dart` (ML-evidence, regex-evidence,
/// decisão de fusão, estados e origens). Não redefine tipos aqui para evitar
/// duplicação e dependência arquitetural invertida entre ML e importação.
library;

/// Re-exporta os contratos para conveniência de quem importa este módulo.
export 'package:prova_social/core/banca/banca_contracts.dart'
    show
        RegexEvidence,
        MLEvidence,
        BancaDecision,
        ClassThresholds,
        BancaEvidenceFusion,
        RegexMatchQuality,
        DecisionState,
        EvidenceSource,
        ReviewReason,
        CalibrationStatus,
        MarginBasis;
