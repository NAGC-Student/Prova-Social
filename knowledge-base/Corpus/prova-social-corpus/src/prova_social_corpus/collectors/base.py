"""Shared collector behaviour: discovery, robots, download, dedupe, provenance."""

from __future__ import annotations

import hashlib
import uuid
import zipfile
from abc import ABC, abstractmethod
from collections.abc import Iterator
from datetime import UTC, datetime
from pathlib import Path

from ..config import Settings
from ..http_client import Fetcher, FetchError
from ..logging_utils import get_logger
from ..models import (
    CollectionSummary,
    DocumentRef,
    ManifestRecord,
    SourceEntry,
)
from ..robots import RobotsChecker
from ..sources import get_source
from ..storage import DocumentIndex, RawStore, content_id, slugify

log = get_logger(__name__)


class PolicyError(RuntimeError):
    """Raised when a source policy forbids an operation."""


class BaseCollector(ABC):
    source_id: str = ""

    def __init__(self, settings: Settings, *, fetcher: Fetcher | None = None):
        self.settings = settings
        self.settings.ensure_dirs()
        self.entry: SourceEntry = get_source(settings, self.source_id)
        self.fetcher = fetcher or Fetcher(settings)
        self.robots = RobotsChecker(self.fetcher)
        self.index = DocumentIndex(settings.manifest_path())
        self.store = RawStore(settings)
        self._budget = 0
        # A single ZIP may contain dozens of booklets from one concurso.  The
        # collector samples a few of them instead of letting one archive
        # exhaust the whole budget and hide answer keys from other concursos.
        self.zip_member_limit = 3

    @abstractmethod
    def discover(self) -> Iterator[DocumentRef]:
        """Yield document references discovered on the source."""

    def close(self) -> None:
        self.fetcher.close()

    def __enter__(self) -> BaseCollector:
        return self

    def __exit__(self, *exc: object) -> None:
        self.close()

    def _assert_policy(self) -> None:
        if self.entry.collection == "not_permitted":
            raise PolicyError(f"{self.source_id}: source does not permit automated collection")
        if self.entry.collection == "manual_only":
            raise PolicyError(
                f"{self.source_id}: manual-only source; use `psc import-local` with a legally obtained file"
            )

    def collect(self, limit: int = 50, document_types: set[str] | None = None) -> CollectionSummary:
        self._assert_policy()
        start = datetime.now(UTC)
        summary = CollectionSummary(source_id=self.source_id, started_at=start, finished_at=start)
        self._budget = limit
        try:
            refs = list(self.discover())
        except Exception as exc:
            log.error("discovery failed", extra={"source": self.source_id, "error": str(exc)})
            raise
        if document_types:
            refs = [ref for ref in refs if ref.document_type in document_types]
        summary.discovered = len(refs)
        log.info("discovered documents", extra={"source": self.source_id, "count": len(refs)})

        for ref in self._balanced(refs):
            if self._budget <= 0:
                break
            if self.index.find(ref.url):
                log.info("already in manifest", extra={"url": ref.url})
                summary.duplicates += 1
                continue
            try:
                records = self._collect_ref(ref)
            except (FetchError, PolicyError, zipfile.BadZipFile, ValueError, OSError) as exc:
                record = self._error_record(ref, str(exc))
                summary.records.append(record)
                summary.errors += 1
                log.warning("document unavailable", extra={"url": ref.url, "error": str(exc)})
                continue
            except Exception as exc:  # keep one bad document from aborting the batch
                record = self._error_record(ref, f"{type(exc).__name__}: {exc}")
                summary.records.append(record)
                summary.errors += 1
                log.exception("unexpected collector error", extra={"url": ref.url})
                continue
            for record in records:
                summary.records.append(record)
                if record.status == "downloaded":
                    summary.downloaded += 1
                elif record.status == "duplicate":
                    summary.duplicates += 1

        summary.finished_at = datetime.now(UTC)
        log.info(
            "collection finished",
            extra={
                "source": self.source_id,
                "downloaded": summary.downloaded,
                "duplicates": summary.duplicates,
                "errors": summary.errors,
            },
        )
        return summary

    def _balanced(self, refs: list[DocumentRef]) -> list[DocumentRef]:
        """Interleave documents across concursos and prefer provas over keys.

        Sources such as CEBRASPE list every answer key of an event before any
        exam booklet.  Taking the first N references would produce a corpus of
        answer keys only.  Round-robin over ``group_id`` plus a prova-first
        order inside each group keeps the sample diverse without discarding
        the source's own ordering when every document belongs to its own group.
        """

        groups: dict[str, list[DocumentRef]] = {}
        for ref in refs:
            key = ref.group_id or f"{ref.external_id}:{ref.url}"
            groups.setdefault(key, []).append(ref)

        priority = {"prova": 0, "gabarito": 1, "unknown": 2}
        for bucket in groups.values():
            bucket.sort(key=lambda item: priority.get(item.document_type, 2))

        ordered: list[DocumentRef] = []
        keys = list(groups)
        while True:
            progressed = False
            for key in keys:
                bucket = groups[key]
                if bucket:
                    ordered.append(bucket.pop(0))
                    progressed = True
            if not progressed:
                break
        return ordered

    def _collect_ref(self, ref: DocumentRef) -> list[ManifestRecord]:
        allowed, robots = self.robots.can_fetch(ref.url)
        if not allowed:
            raise PolicyError(f"robots.txt does not allow {ref.url} ({robots.detail})")

        if ref.url.lower().endswith(".zip"):
            return self._collect_zip(ref, crawl_delay=robots.crawl_delay)

        incoming = self._incoming_path(".pdf")
        download = self.fetcher.download(ref.url, incoming, crawl_delay=robots.crawl_delay)
        existing = self.index.find(ref.url, download.sha256)
        if existing:
            incoming.unlink(missing_ok=True)
            record = self._duplicate_record(ref, download, existing)
            self.index.append(record)
            log.info("duplicate content", extra={"url": ref.url, "sha256": download.sha256})
            return [record]

        record = self.store.store_file(ref, incoming, download.sha256, download.content_type)
        self.index.append(record)
        self._budget -= 1
        return [record]

    def _collect_zip(self, ref: DocumentRef, *, crawl_delay: float | None) -> list[ManifestRecord]:
        incoming = self._incoming_path(".zip")
        download = self.fetcher.download(
            ref.url,
            incoming,
            crawl_delay=crawl_delay,
            max_bytes=self.settings.max_bytes * 4,
        )
        existing = self.index.find(ref.url, download.sha256)
        if existing:
            incoming.unlink(missing_ok=True)
            record = self._duplicate_record(ref, download, existing)
            self.index.append(record)
            return [record]

        records: list[ManifestRecord] = []
        max_uncompressed = self.settings.max_bytes * 4
        try:
            with zipfile.ZipFile(incoming) as archive:
                members = [m for m in archive.infolist() if m.filename.lower().endswith(".pdf")]
                if not members:
                    raise ValueError("archive contains no PDF files")
                total = 0
                for member in members:
                    if self._budget <= 0:
                        break
                    if len(records) >= self.zip_member_limit:
                        log.info(
                            "archive member limit reached",
                            extra={
                                "url": ref.url,
                                "members": len(members),
                                "collected": len(records),
                            },
                        )
                        break
                    total += member.file_size
                    if total > max_uncompressed:
                        raise ValueError("archive exceeds uncompressed size limit")
                    data = archive.read(member)
                    sha256 = hashlib.sha256(data).hexdigest()
                    member_url = f"{ref.url}#{member.filename}"
                    existing_member = self.index.find(member_url, sha256)
                    if existing_member:
                        record = ManifestRecord(
                            document_id=existing_member.document_id,
                            source_id=ref.source_id,
                            banca=ref.banca,
                            title=f"{ref.title} — {Path(member.filename).stem}",
                            url=member_url,
                            sha256=sha256,
                            size_bytes=len(data),
                            content_type="application/pdf",
                            fetched_at=datetime.now(UTC),
                            local_path=existing_member.local_path,
                            document_type=ref.document_type,
                            year=ref.year,
                            concurso=ref.concurso,
                            cargo=ref.cargo,
                            group_id=ref.group_id,
                            external_id=f"{ref.external_id}#{member.filename}",
                            landing_url=ref.landing_url,
                            license_status=ref.license_status,
                            license_note=ref.license_note,
                            status="duplicate",
                            container=f"{ref.url} (archive sha256:{download.sha256})",
                            duplicate_of=existing_member.document_id,
                        )
                        self.index.append(record)
                        records.append(record)
                        continue
                    derived = ref.model_copy(
                        update={
                            "url": member_url,
                            "external_id": f"{ref.external_id}#{member.filename}",
                            "title": f"{ref.title} — {Path(member.filename).stem}",
                        }
                    )
                    record = self.store.store_bytes(
                        derived,
                        data,
                        sha256=sha256,
                        content_type="application/pdf",
                        container=f"{ref.url} (archive sha256:{download.sha256})",
                    )
                    self.index.append(record)
                    records.append(record)
                    self._budget -= 1
        finally:
            incoming.unlink(missing_ok=True)
        return records

    def _incoming_path(self, suffix: str) -> Path:
        incoming = self.settings.data_dir / "raw" / ".incoming"
        incoming.mkdir(parents=True, exist_ok=True)
        return incoming / f"{uuid.uuid4().hex}{suffix}"

    def _duplicate_record(
        self, ref: DocumentRef, download, existing: ManifestRecord
    ) -> ManifestRecord:
        return ManifestRecord(
            document_id=existing.document_id,
            source_id=ref.source_id,
            banca=ref.banca,
            title=ref.title,
            url=ref.url,
            sha256=download.sha256,
            size_bytes=download.size_bytes,
            content_type=download.content_type,
            fetched_at=datetime.now(UTC),
            local_path=existing.local_path,
            document_type=ref.document_type,
            year=ref.year,
            concurso=ref.concurso,
            cargo=ref.cargo,
            group_id=ref.group_id,
            external_id=ref.external_id,
            landing_url=ref.landing_url,
            license_status=ref.license_status,
            license_note=ref.license_note,
            status="duplicate",
            duplicate_of=existing.document_id,
        )

    def _error_record(self, ref: DocumentRef, message: str) -> ManifestRecord:
        digest = hashlib.sha256(ref.url.encode("utf-8")).hexdigest()
        record = ManifestRecord(
            document_id=content_id(digest),
            source_id=ref.source_id,
            banca=ref.banca,
            title=ref.title,
            url=ref.url,
            sha256="",
            size_bytes=0,
            content_type="",
            fetched_at=datetime.now(UTC),
            local_path="",
            document_type=ref.document_type,
            year=ref.year,
            concurso=ref.concurso,
            cargo=ref.cargo,
            group_id=ref.group_id,
            external_id=ref.external_id,
            landing_url=ref.landing_url,
            license_status=ref.license_status,
            license_note=ref.license_note,
            status="error",
            error=message[:2000],
        )
        self.index.append(record)
        return record

    def safe_filename(self, value: str, max_length: int = 80) -> str:
        return slugify(value, max_length=max_length)
