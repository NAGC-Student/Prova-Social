"""Coverage reporting for the collected, normalized and reviewed corpus."""

from __future__ import annotations

import json
from collections import Counter
from datetime import UTC, datetime
from pathlib import Path
from typing import Any

from .benchmark.runner import load_documents as load_benchmark_documents
from .config import Settings
from .logging_utils import get_logger
from .normalization.pipeline import NormalizationPipeline
from .sources import load_catalog
from .storage import DocumentIndex

log = get_logger(__name__)

TARGET_DOCUMENTS = 50
TARGET_BOARDS = 5


def _count_by(values: list[str | None]) -> dict[str, int]:
    counts = Counter(value or "unknown" for value in values)
    return dict(sorted(counts.items(), key=lambda item: (-item[1], item[0])))


def build_coverage(settings: Settings) -> dict[str, Any]:
    catalog = load_catalog(settings)
    index = DocumentIndex(settings.manifest_path())
    downloaded = index.downloaded()
    errors = [record for record in index.records if record.status == "error"]
    duplicates = [record for record in index.records if record.status == "duplicate"]
    pipeline = NormalizationPipeline(settings)
    normalized = pipeline.load_documents()
    synthetic_normalized = [
        document for document in normalized if document.provenance.source_id == "synthetic"
    ]
    normalized = [
        document for document in normalized if document.provenance.source_id != "synthetic"
    ]

    ground_truth: dict[str, list] = {}
    for status in ("reviewed", "draft", "synthetic"):
        directory = settings.ground_truth_dir() / status
        ground_truth[status] = load_benchmark_documents(directory) if directory.exists() else []

    per_source: dict[str, dict[str, Any]] = {}
    for entry in catalog:
        source_records = [record for record in downloaded if record.source_id == entry.id]
        source_errors = [record for record in errors if record.source_id == entry.id]
        source_duplicates = [record for record in duplicates if record.source_id == entry.id]
        source_normalized = [
            document for document in normalized if document.provenance.source_id == entry.id
        ]
        per_source[entry.id] = {
            "name": entry.name,
            "banca": entry.banca,
            "category": entry.category,
            "collection": entry.collection,
            "robots_decision": entry.robots_decision,
            "redistribution": entry.redistribution,
            "downloaded": len(source_records),
            "provas": sum(1 for r in source_records if r.document_type == "prova"),
            "gabaritos": sum(1 for r in source_records if r.document_type == "gabarito"),
            "errors": len(source_errors),
            "duplicates": len(source_duplicates),
            "normalized": len(source_normalized),
            "questions": sum(len(document.questions) for document in source_normalized),
            "answer_entries": sum(
                len(key.entries) for document in source_normalized for key in document.answer_keys
            ),
            "notes": entry.notes,
        }

    boards = sorted({record.banca for record in downloaded})
    by_board: dict[str, dict[str, int]] = {}
    for board in boards:
        records = [record for record in downloaded if record.banca == board]
        documents = [document for document in normalized if document.metadata.banca == board]
        by_board[board] = {
            "downloaded": len(records),
            "provas": sum(1 for record in records if record.document_type == "prova"),
            "gabaritos": sum(1 for record in records if record.document_type == "gabarito"),
            "normalized": len(documents),
            "questions": sum(len(document.questions) for document in documents),
        }

    return {
        "generated_at": datetime.now(UTC).isoformat(),
        "targets": {
            "documents": TARGET_DOCUMENTS,
            "boards": TARGET_BOARDS,
            "documents_reached": len(downloaded) >= TARGET_DOCUMENTS,
            "boards_reached": len(boards) >= TARGET_BOARDS,
        },
        "totals": {
            "downloaded": len(downloaded),
            "unique_sha256": len({record.sha256 for record in downloaded}),
            "provas": sum(1 for record in downloaded if record.document_type == "prova"),
            "gabaritos": sum(1 for record in downloaded if record.document_type == "gabarito"),
            "errors": len(errors),
            "duplicates": len(duplicates),
            "normalized": len(normalized),
            "normalized_synthetic": len(synthetic_normalized),
            "normalized_questions": sum(len(document.questions) for document in normalized),
            "normalized_answer_entries": sum(
                len(key.entries) for document in normalized for key in document.answer_keys
            ),
            "normalized_zero_question_docs": sum(
                1 for document in normalized if not document.questions
            ),
        },
        "boards": boards,
        "by_board": by_board,
        "by_year": _count_by([str(record.year) if record.year else None for record in downloaded]),
        "by_type": _count_by([record.document_type for record in downloaded]),
        "by_license": _count_by([record.license_status for record in downloaded]),
        "ground_truth": {
            status: {
                "documents": len(documents),
                "questions": sum(len(document.questions) for document in documents),
                "answer_entries": sum(
                    len(key.entries) for document in documents for key in document.answer_keys
                ),
            }
            for status, documents in ground_truth.items()
        },
        "sources": per_source,
        "errors": [
            {
                "source_id": record.source_id,
                "url": record.url,
                "title": record.title,
                "error": record.error,
            }
            for record in errors
        ],
        "excluded_sources": [
            {
                "id": entry.id,
                "name": entry.name,
                "collection": entry.collection,
                "robots_decision": entry.robots_decision,
                "notes": entry.notes,
            }
            for entry in catalog
            if entry.collection in {"manual_only", "not_permitted"}
        ],
    }


def coverage_markdown(data: dict[str, Any]) -> str:
    totals = data["totals"]
    targets = data["targets"]
    lines = [
        "# Cobertura do corpus",
        "",
        f"Gerado em: {data['generated_at']}",
        "",
        "## Meta do MVP",
        "",
        "| Meta | Alvo | Obtido | Situação |",
        "|---|---:|---:|---|",
        f"| Documentos coletados | {targets['documents']} | {totals['downloaded']} | "
        f"{'atingida' if targets['documents_reached'] else 'não atingida'} |",
        f"| Bancas | {targets['boards']} | {len(data['boards'])} | "
        f"{'atingida' if targets['boards_reached'] else 'não atingida'} |",
        f"| Documentos normalizados | — | {totals['normalized']} | — |",
        f"| Questões normalizadas | — | {totals['normalized_questions']} | — |",
        "",
        "## Totais",
        "",
        "| Métrica | Valor |",
        "|---|---:|",
    ]
    for key in (
        "downloaded",
        "unique_sha256",
        "provas",
        "gabaritos",
        "errors",
        "duplicates",
        "normalized",
        "normalized_questions",
        "normalized_answer_entries",
        "normalized_zero_question_docs",
        "normalized_synthetic",
    ):
        lines.append(f"| {key} | {totals[key]} |")
    lines.extend(
        [
            "",
            "## Por banca",
            "",
            "| Banca | Documentos | Provas | Gabaritos | Normalizados | Questões |",
            "|---|---:|---:|---:|---:|---:|",
        ]
    )
    for board, values in sorted(
        data["by_board"].items(), key=lambda item: (-item[1]["downloaded"], item[0])
    ):
        lines.append(
            f"| {board} | {values['downloaded']} | {values['provas']} | "
            f"{values['gabaritos']} | {values['normalized']} | {values['questions']} |"
        )
    lines.extend(
        [
            "",
            "## Fontes",
            "",
            "| Fonte | Banca | Modo | robots | Baixados | Erros | Normalizados | Questões |",
            "|---|---|---|---|---:|---:|---:|---:|",
        ]
    )
    for source_id, values in sorted(data["sources"].items()):
        lines.append(
            f"| {source_id} | {values['banca']} | {values['collection']} | "
            f"{values['robots_decision']} | {values['downloaded']} | {values['errors']} | "
            f"{values['normalized']} | {values['questions']} |"
        )
    lines.extend(
        [
            "",
            "## Ground truth",
            "",
            "| Status | Documentos | Questões | Respostas |",
            "|---|---:|---:|---:|",
        ]
    )
    for status, values in data["ground_truth"].items():
        lines.append(
            f"| {status} | {values['documents']} | {values['questions']} | "
            f"{values['answer_entries']} |"
        )
    if data["errors"]:
        lines.extend(["", "## Erros de coleta", ""])
        for error in data["errors"][:30]:
            lines.append(
                f"- `{error['source_id']}` — [{error['title']}]({error['url']}): {error['error']}"
            )
    lines.extend(["", "## Fontes excluídas ou manuais", ""])
    for source in data["excluded_sources"]:
        lines.append(
            f"- **{source['name']}** (`{source['id']}`): {source['collection']}, "
            f"robots={source['robots_decision']}. {source['notes']}"
        )
    lines.append("")
    return "\n".join(lines)


def write_coverage(
    settings: Settings, output: Path | None = None
) -> tuple[Path, Path, dict[str, Any]]:
    data = build_coverage(settings)
    output = output or settings.reports_dir / "coverage"
    output.parent.mkdir(parents=True, exist_ok=True)
    json_path = output.with_suffix(".json")
    markdown_path = output.with_suffix(".md")
    json_path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    markdown_path.write_text(coverage_markdown(data), encoding="utf-8")
    return json_path, markdown_path, data
