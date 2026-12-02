"""Self-authored synthetic exam used to test the full pipeline offline.

The fixture is deliberately small but exercises the hard parts of the schema:
images, a ruled table, a formula, multi-page alternatives and an answer key.
It is not a real exam and must never be mixed with the collected corpus.
"""

from __future__ import annotations

import hashlib
import json
from dataclasses import dataclass
from datetime import UTC, datetime
from pathlib import Path

import pymupdf

from .models import (
    Alternative,
    AnswerEntry,
    AnswerKey,
    BBox,
    Block,
    DocumentMetadata,
    ExamDocument,
    ExtractionInfo,
    ImageRef,
    Page,
    Provenance,
    Question,
    ReviewInfo,
    Statement,
    TableData,
)

FIXTURE_DATE = datetime(2026, 1, 15, 12, 0, tzinfo=UTC)
PAGE_WIDTH = 595.0
PAGE_HEIGHT = 842.0


@dataclass(frozen=True)
class SyntheticFixture:
    exam_pdf: Path
    key_pdf: Path
    exam: ExamDocument
    key: ExamDocument


def _image_bytes() -> bytes:
    document = pymupdf.open()
    page = document.new_page(width=140, height=80)
    page.draw_rect(
        pymupdf.Rect(2, 2, 138, 78),
        color=(0.1, 0.2, 0.4),
        fill=(0.75, 0.85, 0.95),
        width=2,
    )
    page.insert_text((14, 44), "IMAGEM", fontsize=18, fontname="helv")
    pixmap = page.get_pixmap(dpi=72)
    data = pixmap.tobytes("png")
    document.close()
    return data


def _draw_table(
    page: pymupdf.Page,
    x0: float,
    y0: float,
    x1: float,
    y1: float,
    rows: list[list[str]],
) -> None:
    row_count = len(rows)
    col_count = max(len(row) for row in rows)
    row_height = (y1 - y0) / row_count
    col_width = (x1 - x0) / col_count
    for row in range(row_count + 1):
        y = y0 + row * row_height
        page.draw_line((x0, y), (x1, y), color=(0, 0, 0), width=0.8)
    for column in range(col_count + 1):
        x = x0 + column * col_width
        page.draw_line((x, y0), (x, y1), color=(0, 0, 0), width=0.8)
    for row_index, row in enumerate(rows):
        for column_index, value in enumerate(row):
            page.insert_text(
                (x0 + column_index * col_width + 5, y0 + row_index * row_height + 18),
                value,
                fontsize=10,
                fontname="helv",
            )


def _header(page: pymupdf.Page) -> None:
    page.insert_text((50, 42), "PROVA SOCIAL - EXAME SINTÉTICO", fontsize=10, fontname="helv")


def _footer(page: pymupdf.Page, number: int, total: int) -> None:
    page.insert_text((50, 820), f"Página {number} de {total}", fontsize=9, fontname="helv")


def _build_exam_pdf(path: Path) -> None:
    document = pymupdf.open()
    image = _image_bytes()

    page1 = document.new_page(width=PAGE_WIDTH, height=PAGE_HEIGHT)
    _header(page1)
    page1.insert_text(
        (50, 90), "QUESTÃO 1 - Considere a figura ao lado.", fontsize=11, fontname="helv"
    )
    page1.insert_text(
        (50, 108),
        "Qual é a cor predominante no retângulo superior?",
        fontsize=11,
        fontname="helv",
    )
    for index, text in enumerate(
        [
            "A) Azul e amarelo",
            "B) Verde e branco",
            "C) Vermelho e preto",
            "D) Laranja e cinza",
        ]
    ):
        page1.insert_text((70, 136 + index * 20), text, fontsize=11, fontname="helv")
    page1.insert_image(pymupdf.Rect(60, 240, 200, 320), stream=image)

    page1.insert_text(
        (50, 350),
        "QUESTÃO 2 - Considere a tabela e a equação x² + 3x - 5 = 0.",
        fontsize=11,
        fontname="helv",
    )
    page1.insert_text((50, 368), "Assinale a alternativa correta.", fontsize=11, fontname="helv")
    _draw_table(
        page1,
        60,
        420,
        300,
        504,
        [["Ano", "Nota"], ["2024", "8"], ["2025", "9"]],
    )
    _footer(page1, 1, 3)

    page2 = document.new_page(width=PAGE_WIDTH, height=PAGE_HEIGHT)
    _header(page2)
    for index, text in enumerate(
        [
            "A) A soma das raízes é -3.",
            "B) O produto das raízes é -5.",
            "C) A equação não tem raízes reais.",
            "D) O discriminante é 29.",
            "E) A soma das raízes é 5.",
        ]
    ):
        page2.insert_text((70, 90 + index * 20), text, fontsize=11, fontname="helv")
    page2.insert_text(
        (50, 230),
        "QUESTÃO 3 - Observe a imagem e assinale a afirmativa correta.",
        fontsize=11,
        fontname="helv",
    )
    page2.insert_image(pymupdf.Rect(60, 290, 200, 370), stream=image)
    for index, text in enumerate(
        [
            "A) A imagem representa um gráfico de barras.",
            "B) A imagem representa um mapa.",
            "C) A imagem representa uma tabela.",
            "D) A imagem não contém informação visual.",
        ]
    ):
        page2.insert_text((70, 400 + index * 20), text, fontsize=11, fontname="helv")
    _footer(page2, 2, 3)

    page3 = document.new_page(width=PAGE_WIDTH, height=PAGE_HEIGHT)
    _header(page3)
    page3.insert_text(
        (50, 100),
        "QUESTÃO 4 - Explique, em poucas linhas, a diferença entre média e mediana.",
        fontsize=11,
        fontname="helv",
    )
    page3.insert_text((50, 118), "Use exemplos se necessário.", fontsize=11, fontname="helv")
    _footer(page3, 3, 3)

    path.parent.mkdir(parents=True, exist_ok=True)
    document.save(path, garbage=3, deflate=True)
    document.close()


def _build_key_pdf(path: Path) -> None:
    document = pymupdf.open()
    page = document.new_page(width=PAGE_WIDTH, height=PAGE_HEIGHT)
    _header(page)
    page.insert_text(
        (50, 100),
        "GABARITO OFICIAL - EXAME SINTÉTICO",
        fontsize=13,
        fontname="helv",
    )
    _draw_table(page, 60, 150, 300, 206, [["1", "2", "3", "4"], ["B", "C", "A", "D"]])
    page.insert_text(
        (50, 250),
        "Este gabarito é parte de um fixture autoautoral e não de uma prova real.",
        fontsize=9,
        fontname="helv",
    )
    _footer(page, 1, 1)
    path.parent.mkdir(parents=True, exist_ok=True)
    document.save(path, garbage=3, deflate=True)
    document.close()


def _sha256(path: Path) -> tuple[str, int]:
    data = path.read_bytes()
    return hashlib.sha256(data).hexdigest(), len(data)


def _alternative(label: str, text: str, page: int) -> Alternative:
    return Alternative(label=label, text=text, page=page)


def _ground_truth_exam(sha256: str, size: int) -> ExamDocument:
    image_block = Block(
        id="gt-img-1",
        page=1,
        reading_order=0,
        kind="image",
        bbox=BBox(x0=60, y0=240, x1=200, y1=320),
        image=ImageRef(media_type="image/png"),
    )
    table_block = Block(
        id="gt-table-2",
        page=1,
        reading_order=1,
        kind="table",
        bbox=BBox(x0=60, y0=420, x1=300, y1=504),
        text="| Ano | Nota |\n| --- | --- |\n| 2024 | 8 |\n| 2025 | 9 |",
        table=TableData(
            rows=3,
            cols=2,
            cells=[["Ano", "Nota"], ["2024", "8"], ["2025", "9"]],
            markdown="| Ano | Nota |\n| --- | --- |\n| 2024 | 8 |\n| 2025 | 9 |",
        ),
    )
    image_block3 = Block(
        id="gt-img-3",
        page=2,
        reading_order=0,
        kind="image",
        bbox=BBox(x0=60, y0=290, x1=200, y1=370),
        image=ImageRef(media_type="image/png"),
    )
    questions = [
        Question(
            number=1,
            label="QUESTÃO 1",
            statement=Statement(
                text="Considere a figura ao lado. Qual é a cor predominante no retângulo superior?",
                block_ids=[],
                page_start=1,
                page_end=1,
                bbox=BBox(x0=50, y0=78, x1=520, y1=112),
            ),
            alternatives=[
                _alternative("A", "Azul e amarelo", 1),
                _alternative("B", "Verde e branco", 1),
                _alternative("C", "Vermelho e preto", 1),
                _alternative("D", "Laranja e cinza", 1),
            ],
            asset_block_ids=["gt-img-1"],
            spans_pages=False,
            confidence=1.0,
            extraction_method="manual_review",
        ),
        Question(
            number=2,
            label="QUESTÃO 2",
            statement=Statement(
                text=(
                    "Considere a tabela e a equação x² + 3x - 5 = 0. "
                    "Assinale a alternativa correta."
                ),
                block_ids=[],
                page_start=1,
                page_end=1,
                bbox=BBox(x0=50, y0=338, x1=540, y1=372),
            ),
            alternatives=[
                _alternative("A", "A soma das raízes é -3.", 2),
                _alternative("B", "O produto das raízes é -5.", 2),
                _alternative("C", "A equação não tem raízes reais.", 2),
                _alternative("D", "O discriminante é 29.", 2),
                _alternative("E", "A soma das raízes é 5.", 2),
            ],
            asset_block_ids=["gt-table-2"],
            spans_pages=True,
            confidence=1.0,
            extraction_method="manual_review",
        ),
        Question(
            number=3,
            label="QUESTÃO 3",
            statement=Statement(
                text="Observe a imagem e assinale a afirmativa correta.",
                block_ids=[],
                page_start=2,
                page_end=2,
                bbox=BBox(x0=50, y0=218, x1=540, y1=238),
            ),
            alternatives=[
                _alternative("A", "A imagem representa um gráfico de barras.", 2),
                _alternative("B", "A imagem representa um mapa.", 2),
                _alternative("C", "A imagem representa uma tabela.", 2),
                _alternative("D", "A imagem não contém informação visual.", 2),
            ],
            asset_block_ids=["gt-img-3"],
            spans_pages=False,
            confidence=1.0,
            extraction_method="manual_review",
        ),
        Question(
            number=4,
            label="QUESTÃO 4",
            statement=Statement(
                text="Explique, em poucas linhas, a diferença entre média e mediana. Use exemplos se necessário.",
                block_ids=[],
                page_start=3,
                page_end=3,
                bbox=BBox(x0=50, y0=88, x1=540, y1=122),
            ),
            alternatives=[],
            asset_block_ids=[],
            spans_pages=False,
            confidence=1.0,
            extraction_method="manual_review",
        ),
    ]
    answer_key = AnswerKey(
        document_id="gt_synthetic_key",
        source_url="fixture://synthetic/gabarito.pdf",
        method="manual_review",
        confidence=1.0,
        entries=[
            AnswerEntry(question_number=1, answer="B", variant="UNICO", page=1),
            AnswerEntry(question_number=2, answer="C", variant="UNICO", page=1),
            AnswerEntry(question_number=3, answer="A", variant="UNICO", page=1),
            AnswerEntry(question_number=4, answer="D", variant="UNICO", page=1),
        ],
    )
    return ExamDocument(
        document_id="gt_synthetic_exam",
        metadata=DocumentMetadata(
            title="Exame sintético — Prova Social Corpus",
            banca="Synthetic",
            year=2026,
            concurso="Fixture de validação",
            cargo=None,
            exam_type="synthetic",
            document_type="prova",
            external_id="synthetic-exam",
            group_id="synthetic:2026:fase1",
            notes=["fixture autoautoral; não é uma prova real"],
        ),
        provenance=Provenance(
            source_id="synthetic",
            source_name="Synthetic fixture (self-authored)",
            banca="Synthetic",
            origin_url="fixture://synthetic/prova.pdf",
            fetched_at=FIXTURE_DATE,
            sha256=sha256,
            size_bytes=size,
            license_status="synthetic",
            license_note="Fixture autoautoral, dedicado ao domínio público (CC0).",
            redistribution="allowed",
        ),
        pages=[
            Page(
                number=1,
                width=PAGE_WIDTH,
                height=PAGE_HEIGHT,
                blocks=[image_block, table_block],
            ),
            Page(number=2, width=PAGE_WIDTH, height=PAGE_HEIGHT, blocks=[image_block3]),
            Page(number=3, width=PAGE_WIDTH, height=PAGE_HEIGHT),
        ],
        questions=questions,
        answer_keys=[answer_key],
        extraction=ExtractionInfo(
            extractor="manual_review",
            extractor_version="0.1.0",
            started_at=FIXTURE_DATE,
            finished_at=FIXTURE_DATE,
            page_count=3,
            question_count=4,
            answer_key_count=4,
            warnings=[],
        ),
        review=ReviewInfo(
            status="synthetic",
            reviewer="prova-social-corpus",
            reviewed_at=FIXTURE_DATE,
            notes=["fixture autoautoral; não é uma prova real"],
        ),
    )


def _ground_truth_key(sha256: str, size: int) -> ExamDocument:
    return ExamDocument(
        document_id="gt_synthetic_key",
        metadata=DocumentMetadata(
            title="Gabarito sintético — Prova Social Corpus",
            banca="Synthetic",
            year=2026,
            concurso="Fixture de validação",
            cargo=None,
            exam_type="synthetic",
            document_type="gabarito",
            external_id="synthetic-key",
            group_id="synthetic:2026:fase1",
            notes=["fixture autoautoral"],
        ),
        provenance=Provenance(
            source_id="synthetic",
            source_name="Synthetic fixture (self-authored)",
            banca="Synthetic",
            origin_url="fixture://synthetic/gabarito.pdf",
            fetched_at=FIXTURE_DATE,
            sha256=sha256,
            size_bytes=size,
            license_status="synthetic",
            license_note="Fixture autoautoral, dedicado ao domínio público (CC0).",
            redistribution="allowed",
        ),
        pages=[],
        questions=[],
        answer_keys=[
            AnswerKey(
                document_id="gt_synthetic_key",
                source_url="fixture://synthetic/gabarito.pdf",
                method="manual_review",
                confidence=1.0,
                entries=[
                    AnswerEntry(question_number=1, answer="B", variant="UNICO", page=1),
                    AnswerEntry(question_number=2, answer="C", variant="UNICO", page=1),
                    AnswerEntry(question_number=3, answer="A", variant="UNICO", page=1),
                    AnswerEntry(question_number=4, answer="D", variant="UNICO", page=1),
                ],
            )
        ],
        extraction=ExtractionInfo(
            extractor="manual_review",
            extractor_version="0.1.0",
            started_at=FIXTURE_DATE,
            finished_at=FIXTURE_DATE,
            page_count=1,
            question_count=0,
            answer_key_count=4,
            warnings=[],
        ),
        review=ReviewInfo(
            status="synthetic",
            reviewer="prova-social-corpus",
            reviewed_at=FIXTURE_DATE,
            notes=["fixture autoautoral"],
        ),
    )


def build_synthetic_corpus(
    pdf_dir: Path,
    ground_truth_dir: Path | None = None,
) -> SyntheticFixture:
    exam_pdf = pdf_dir / "synthetic_exam.pdf"
    key_pdf = pdf_dir / "synthetic_key.pdf"
    _build_exam_pdf(exam_pdf)
    _build_key_pdf(key_pdf)
    exam = _ground_truth_exam(*_sha256(exam_pdf))
    key = _ground_truth_key(*_sha256(key_pdf))
    if ground_truth_dir is not None:
        ground_truth_dir.mkdir(parents=True, exist_ok=True)
        for name, document in (
            ("synthetic_exam.json", exam),
            ("synthetic_key.json", key),
        ):
            (ground_truth_dir / name).write_text(
                json.dumps(document.model_dump(mode="json"), ensure_ascii=False, indent=2) + "\n",
                encoding="utf-8",
            )
    return SyntheticFixture(exam_pdf=exam_pdf, key_pdf=key_pdf, exam=exam, key=key)
