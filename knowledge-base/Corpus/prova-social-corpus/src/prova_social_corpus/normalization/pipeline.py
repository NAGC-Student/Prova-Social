"""Normalization pipeline: PDF -> schema-valid exam JSON -> key association."""

from __future__ import annotations

import json
import re
from collections import defaultdict
from collections.abc import Iterable
from datetime import UTC, datetime
from pathlib import Path

from .. import __version__
from ..config import Settings
from ..logging_utils import get_logger
from ..models import (
    DocumentMetadata,
    ExamDocument,
    ExtractionInfo,
    ManifestRecord,
    Provenance,
    ReviewInfo,
)
from ..sources import CatalogError, get_source
from ..storage import DocumentIndex
from .answers import extract_answer_keys
from .pdf_extract import extract_pages
from .questions import extract_questions

log = get_logger(__name__)

EXAM_TYPES = {
    "inep_enem": "enem",
    "fuvest": "vestibular",
    "comvest": "vestibular",
}

TOKEN_PATTERNS: tuple[tuple[str, re.Pattern[str]], ...] = (
    ("DIA", re.compile(r"\bD(?:IA)?\s*([12])\b", re.IGNORECASE)),
    ("TIPO", re.compile(r"\bTIPO\s*([1-4])\b", re.IGNORECASE)),
    ("CD", re.compile(r"\bCD\s*([1-5])\b", re.IGNORECASE)),
    ("FASE", re.compile(r"\bFASE\s*([12])\b", re.IGNORECASE)),
    ("CB", re.compile(r"\b(CB\d{1,2})\b", re.IGNORECASE)),
    ("COR", re.compile(r"\b(AZUL|AMARELA|BRANCA|ROSA|VERDE)\b", re.IGNORECASE)),
)


def variant_tokens(*values: str | None) -> set[str]:
    blob = " ".join(value or "" for value in values)
    tokens: set[str] = set()
    for prefix, pattern in TOKEN_PATTERNS:
        tokens.update(f"{prefix}{match.upper()}" for match in pattern.findall(blob))
    return tokens


class NormalizationPipeline:
    def __init__(self, settings: Settings):
        self.settings = settings
        self.settings.ensure_dirs()
        self.index = DocumentIndex(settings.manifest_path())

    def output_path(self, document_id: str) -> Path:
        return self.settings.normalized_dir() / f"{document_id}.json"

    def normalize_record(self, record: ManifestRecord, *, force: bool = False) -> Path:
        output = self.output_path(record.document_id)
        if output.exists() and not force:
            return output
        path = Path(record.local_path)
        if not path.is_absolute():
            path = self.settings.root / path
        if not path.exists():
            raise FileNotFoundError(f"raw document not found: {path}")

        started = datetime.now(UTC)
        pages, warnings = extract_pages(path, self.settings, record.document_id)
        question_result = extract_questions(pages)
        answer_result = extract_answer_keys(
            pages,
            document_id=record.document_id,
            source_url=record.url,
            document_type=record.document_type,
        )
        finished = datetime.now(UTC)

        source_name = record.source_id
        try:
            source_name = get_source(self.settings, record.source_id).name
        except CatalogError:
            pass

        metadata = DocumentMetadata(
            title=record.title,
            banca=record.banca,
            year=record.year,
            concurso=record.concurso,
            cargo=record.cargo,
            exam_type=EXAM_TYPES.get(record.source_id, "concurso"),
            document_type=record.document_type,
            external_id=record.external_id or record.document_id,
            group_id=record.group_id,
            notes=[
                f"source_id={record.source_id}",
                f"origin_url={record.url}",
            ],
        )
        provenance = Provenance(
            source_id=record.source_id,
            source_name=source_name,
            banca=record.banca,
            origin_url=record.url,
            landing_url=record.landing_url,
            fetched_at=record.fetched_at,
            sha256=record.sha256,
            size_bytes=record.size_bytes,
            license_status=record.license_status,
            license_note=record.license_note,
            redistribution=record.redistribution,
        )
        all_warnings = [*warnings, *question_result.warnings, *answer_result.warnings]
        extraction = ExtractionInfo(
            extractor="pymupdf-structure+heuristic-parser",
            extractor_version=__version__,
            started_at=started,
            finished_at=finished,
            page_count=len(pages),
            question_count=len(question_result.questions),
            answer_key_count=sum(len(key.entries) for key in answer_result.answer_keys),
            warnings=all_warnings,
        )
        document = ExamDocument(
            document_id=record.document_id,
            metadata=metadata,
            provenance=provenance,
            pages=pages,
            questions=question_result.questions,
            answer_keys=answer_result.answer_keys,
            extraction=extraction,
            review=ReviewInfo(
                status="automatic",
                notes=["machine extraction; never ground truth until reviewed"],
            ),
        )
        self._write(output, document)
        log.info(
            "normalized document",
            extra={
                "document_id": record.document_id,
                "pages": len(pages),
                "questions": len(document.questions),
                "answer_entries": extraction.answer_key_count,
            },
        )
        return output

    def normalize_all(
        self,
        records: Iterable[ManifestRecord] | None = None,
        *,
        limit: int | None = None,
        force: bool = False,
        source_id: str | None = None,
    ) -> list[Path]:
        if records is None:
            records = self.index.downloaded(source_id)
        selected = [
            record
            for record in records
            if record.status == "downloaded" and record.content_type == "application/pdf"
        ]
        if source_id:
            selected = [record for record in selected if record.source_id == source_id]
        if limit is not None:
            selected = selected[:limit]
        outputs: list[Path] = []
        for record in selected:
            try:
                outputs.append(self.normalize_record(record, force=force))
            except Exception as exc:
                log.exception(
                    "normalization failed",
                    extra={"document_id": record.document_id, "error": str(exc)},
                )
        return outputs

    def load_documents(self) -> list[ExamDocument]:
        documents: list[ExamDocument] = []
        for path in sorted(self.settings.normalized_dir().glob("*.json")):
            try:
                documents.append(ExamDocument.model_validate_json(path.read_text(encoding="utf-8")))
            except Exception as exc:
                log.warning(
                    "invalid normalized document", extra={"path": str(path), "error": str(exc)}
                )
        return documents

    def associate_answer_keys(self) -> list[tuple[str, str, int]]:
        """Attach gabarito documents to prova documents inside a group.

        The operation is intentionally conservative: when a group contains
        several answer keys and variant tokens do not isolate exactly one key,
        the association is skipped and a warning is written instead of guessing.
        """

        documents = self.load_documents()
        grouped: dict[str, list[ExamDocument]] = defaultdict(list)
        for document in documents:
            if document.metadata.group_id:
                grouped[document.metadata.group_id].append(document)

        associations: list[tuple[str, str, int]] = []
        for group_id, group in grouped.items():
            proofs = [doc for doc in group if doc.metadata.document_type == "prova"]
            keys = [
                doc for doc in group if doc.metadata.document_type == "gabarito" and doc.answer_keys
            ]
            if not proofs or not keys:
                continue
            for proof in proofs:
                proof_tokens = variant_tokens(proof.metadata.title, proof.provenance.origin_url)
                candidates: list[ExamDocument] = []
                for key in keys:
                    key_tokens = variant_tokens(key.metadata.title, key.provenance.origin_url)
                    if (
                        len(keys) == 1
                        or not proof_tokens
                        or not key_tokens
                        or proof_tokens & key_tokens
                    ):
                        candidates.append(key)
                if len(candidates) > 1:
                    # A concurso may publish a preliminary and a definitive
                    # answer key.  Prefer the definitive one when the variant
                    # tokens cannot distinguish them.
                    ranked = [
                        (
                            0
                            if "definitiv"
                            in f"{key.metadata.title} {key.provenance.origin_url}".lower()
                            else 1
                            if "preliminar"
                            in f"{key.metadata.title} {key.provenance.origin_url}".lower()
                            else 2,
                            key,
                        )
                        for key in candidates
                    ]
                    best_rank = min(rank for rank, _ in ranked)
                    best = [key for rank, key in ranked if rank == best_rank]
                    if len(best) == 1:
                        candidates = best
                if len(candidates) != 1:
                    warning = (
                        "answer-key association skipped: "
                        f"{len(candidates)} candidates in group {group_id}"
                    )
                    if warning not in proof.extraction.warnings:
                        proof.extraction.warnings.append(warning)
                    self._write(self.output_path(proof.document_id), proof)
                    continue
                key = candidates[0]
                if any(
                    item.document_id == key.document_id and item.method == "associated"
                    for item in proof.answer_keys
                ):
                    continue
                for answer_key in key.answer_keys:
                    associated = answer_key.model_copy(
                        update={
                            "document_id": key.document_id,
                            "source_url": key.provenance.origin_url,
                            "method": "associated",
                            "warnings": [
                                *answer_key.warnings,
                                f"associated automatically by group_id={group_id}",
                            ],
                        }
                    )
                    proof.answer_keys.append(associated)
                    associations.append(
                        (proof.document_id, key.document_id, len(associated.entries))
                    )
                proof.extraction.answer_key_count = sum(
                    len(item.entries) for item in proof.answer_keys
                )
                warning = f"answer key associated from document {key.document_id}"
                if warning not in proof.extraction.warnings:
                    proof.extraction.warnings.append(warning)
                self._write(self.output_path(proof.document_id), proof)
        if associations:
            log.info("associated answer keys", extra={"count": len(associations)})
        return associations

    def _write(self, path: Path, document: ExamDocument) -> None:
        path.parent.mkdir(parents=True, exist_ok=True)
        tmp = path.with_suffix(path.suffix + ".part")
        tmp.write_text(
            json.dumps(document.model_dump(mode="json"), ensure_ascii=False),
            encoding="utf-8",
        )
        tmp.replace(path)
