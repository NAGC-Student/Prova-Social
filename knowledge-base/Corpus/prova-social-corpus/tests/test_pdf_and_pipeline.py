from __future__ import annotations

import hashlib
from datetime import UTC, datetime

from prova_social_corpus.benchmark.runner import run_benchmark
from prova_social_corpus.models import ManifestRecord
from prova_social_corpus.normalization.pdf_extract import extract_pages
from prova_social_corpus.normalization.pipeline import NormalizationPipeline
from prova_social_corpus.storage import DocumentIndex, content_id
from prova_social_corpus.synthetic import build_synthetic_corpus


def _record(fixture, *, document_type: str, external_id: str, path) -> ManifestRecord:
    data = path.read_bytes()
    sha = hashlib.sha256(data).hexdigest()
    return ManifestRecord(
        document_id=content_id(sha),
        source_id="synthetic",
        banca="Synthetic",
        title=f"Fixture {document_type}",
        url=f"fixture://synthetic/{path.name}",
        sha256=sha,
        size_bytes=len(data),
        content_type="application/pdf",
        fetched_at=datetime.now(UTC),
        local_path=str(path),
        document_type=document_type,
        year=2026,
        concurso="Fixture",
        group_id="synthetic:2026:fase1",
        external_id=external_id,
        license_status="synthetic",
        license_note="fixture",
        redistribution="allowed",
    )


def test_pdf_extraction_preserves_pages_tables_and_images(settings, tmp_path) -> None:
    fixture = build_synthetic_corpus(tmp_path / "fixtures")
    pages, warnings = extract_pages(fixture.exam_pdf, settings, "doc_test")
    assert len(pages) == 3
    assert warnings == []
    assert pages[0].width == 595 and pages[0].height == 842
    kinds = [block.kind for page in pages for block in page.blocks]
    assert "table" in kinds
    assert "image" in kinds
    table = next(block for page in pages for block in page.blocks if block.kind == "table")
    assert table.table is not None
    assert table.table.cells[0] == ["Ano", "Nota"]
    image = next(block for page in pages for block in page.blocks if block.kind == "image")
    assert image.image is not None
    assert image.image.sha256
    assert (settings.root / image.image.stored_path).exists()


def test_synthetic_pipeline_associates_key_and_scores_one(settings, tmp_path) -> None:
    fixture = build_synthetic_corpus(tmp_path / "fixtures", tmp_path / "gt")
    index = DocumentIndex(settings.manifest_path())
    index.append(
        _record(fixture, document_type="prova", external_id="synthetic-exam", path=fixture.exam_pdf)
    )
    index.append(
        _record(
            fixture, document_type="gabarito", external_id="synthetic-key", path=fixture.key_pdf
        )
    )

    pipeline = NormalizationPipeline(settings)
    outputs = pipeline.normalize_all()
    assert len(outputs) == 2
    associations = pipeline.associate_answer_keys()
    assert len(associations) == 1
    assert associations[0][2] == 4

    report = run_benchmark(tmp_path / "gt", settings.normalized_dir())
    assert report.overall == 1.0
    assert report.documents[0].answer_key_coverage.value == 1.0
