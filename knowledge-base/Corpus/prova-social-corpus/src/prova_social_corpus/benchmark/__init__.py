"""Benchmark metrics and runner."""

from __future__ import annotations

from .metrics import evaluate_corpus, evaluate_document, text_similarity
from .models import BenchmarkReport, DocumentResult, Metric
from .runner import load_documents, report_markdown, run_benchmark, write_report

__all__ = [
    "BenchmarkReport",
    "DocumentResult",
    "Metric",
    "evaluate_corpus",
    "evaluate_document",
    "load_documents",
    "report_markdown",
    "run_benchmark",
    "text_similarity",
    "write_report",
]
