"""Benchmark runner and report writer."""

from __future__ import annotations

import json
from datetime import UTC, datetime
from pathlib import Path

from ..logging_utils import get_logger
from ..models import ExamDocument
from .metrics import CORPUS_FIELDS, evaluate_corpus, evaluate_document
from .models import BenchmarkReport, DocumentResult, Metric

log = get_logger(__name__)

ROW_FIELDS = (
    ("Detecção F1", "question_f1"),
    ("Enunciado", "statement_integrity"),
    ("Alt. recall", "alternative_recall"),
    ("Alt. precisão", "alternative_precision"),
    ("Alt. texto", "alternative_accuracy"),
    ("Imagens F1", "image_f1"),
    ("Tabelas F1", "table_f1"),
    ("Células", "table_cell_accuracy"),
    ("Continuidade", "cross_page_accuracy"),
    ("Gabarito", "answer_key_coverage"),
)


def load_documents(directory: Path) -> list[ExamDocument]:
    documents: list[ExamDocument] = []
    for path in sorted(directory.rglob("*.json")):
        try:
            documents.append(ExamDocument.model_validate_json(path.read_text(encoding="utf-8")))
        except Exception as exc:
            log.warning(
                "ignoring invalid benchmark document",
                extra={"path": str(path), "error": str(exc)},
            )
    return documents


def _match_documents(
    ground_truth: list[ExamDocument], auto: list[ExamDocument]
) -> tuple[dict[str, ExamDocument], list[str]]:
    by_id = {document.document_id: document for document in auto}
    by_external = {
        document.metadata.external_id: document
        for document in auto
        if document.metadata.external_id
    }
    matched: dict[str, ExamDocument] = {}
    used: set[str] = set()
    for document in ground_truth:
        candidate = by_id.get(document.document_id)
        if candidate is None:
            candidate = by_external.get(document.metadata.external_id)
        if candidate is not None:
            matched[document.document_id] = candidate
            used.add(candidate.document_id)
    unmatched = [document.document_id for document in auto if document.document_id not in used]
    return matched, unmatched


def run_benchmark(
    ground_truth_dir: Path,
    auto_dir: Path,
    *,
    include_automatic_ground_truth: bool = False,
) -> BenchmarkReport:
    ground_truth = load_documents(ground_truth_dir)
    auto = load_documents(auto_dir)
    warnings: list[str] = []
    if not ground_truth:
        warnings.append(f"no ground-truth documents found in {ground_truth_dir}")

    valid_ground_truth: list[ExamDocument] = []
    for document in ground_truth:
        if document.review.status == "automatic" and not include_automatic_ground_truth:
            warnings.append(
                f"{document.document_id}: automatic extraction in ground-truth directory was ignored"
            )
            continue
        if document.review.status == "draft":
            warnings.append(
                f"{document.document_id}: draft annotation included; results are provisional"
            )
        valid_ground_truth.append(document)

    matched, unmatched = _match_documents(valid_ground_truth, auto)
    results: list[DocumentResult] = []
    for document in valid_ground_truth:
        candidate = matched.get(document.document_id)
        if candidate is None:
            results.append(
                DocumentResult(
                    document_id=document.document_id,
                    ground_truth_id=document.document_id,
                    title=document.metadata.title,
                    banca=document.metadata.banca,
                    matched=False,
                    questions_gt=len(document.questions),
                    warnings=["no normalized document matched this ground truth"],
                )
            )
            continue
        result = evaluate_document(document, candidate)
        results.append(result)

    if unmatched:
        warnings.append(
            f"{len(unmatched)} normalized documents had no matching ground truth: "
            + ", ".join(unmatched[:5])
            + ("..." if len(unmatched) > 5 else "")
        )

    corpus = evaluate_corpus(results)
    overall_values = [
        result.overall.value for result in results if result.overall.value is not None
    ]
    report = BenchmarkReport(
        generated_at=datetime.now(UTC),
        ground_truth_dir=str(ground_truth_dir),
        auto_dir=str(auto_dir),
        documents=results,
        corpus=corpus,
        overall=round(sum(overall_values) / len(overall_values), 6) if overall_values else None,
        warnings=warnings,
        metadata={
            "ground_truth_documents": len(valid_ground_truth),
            "normalized_documents": len(auto),
            "matched_documents": sum(1 for result in results if result.matched),
            "questions_gt": sum(result.questions_gt for result in results),
            "questions_auto": sum(result.questions_auto for result in results),
            "questions_matched": sum(result.questions_matched for result in results),
        },
    )
    return report


def _pct(metric: Metric) -> str:
    if metric.value is None:
        return "—"
    return f"{metric.value * 100:.1f}%"


def _row(result: DocumentResult) -> str:
    cells = [
        result.title or result.document_id,
        result.banca,
        f"{result.questions_gt}/{result.questions_auto}/{result.questions_matched}",
    ]
    for _, field_name in ROW_FIELDS:
        cells.append(_pct(getattr(result, field_name)))
    cells.append(_pct(result.overall))
    return "| " + " | ".join(cells) + " |"


def report_markdown(report: BenchmarkReport) -> str:
    lines = [
        "# Relatório de benchmark",
        "",
        f"Gerado em: {report.generated_at.isoformat()}",
        "",
        f"- Ground truth: `{report.ground_truth_dir}`",
        f"- Extração automática: `{report.auto_dir}`",
        f"- Documentos avaliados: {report.metadata.get('matched_documents', 0)}",
        f"- Questões: {report.metadata.get('questions_gt', 0)} no ground truth, "
        f"{report.metadata.get('questions_auto', 0)} automáticas, "
        f"{report.metadata.get('questions_matched', 0)} pareadas",
        f"- Score geral: {_pct(Metric(value=report.overall))}",
        "",
        "## Documentos",
        "",
        "| Documento | Banca | Q GT/auto/pareadas | "
        + " | ".join(label for label, _ in ROW_FIELDS)
        + " | Geral |",
        "|---" * (len(ROW_FIELDS) + 4) + "|",
    ]
    lines.extend(_row(result) for result in report.documents)
    lines.extend(
        [
            "",
            "## Métricas agregadas",
            "",
            "| Métrica | Valor |",
            "|---|---|",
        ]
    )
    for field_name in CORPUS_FIELDS:
        value = report.corpus.get(field_name)
        rendered = "—" if value is None else f"{value * 100:.1f}%"
        lines.append(f"| {field_name} | {rendered} |")
    if report.warnings:
        lines.extend(["", "## Avisos", ""])
        lines.extend(f"- {warning}" for warning in report.warnings)
    lines.append("")
    return "\n".join(lines)


def write_report(report: BenchmarkReport, output_prefix: Path) -> tuple[Path, Path]:
    output_prefix.parent.mkdir(parents=True, exist_ok=True)
    json_path = output_prefix.with_suffix(".json")
    markdown_path = output_prefix.with_suffix(".md")
    json_path.write_text(
        json.dumps(report.model_dump(mode="json"), ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    markdown_path.write_text(report_markdown(report), encoding="utf-8")
    return json_path, markdown_path
