"""Shared test helpers.

Tests never touch the real corpus directories.  Everything that writes uses a
temporary root so the repository can be tested without network access or
copyrighted material.
"""

from __future__ import annotations

import hashlib
from datetime import UTC, datetime
from pathlib import Path

import pytest

from prova_social_corpus.config import Settings
from prova_social_corpus.models import (
    Alternative,
    AnswerEntry,
    AnswerKey,
    BBox,
    Block,
    DocumentMetadata,
    ExamDocument,
    ExtractionInfo,
    Page,
    Provenance,
    Question,
    ReviewInfo,
    Statement,
    TableData,
    TextLine,
)

PROJECT_ROOT = Path(__file__).resolve().parents[1]


@pytest.fixture()
def settings(tmp_path: Path) -> Settings:
    result = Settings(
        root=tmp_path,
        data_dir=tmp_path / "datasets",
        sources_dir=tmp_path / "sources",
        reports_dir=tmp_path / "reports",
        rate_limit_seconds=0.0,
        timeout_seconds=5.0,
    )
    result.ensure_dirs()
    return result


@pytest.fixture()
def project_settings() -> Settings:
    return Settings.from_env(PROJECT_ROOT)


def make_page(
    number: int,
    lines: list[str],
    *,
    page_height: float = 800.0,
    block_id: str | None = None,
    kind: str = "text",
) -> Page:
    block = Block(
        id=block_id or f"p{number}-b0",
        page=number,
        reading_order=0,
        kind=kind,  # type: ignore[arg-type]
        bbox=BBox(x0=20, y0=20, x1=560, y1=760),
        text="\n".join(lines),
        lines=[
            TextLine(text=text, bbox=BBox(x0=20, y0=30 + index * 20, x1=560, y1=45 + index * 20))
            for index, text in enumerate(lines)
        ],
    )
    return Page(
        number=number,
        width=595.0,
        height=page_height,
        text="\n".join(lines),
        blocks=[block],
    )


def make_table_page(
    number: int,
    cells: list[list[str | None]],
    *,
    heading: str = "GABARITO OFICIAL",
) -> Page:
    text_block = Block(
        id=f"p{number}-b0",
        page=number,
        reading_order=0,
        kind="text",
        bbox=BBox(x0=20, y0=20, x1=560, y1=70),
        text=heading,
        lines=[TextLine(text=heading, bbox=BBox(x0=20, y0=20, x1=560, y1=45))],
    )
    markdown = "\n".join("| " + " | ".join(cell or "" for cell in row) + " |" for row in cells)
    table_block = Block(
        id=f"p{number}-b1",
        page=number,
        reading_order=1,
        kind="table",
        bbox=BBox(x0=20, y0=100, x1=560, y1=200),
        text=markdown,
        table=TableData(
            rows=len(cells), cols=max(len(row) for row in cells), cells=cells, markdown=markdown
        ),
    )
    return Page(
        number=number,
        width=595.0,
        height=800.0,
        blocks=[text_block, table_block],
    )


def sample_document(
    *,
    document_id: str = "doc_sample",
    number: int = 1,
    statement: str = "Qual é a resposta correta?",
    alternatives: list[tuple[str, str]] | None = None,
    answer: str = "B",
    review_status: str = "reviewed",
) -> ExamDocument:
    alternatives = alternatives or [("A", "Primeira"), ("B", "Segunda"), ("C", "Terceira")]
    sha = hashlib.sha256(document_id.encode()).hexdigest()
    now = datetime(2026, 1, 1, tzinfo=UTC)
    question = Question(
        number=number,
        label=f"QUESTÃO {number}",
        statement=Statement(
            text=statement,
            page_start=1,
            page_end=1,
            bbox=BBox(x0=20, y0=20, x1=560, y1=80),
        ),
        alternatives=[Alternative(label=label, text=text, page=1) for label, text in alternatives],
        confidence=1.0,
        extraction_method="test",
    )
    return ExamDocument(
        document_id=document_id,
        metadata=DocumentMetadata(
            title="Documento de teste",
            banca="Teste",
            year=2026,
            concurso="Teste",
            exam_type="teste",
            document_type="prova",
            external_id=document_id,
            group_id="teste:2026",
        ),
        provenance=Provenance(
            source_id="teste",
            source_name="Teste",
            banca="Teste",
            origin_url=f"https://example.test/{document_id}.pdf",
            fetched_at=now,
            sha256=sha,
            size_bytes=0,
            license_status="synthetic",
            license_note="teste",
            redistribution="allowed",
        ),
        pages=[],
        questions=[question],
        answer_keys=[
            AnswerKey(
                document_id=document_id,
                method="test",
                confidence=1.0,
                entries=[AnswerEntry(question_number=number, answer=answer, variant="UNICO")],
            )
        ],
        extraction=ExtractionInfo(
            extractor="test",
            extractor_version="0.1.0",
            started_at=now,
            finished_at=now,
            page_count=0,
            question_count=1,
            answer_key_count=1,
        ),
        review=ReviewInfo(status=review_status),  # type: ignore[arg-type]
    )
