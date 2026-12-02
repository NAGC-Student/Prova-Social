"""Typed benchmark results."""

from __future__ import annotations

from datetime import datetime
from typing import Any

from pydantic import BaseModel, ConfigDict, Field


class StrictModel(BaseModel):
    model_config = ConfigDict(extra="forbid")


class Metric(StrictModel):
    value: float | None = None
    numerator: float | None = None
    denominator: float | None = None
    detail: str = ""

    @property
    def available(self) -> bool:
        return self.value is not None


class DocumentResult(StrictModel):
    document_id: str
    ground_truth_id: str
    title: str = ""
    banca: str = ""
    matched: bool = False
    questions_gt: int = 0
    questions_auto: int = 0
    questions_matched: int = 0
    question_precision: Metric = Field(default_factory=Metric)
    question_recall: Metric = Field(default_factory=Metric)
    question_f1: Metric = Field(default_factory=Metric)
    statement_integrity: Metric = Field(default_factory=Metric)
    statement_exact_rate: Metric = Field(default_factory=Metric)
    alternative_precision: Metric = Field(default_factory=Metric)
    alternative_recall: Metric = Field(default_factory=Metric)
    alternative_accuracy: Metric = Field(default_factory=Metric)
    image_precision: Metric = Field(default_factory=Metric)
    image_recall: Metric = Field(default_factory=Metric)
    image_f1: Metric = Field(default_factory=Metric)
    table_precision: Metric = Field(default_factory=Metric)
    table_recall: Metric = Field(default_factory=Metric)
    table_f1: Metric = Field(default_factory=Metric)
    table_cell_accuracy: Metric = Field(default_factory=Metric)
    cross_page_accuracy: Metric = Field(default_factory=Metric)
    answer_key_coverage: Metric = Field(default_factory=Metric)
    answer_key_accuracy: Metric = Field(default_factory=Metric)
    overall: Metric = Field(default_factory=Metric)
    warnings: list[str] = Field(default_factory=list)


class BenchmarkReport(StrictModel):
    generated_at: datetime
    ground_truth_dir: str
    auto_dir: str
    documents: list[DocumentResult] = Field(default_factory=list)
    corpus: dict[str, float | None] = Field(default_factory=dict)
    overall: float | None = None
    warnings: list[str] = Field(default_factory=list)
    metadata: dict[str, Any] = Field(default_factory=dict)
