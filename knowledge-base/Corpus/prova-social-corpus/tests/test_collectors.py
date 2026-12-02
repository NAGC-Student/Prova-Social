from __future__ import annotations

from prova_social_corpus.collectors.base import BaseCollector
from prova_social_corpus.collectors.cebraspe import _classify
from prova_social_corpus.collectors.fgv import year_from_slug
from prova_social_corpus.collectors.inep import EXCLUDE_MARKERS
from prova_social_corpus.models import DocumentRef


def _ref(group: str, kind: str, suffix: str) -> DocumentRef:
    return DocumentRef(
        source_id="teste",
        banca="Teste",
        url=f"https://example.test/{suffix}.pdf",
        title=suffix,
        external_id=suffix,
        document_type=kind,  # type: ignore[arg-type]
        group_id=group,
    )


def test_balanced_order_prefers_prova_and_round_robins_groups() -> None:
    refs = [
        _ref("g1", "gabarito", "g1-key"),
        _ref("g1", "prova", "g1-exam"),
        _ref("g2", "gabarito", "g2-key"),
        _ref("g2", "prova", "g2-exam"),
        _ref("g1", "prova", "g1-exam-2"),
    ]
    ordered = BaseCollector._balanced(None, refs)  # type: ignore[arg-type]
    assert [ref.external_id for ref in ordered] == [
        "g1-exam",
        "g2-exam",
        "g1-exam-2",
        "g2-key",
        "g1-key",
    ]


def test_balanced_order_keeps_source_order_for_unique_groups() -> None:
    refs = [_ref("a", "prova", "a"), _ref("b", "gabarito", "b"), _ref("c", "prova", "c")]
    ordered = BaseCollector._balanced(None, refs)  # type: ignore[arg-type]
    assert [ref.external_id for ref in ordered] == ["a", "b", "c"]


def test_cebraspe_classification_excludes_answer_standards_and_accessibility() -> None:
    assert _classify("GABARITO DEFINITIVO", "GAB.pdf") == "gabarito"
    assert _classify("PROVA OBJETIVA - CARGO 1", "PROVA.pdf") == "prova"
    assert _classify("PADRÃO DEFINITIVO DE RESPOSTA – PROVA DISCURSIVA", "PADRAO.pdf") is None
    assert _classify("PROVA ADAPTADA", "PROVA_ADAPTADA.pdf") is None
    assert _classify("PROVA SUPERAMPLIADA", "PROVA_SUPERAMPLIADA.pdf") is None
    assert _classify("RESULTADO FINAL", "RESULTADO.pdf") is None


def test_fgv_year_from_slug() -> None:
    assert year_from_slug("pms2026") == 2026
    assert year_from_slug("alema23") == 2023
    assert year_from_slug("concurso-sem-ano") is None


def test_inep_excludes_accessibility_variants() -> None:
    markers = set(EXCLUDE_MARKERS)
    assert {"_ledor", "_eletronica", "superampliada", "_cd9", "_cd10"} <= markers
