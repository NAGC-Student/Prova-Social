"""Benchmark metrics for question, structure and answer-key extraction."""

from __future__ import annotations

import re
import unicodedata
from collections import Counter, defaultdict
from collections.abc import Iterable
from difflib import SequenceMatcher

from ..models import AnswerKey, Block, ExamDocument, Question
from .models import DocumentResult, Metric

METRIC_WEIGHTS = {
    "question_f1": 0.30,
    "statement_integrity": 0.20,
    "alternative_recall": 0.10,
    "alternative_precision": 0.05,
    "alternative_accuracy": 0.10,
    "image_f1": 0.08,
    "table_f1": 0.05,
    "table_cell_accuracy": 0.04,
    "cross_page_accuracy": 0.05,
    "answer_key_coverage": 0.02,
    "answer_key_accuracy": 0.01,
}

CORPUS_FIELDS = (
    "question_precision",
    "question_recall",
    "question_f1",
    "statement_integrity",
    "statement_exact_rate",
    "alternative_precision",
    "alternative_recall",
    "alternative_accuracy",
    "image_precision",
    "image_recall",
    "image_f1",
    "table_precision",
    "table_recall",
    "table_f1",
    "table_cell_accuracy",
    "cross_page_accuracy",
    "answer_key_coverage",
    "answer_key_accuracy",
)


def _metric(
    value: float | None,
    numerator: float | None = None,
    denominator: float | None = None,
    detail: str = "",
) -> Metric:
    return Metric(
        value=None if value is None else round(float(value), 6),
        numerator=None if numerator is None else round(float(numerator), 6),
        denominator=None if denominator is None else round(float(denominator), 6),
        detail=detail,
    )


def normalize_text(text: str) -> str:
    text = unicodedata.normalize("NFKC", text or "")
    text = text.replace("\u00ad", "")
    text = re.sub(r"\s+", " ", text)
    return text.strip().lower()


def text_similarity(left: str, right: str) -> float:
    a = normalize_text(left)
    b = normalize_text(right)
    if not a and not b:
        return 1.0
    if not a or not b:
        return 0.0
    if a == b:
        return 1.0
    return SequenceMatcher(None, a, b, autojunk=False).ratio()


def _match_questions(
    ground_truth: list[Question], auto: list[Question]
) -> tuple[list[tuple[Question, Question]], list[Question], list[Question]]:
    gt_by_number: dict[int, list[Question]] = defaultdict(list)
    auto_by_number: dict[int, list[Question]] = defaultdict(list)
    for question in ground_truth:
        gt_by_number[question.number].append(question)
    for question in auto:
        auto_by_number[question.number].append(question)

    pairs: list[tuple[Question, Question]] = []
    missing: list[Question] = []
    extra: list[Question] = []
    for number in sorted(set(gt_by_number) | set(auto_by_number)):
        gt_items = gt_by_number.get(number, [])
        auto_items = auto_by_number.get(number, [])
        for index in range(max(len(gt_items), len(auto_items))):
            if index < len(gt_items) and index < len(auto_items):
                pairs.append((gt_items[index], auto_items[index]))
            elif index < len(gt_items):
                missing.append(gt_items[index])
            else:
                extra.append(auto_items[index])
    return pairs, missing, extra


def _ratio(numerator: float, denominator: float) -> float | None:
    if denominator <= 0:
        return None
    return numerator / denominator


def _prf(tp: float, gt_total: float, auto_total: float) -> tuple[Metric, Metric, Metric]:
    if gt_total == 0 and auto_total == 0:
        return _metric(None), _metric(None), _metric(None)
    precision = tp / auto_total if auto_total else 0.0
    recall = tp / gt_total if gt_total else 0.0
    f1 = 2 * precision * recall / (precision + recall) if precision + recall else 0.0
    return (
        _metric(precision, tp, auto_total),
        _metric(recall, tp, gt_total),
        _metric(f1),
    )


def _block_index(document: ExamDocument) -> dict[str, tuple[int, Block]]:
    index: dict[str, tuple[int, Block]] = {}
    for page in document.pages:
        for block in page.blocks:
            index[block.id] = (page.number, block)
    return index


def _asset_signature(
    document: ExamDocument, question: Question, kind: str
) -> Counter[tuple[str, int]]:
    index = _block_index(document)
    signature: Counter[tuple[str, int]] = Counter()
    for block_id in question.asset_block_ids:
        found = index.get(block_id)
        if found and found[1].kind == kind:
            signature[(kind, found[0])] += 1
    return signature


def _asset_metrics(
    pairs: list[tuple[Question, Question]],
    ground_truth: ExamDocument,
    auto: ExamDocument,
    kind: str,
) -> tuple[Metric, Metric, Metric]:
    tp = 0
    gt_total = 0
    auto_total = 0
    compared = 0
    for gt_question, auto_question in pairs:
        gt_signature = _asset_signature(ground_truth, gt_question, kind)
        auto_signature = _asset_signature(auto, auto_question, kind)
        if not gt_signature and not auto_signature:
            continue
        compared += 1
        gt_total += sum(gt_signature.values())
        auto_total += sum(auto_signature.values())
        tp += sum((gt_signature & auto_signature).values())
    if compared == 0:
        return _metric(None), _metric(None), _metric(None)
    precision, recall, f1 = _prf(tp, gt_total, auto_total)
    return precision, recall, f1


def _table_blocks(document: ExamDocument, question: Question) -> list[tuple[int, Block]]:
    index = _block_index(document)
    values: list[tuple[int, Block]] = []
    for block_id in question.asset_block_ids:
        found = index.get(block_id)
        if found and found[1].kind == "table":
            values.append(found)
    return values


def _table_cell_accuracy(
    pairs: list[tuple[Question, Question]],
    ground_truth: ExamDocument,
    auto: ExamDocument,
) -> Metric:
    scores: list[float] = []
    for gt_question, auto_question in pairs:
        gt_tables = _table_blocks(ground_truth, gt_question)
        auto_tables = _table_blocks(auto, auto_question)
        for gt_page, gt_block in gt_tables:
            best = None
            for auto_page, auto_block in auto_tables:
                if auto_page != gt_page:
                    continue
                iou = gt_block.bbox.iou(auto_block.bbox)
                if best is None or iou > best[0]:
                    best = (iou, auto_block)
            if best is None or best[0] < 0.25:
                scores.append(0.0)
                continue
            gt_cells = gt_block.table.cells if gt_block.table else []
            auto_cells = best[1].table.cells if best[1].table else []
            flat_gt = [cell or "" for row in gt_cells for cell in row]
            flat_auto = [cell or "" for row in auto_cells for cell in row]
            width = max(len(flat_gt), len(flat_auto))
            if width == 0:
                scores.append(1.0)
                continue
            total = sum(
                text_similarity(
                    flat_gt[index] if index < len(flat_gt) else "",
                    flat_auto[index] if index < len(flat_auto) else "",
                )
                for index in range(width)
            )
            scores.append(total / width)
    if not scores:
        return _metric(None)
    return _metric(sum(scores) / len(scores), sum(scores), len(scores))


def _flatten_answer_keys(
    keys: Iterable[AnswerKey],
) -> dict[tuple[str, int], tuple[str | None, bool]]:
    flattened: dict[tuple[str, int], tuple[str | None, bool]] = {}
    for key in keys:
        for entry in key.entries:
            variant = (entry.variant or "UNICO").strip().upper().replace("ÚNICO", "UNICO")
            flattened.setdefault(
                (variant, entry.question_number),
                (entry.answer.upper() if entry.answer else None, entry.annulled),
            )
    return flattened


def _answer_key_metrics(ground_truth: ExamDocument, auto: ExamDocument) -> tuple[Metric, Metric]:
    gt_keys = _flatten_answer_keys(ground_truth.answer_keys)
    auto_keys = _flatten_answer_keys(auto.answer_keys)
    if not gt_keys:
        return _metric(None), _metric(None)
    common = set(gt_keys) & set(auto_keys)
    coverage = len(common) / len(gt_keys)
    accurate = sum(1 for key in common if gt_keys[key] == auto_keys[key])
    accuracy = accurate / len(common) if common else 0.0
    return _metric(coverage, len(common), len(gt_keys)), _metric(accuracy, accurate, len(common))


def _overall(result: DocumentResult) -> Metric:
    available: list[tuple[float, float]] = []
    for name, weight in METRIC_WEIGHTS.items():
        metric: Metric = getattr(result, name)
        if metric.value is not None:
            available.append((metric.value, weight))
    total_weight = sum(weight for _, weight in available)
    if not total_weight:
        return _metric(None)
    value = sum(value * weight for value, weight in available) / total_weight
    return _metric(value, detail=f"weighted over {len(available)} available metrics")


def evaluate_document(ground_truth: ExamDocument, auto: ExamDocument) -> DocumentResult:
    result = DocumentResult(
        document_id=auto.document_id,
        ground_truth_id=ground_truth.document_id,
        title=auto.metadata.title,
        banca=auto.metadata.banca,
        matched=True,
        questions_gt=len(ground_truth.questions),
        questions_auto=len(auto.questions),
    )
    pairs, missing, extra = _match_questions(ground_truth.questions, auto.questions)
    result.questions_matched = len(pairs)

    precision, recall, f1 = _prf(len(pairs), len(ground_truth.questions), len(auto.questions))
    result.question_precision = precision
    result.question_recall = recall
    result.question_f1 = f1

    if missing:
        result.warnings.append(f"{len(missing)} ground-truth questions were not detected")
    if extra:
        result.warnings.append(f"{len(extra)} extra questions were detected")

    if pairs:
        similarities = [
            text_similarity(gt.statement.text, auto_question.statement.text)
            for gt, auto_question in pairs
        ]
        result.statement_integrity = _metric(
            sum(similarities) / len(similarities), sum(similarities), len(similarities)
        )
        exact = sum(1 for value in similarities if value >= 0.98)
        result.statement_exact_rate = _metric(exact / len(similarities), exact, len(similarities))

    alt_precision: list[float] = []
    alt_recall: list[float] = []
    alt_accuracy: list[float] = []
    for gt, auto_question in pairs:
        gt_labels = {alternative.label.upper() for alternative in gt.alternatives}
        auto_labels = {alternative.label.upper() for alternative in auto_question.alternatives}
        common = gt_labels & auto_labels
        if auto_labels:
            alt_precision.append(len(common) / len(auto_labels))
        elif not gt_labels:
            alt_precision.append(1.0)
        else:
            alt_precision.append(0.0)
        if gt_labels:
            alt_recall.append(len(common) / len(gt_labels))
        elif not auto_labels:
            alt_recall.append(1.0)
        else:
            alt_recall.append(0.0)
        if common:
            gt_map = {alt.label.upper(): alt.text for alt in gt.alternatives}
            auto_map = {alt.label.upper(): alt.text for alt in auto_question.alternatives}
            alt_accuracy.append(
                sum(text_similarity(gt_map[label], auto_map[label]) for label in common)
                / len(common)
            )
        elif gt_labels:
            alt_accuracy.append(0.0)

    if alt_precision:
        result.alternative_precision = _metric(
            sum(alt_precision) / len(alt_precision), sum(alt_precision), len(alt_precision)
        )
    if alt_recall:
        result.alternative_recall = _metric(
            sum(alt_recall) / len(alt_recall), sum(alt_recall), len(alt_recall)
        )
    if alt_accuracy:
        result.alternative_accuracy = _metric(
            sum(alt_accuracy) / len(alt_accuracy), sum(alt_accuracy), len(alt_accuracy)
        )

    (
        result.image_precision,
        result.image_recall,
        result.image_f1,
    ) = _asset_metrics(pairs, ground_truth, auto, "image")
    (
        result.table_precision,
        result.table_recall,
        result.table_f1,
    ) = _asset_metrics(pairs, ground_truth, auto, "table")
    result.table_cell_accuracy = _table_cell_accuracy(pairs, ground_truth, auto)

    cross_scores: list[float] = []
    for gt, auto_question in pairs:
        spans = 1.0 if gt.spans_pages == auto_question.spans_pages else 0.0
        pages = (
            1.0
            if gt.statement.page_start == auto_question.statement.page_start
            and gt.statement.page_end == auto_question.statement.page_end
            else 0.0
        )
        cross_scores.append((spans + pages) / 2)
    if cross_scores:
        result.cross_page_accuracy = _metric(
            sum(cross_scores) / len(cross_scores), sum(cross_scores), len(cross_scores)
        )

    result.answer_key_coverage, result.answer_key_accuracy = _answer_key_metrics(ground_truth, auto)
    result.overall = _overall(result)
    return result


def evaluate_corpus(results: list[DocumentResult]) -> dict[str, float | None]:
    corpus: dict[str, float | None] = {}
    for field_name in CORPUS_FIELDS:
        values = [
            getattr(result, field_name).value
            for result in results
            if getattr(result, field_name).value is not None
        ]
        corpus[field_name] = round(sum(values) / len(values), 6) if values else None
    return corpus
