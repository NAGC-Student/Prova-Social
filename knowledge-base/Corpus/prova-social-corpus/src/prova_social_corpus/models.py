"""Typed contracts for the corpus.

The JSON Schema published in ``schemas/`` is generated from these models.  Keeping
one source of truth avoids the usual drift between documentation and extractor
output.
"""

from __future__ import annotations

from datetime import datetime
from typing import Any, Literal

from pydantic import BaseModel, ConfigDict, Field, field_validator

SCHEMA_VERSION = "1.0.0"

DocumentType = Literal["prova", "gabarito", "unknown"]
LicenseStatus = Literal[
    "public_download", "permission_required", "unknown", "prohibited", "synthetic"
]
ReviewStatus = Literal["automatic", "draft", "reviewed", "synthetic"]
Redistribution = Literal["allowed", "not_allowed", "unknown"]
CollectionMode = Literal["automated", "curated_manifest", "manual_only", "not_permitted"]
RobotsDecision = Literal["allow", "disallow", "unavailable", "error"]


class StrictModel(BaseModel):
    model_config = ConfigDict(extra="forbid")


class BBox(StrictModel):
    """Axis-aligned rectangle in PDF points, origin at the top-left."""

    x0: float
    y0: float
    x1: float
    y1: float

    def to_tuple(self) -> tuple[float, float, float, float]:
        return (self.x0, self.y0, self.x1, self.y1)

    @property
    def width(self) -> float:
        return max(0.0, self.x1 - self.x0)

    @property
    def height(self) -> float:
        return max(0.0, self.y1 - self.y0)

    def iou(self, other: BBox) -> float:
        ix0, iy0 = max(self.x0, other.x0), max(self.y0, other.y0)
        ix1, iy1 = min(self.x1, other.x1), min(self.y1, other.y1)
        inter = max(0.0, ix1 - ix0) * max(0.0, iy1 - iy0)
        union = self.width * self.height + other.width * other.height - inter
        return inter / union if union > 0 else 0.0


class Span(StrictModel):
    text: str
    bbox: BBox
    font: str | None = None
    size: float | None = None
    flags: int | None = None
    color: int | None = None


class TextLine(StrictModel):
    text: str
    bbox: BBox
    spans: list[Span] = Field(default_factory=list)


class ImageRef(StrictModel):
    xref: int | None = None
    width: int | None = None
    height: int | None = None
    sha256: str | None = None
    media_type: str | None = None
    stored_path: str | None = None


class TableData(StrictModel):
    rows: int
    cols: int
    cells: list[list[str | None]] = Field(default_factory=list)
    markdown: str | None = None


class Block(StrictModel):
    """A structural unit preserving the original document position."""

    id: str
    page: int = Field(ge=1)
    reading_order: int = Field(ge=0)
    kind: Literal["text", "image", "table", "formula"]
    bbox: BBox
    text: str | None = None
    lines: list[TextLine] = Field(default_factory=list)
    image: ImageRef | None = None
    table: TableData | None = None
    formula_latex: str | None = None
    math_font_detected: bool = False


class Page(StrictModel):
    number: int = Field(ge=1)
    width: float
    height: float
    rotation: int = 0
    text: str = ""
    blocks: list[Block] = Field(default_factory=list)


class Statement(StrictModel):
    text: str
    block_ids: list[str] = Field(default_factory=list)
    page_start: int = Field(ge=1)
    page_end: int = Field(ge=1)
    bbox: BBox | None = None


class Alternative(StrictModel):
    label: str
    text: str
    page: int | None = Field(default=None, ge=1)
    bbox: BBox | None = None
    block_ids: list[str] = Field(default_factory=list)


class Question(StrictModel):
    number: int = Field(ge=1)
    label: str
    variant: str | None = None
    statement: Statement
    alternatives: list[Alternative] = Field(default_factory=list)
    asset_block_ids: list[str] = Field(default_factory=list)
    spans_pages: bool = False
    confidence: float = Field(default=0.0, ge=0.0, le=1.0)
    extraction_method: str
    warnings: list[str] = Field(default_factory=list)

    @field_validator("alternatives")
    @classmethod
    def _unique_labels(cls, value: list[Alternative]) -> list[Alternative]:
        labels = [a.label for a in value]
        if len(labels) != len(set(labels)):
            raise ValueError("alternative labels must be unique within a question")
        return value


class AnswerEntry(StrictModel):
    question_number: int = Field(ge=1)
    answer: str | None = None
    variant: str | None = None
    annulled: bool = False
    page: int | None = Field(default=None, ge=1)
    bbox: BBox | None = None


class AnswerKey(StrictModel):
    document_id: str | None = None
    source_url: str | None = None
    method: str
    confidence: float = Field(default=0.0, ge=0.0, le=1.0)
    entries: list[AnswerEntry] = Field(default_factory=list)
    warnings: list[str] = Field(default_factory=list)


class Provenance(StrictModel):
    source_id: str
    source_name: str
    banca: str
    origin_url: str
    landing_url: str | None = None
    fetched_at: datetime
    sha256: str
    size_bytes: int = Field(ge=0)
    license_status: LicenseStatus
    license_note: str
    redistribution: Redistribution
    collected_by: str = "prova-social-corpus"


class DocumentMetadata(StrictModel):
    title: str
    banca: str
    year: int | None = Field(default=None, ge=1900, le=2100)
    concurso: str | None = None
    cargo: str | None = None
    exam_type: str = "concurso"
    document_type: DocumentType = "unknown"
    external_id: str
    group_id: str | None = None
    notes: list[str] = Field(default_factory=list)


class ExtractionInfo(StrictModel):
    extractor: str
    extractor_version: str
    started_at: datetime
    finished_at: datetime
    page_count: int
    question_count: int
    answer_key_count: int
    warnings: list[str] = Field(default_factory=list)


class ReviewInfo(StrictModel):
    """Explicit separation between machine output and human-validated data.

    ``automatic`` documents are produced by the normalizer and must never be
    treated as ground truth. ``draft`` is a human/AI-assisted annotation that
    has not been verified, ``reviewed`` is manually validated, and
    ``synthetic`` is a self-authored fixture used to test the benchmark.
    """

    status: ReviewStatus = "automatic"
    reviewer: str | None = None
    reviewed_at: datetime | None = None
    notes: list[str] = Field(default_factory=list)
    source_extraction: str | None = None


class ExamDocument(StrictModel):
    schema_version: Literal["1.0.0"] = SCHEMA_VERSION
    document_id: str
    metadata: DocumentMetadata
    provenance: Provenance
    pages: list[Page] = Field(default_factory=list)
    questions: list[Question] = Field(default_factory=list)
    answer_keys: list[AnswerKey] = Field(default_factory=list)
    extraction: ExtractionInfo
    review: ReviewInfo = Field(default_factory=ReviewInfo)


class DocumentRef(StrictModel):
    """A document discovered on a source, before download."""

    source_id: str
    banca: str
    url: str
    title: str
    external_id: str
    document_type: DocumentType = "unknown"
    year: int | None = Field(default=None, ge=1900, le=2100)
    concurso: str | None = None
    cargo: str | None = None
    group_id: str | None = None
    landing_url: str | None = None
    license_status: LicenseStatus = "public_download"
    license_note: str = ""
    extra: dict[str, Any] = Field(default_factory=dict)


class ManifestRecord(StrictModel):
    document_id: str
    source_id: str
    banca: str
    title: str
    url: str
    sha256: str
    size_bytes: int
    content_type: str
    fetched_at: datetime
    local_path: str
    document_type: DocumentType = "unknown"
    year: int | None = None
    concurso: str | None = None
    cargo: str | None = None
    group_id: str | None = None
    external_id: str | None = None
    landing_url: str | None = None
    license_status: LicenseStatus = "public_download"
    license_note: str = ""
    redistribution: Redistribution = "unknown"
    status: Literal["downloaded", "duplicate", "error"] = "downloaded"
    container: str | None = None
    duplicate_of: str | None = None
    error: str | None = None


class SourceEntry(StrictModel):
    id: str
    name: str
    banca: str
    category: Literal["official", "aggregator", "github", "huggingface", "academic"]
    base_url: str
    collection: CollectionMode
    collector: str | None = None
    robots_url: str | None = None
    robots_decision: RobotsDecision = "unavailable"
    robots_notes: str = ""
    pdf_access: Literal["open", "restricted", "unknown"] = "unknown"
    terms_url: str | None = None
    license_notes: str = ""
    redistribution: Redistribution = "unknown"
    verified_at: str
    evidence: list[str] = Field(default_factory=list)
    notes: str = ""


class CollectionSummary(StrictModel):
    source_id: str
    discovered: int = 0
    downloaded: int = 0
    duplicates: int = 0
    errors: int = 0
    started_at: datetime
    finished_at: datetime
    records: list[ManifestRecord] = Field(default_factory=list)


class RobotsResult(StrictModel):
    url: str
    decision: RobotsDecision
    status_code: int | None = None
    crawl_delay: float | None = None
    detail: str = ""
