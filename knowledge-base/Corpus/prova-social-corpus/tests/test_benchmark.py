from __future__ import annotations

from conftest import sample_document
from prova_social_corpus.benchmark.metrics import (
    evaluate_corpus,
    evaluate_document,
    normalize_text,
    text_similarity,
)
from prova_social_corpus.benchmark.runner import report_markdown, run_benchmark, write_report


def test_text_normalization_and_similarity() -> None:
    assert normalize_text("  Olá\u00a0 MUNDO  ") == "olá mundo"
    assert text_similarity("Olá mundo", "olá   mundo") == 1.0
    assert text_similarity("", "") == 1.0
    assert text_similarity("", "x") == 0.0
    assert 0 < text_similarity("gato", "gato pequeno") < 1


def test_identical_document_scores_one() -> None:
    document = sample_document()
    result = evaluate_document(document, document)
    assert result.question_f1.value == 1.0
    assert result.statement_integrity.value == 1.0
    assert result.alternative_accuracy.value == 1.0
    assert result.answer_key_coverage.value == 1.0
    assert result.answer_key_accuracy.value == 1.0
    assert result.overall.value == 1.0


def test_missing_question_and_wrong_alternative_reduce_scores() -> None:
    ground_truth = sample_document()
    auto = sample_document(
        statement="Enunciado completamente diferente.",
        alternatives=[("A", "Outra"), ("B", "Coisa")],
        answer="A",
    )
    result = evaluate_document(ground_truth, auto)
    assert result.question_f1.value == 1.0  # same number, still paired
    assert result.alternative_recall.value < 1
    assert result.answer_key_accuracy.value == 0.0
    assert result.overall.value is not None and result.overall.value < 0.9


def test_corpus_metrics_average_available_fields() -> None:
    document = sample_document()
    results = [evaluate_document(document, document), evaluate_document(document, document)]
    corpus = evaluate_corpus(results)
    assert corpus["question_f1"] == 1.0
    assert corpus["answer_key_accuracy"] == 1.0


def test_runner_matches_by_external_id_and_writes_reports(tmp_path) -> None:
    ground_truth = sample_document(document_id="gt_doc")
    auto = sample_document(document_id="doc_other")
    auto.metadata.external_id = ground_truth.metadata.external_id
    gt_dir = tmp_path / "gt"
    auto_dir = tmp_path / "auto"
    gt_dir.mkdir()
    auto_dir.mkdir()
    (gt_dir / "gt.json").write_text(ground_truth.model_dump_json(), encoding="utf-8")
    (auto_dir / "auto.json").write_text(auto.model_dump_json(), encoding="utf-8")

    report = run_benchmark(gt_dir, auto_dir)
    assert report.overall == 1.0
    assert report.documents[0].matched
    assert "Relatório de benchmark" in report_markdown(report)

    json_path, markdown_path = write_report(report, tmp_path / "out" / "bench")
    assert json_path.exists() and markdown_path.exists()
    assert "Score geral" in markdown_path.read_text(encoding="utf-8")


def test_runner_ignores_automatic_ground_truth(tmp_path) -> None:
    automatic = sample_document(review_status="automatic")
    gt_dir = tmp_path / "gt"
    auto_dir = tmp_path / "auto"
    gt_dir.mkdir()
    auto_dir.mkdir()
    (gt_dir / "gt.json").write_text(automatic.model_dump_json(), encoding="utf-8")
    (auto_dir / "auto.json").write_text(automatic.model_dump_json(), encoding="utf-8")

    report = run_benchmark(gt_dir, auto_dir)
    assert report.overall is None
    assert any("automatic extraction" in warning for warning in report.warnings)


def test_runner_includes_automatic_when_explicitly_allowed(tmp_path) -> None:
    automatic = sample_document(review_status="automatic")
    gt_dir = tmp_path / "gt"
    auto_dir = tmp_path / "auto"
    gt_dir.mkdir()
    auto_dir.mkdir()
    (gt_dir / "gt.json").write_text(automatic.model_dump_json(), encoding="utf-8")
    (auto_dir / "auto.json").write_text(automatic.model_dump_json(), encoding="utf-8")
    report = run_benchmark(gt_dir, auto_dir, include_automatic_ground_truth=True)
    assert report.overall == 1.0
