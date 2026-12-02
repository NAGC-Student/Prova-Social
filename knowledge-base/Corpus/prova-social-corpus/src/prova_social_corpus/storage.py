"""Local raw storage, content-addressed IDs and the append-only manifest."""

from __future__ import annotations

import json
import re
import unicodedata
from collections.abc import Iterable
from datetime import UTC, datetime
from pathlib import Path

from .config import Settings
from .logging_utils import get_logger
from .models import DocumentRef, ManifestRecord

log = get_logger(__name__)


def slugify(value: str, max_length: int = 60) -> str:
    normalized = unicodedata.normalize("NFKD", value).encode("ascii", "ignore").decode("ascii")
    normalized = re.sub(r"[^a-zA-Z0-9]+", "-", normalized).strip("-").lower()
    return (normalized or "document")[:max_length].strip("-")


def content_id(sha256: str) -> str:
    return f"doc_{sha256[:20]}"


class DocumentIndex:
    """Append-only JSONL index with in-memory dedupe by URL and SHA-256."""

    def __init__(self, path: Path):
        self.path = path
        self.records: list[ManifestRecord] = []
        self._by_url: dict[str, ManifestRecord] = {}
        self._by_sha: dict[str, ManifestRecord] = {}
        self._load()

    def _load(self) -> None:
        if not self.path.exists():
            return
        for line in self.path.read_text(encoding="utf-8").splitlines():
            if not line.strip():
                continue
            try:
                record = ManifestRecord.model_validate_json(line)
            except Exception as exc:  # pragma: no cover - corrupted local state
                log.warning("ignoring invalid manifest line", extra={"error": str(exc)})
                continue
            self.records.append(record)
            if record.status == "downloaded":
                self._by_url.setdefault(record.url, record)
                self._by_sha.setdefault(record.sha256, record)

    def find(self, url: str, sha256: str | None = None) -> ManifestRecord | None:
        if url in self._by_url:
            return self._by_url[url]
        if sha256 and sha256 in self._by_sha:
            return self._by_sha[sha256]
        return None

    def append(self, record: ManifestRecord) -> None:
        self.path.parent.mkdir(parents=True, exist_ok=True)
        with self.path.open("a", encoding="utf-8") as handle:
            handle.write(record.model_dump_json() + "\n")
        self.records.append(record)
        if record.status == "downloaded":
            self._by_url.setdefault(record.url, record)
            self._by_sha.setdefault(record.sha256, record)

    def downloaded(self, source_id: str | None = None) -> list[ManifestRecord]:
        return [
            r
            for r in self.records
            if r.status == "downloaded" and (source_id is None or r.source_id == source_id)
        ]


class RawStore:
    def __init__(self, settings: Settings):
        self.settings = settings

    def target_path(self, ref: DocumentRef, document_id: str, suffix: str = ".pdf") -> Path:
        year = str(ref.year) if ref.year else "unknown-year"
        return self.settings.raw_dir() / slugify(ref.banca) / year / f"{document_id}{suffix}"

    def write_sidecar(self, path: Path, record: ManifestRecord) -> Path:
        sidecar = path.with_suffix(path.suffix + ".meta.json")
        sidecar.write_text(
            json.dumps(record.model_dump(mode="json"), ensure_ascii=False, indent=2) + "\n",
            encoding="utf-8",
        )
        return sidecar

    def store_bytes(
        self,
        ref: DocumentRef,
        data: bytes,
        *,
        sha256: str,
        content_type: str,
        final_url: str | None = None,
        container: str | None = None,
        suffix: str = ".pdf",
    ) -> ManifestRecord:
        document_id = content_id(sha256)
        path = self.target_path(ref, document_id, suffix=suffix)
        path.parent.mkdir(parents=True, exist_ok=True)
        if not path.exists():
            tmp = path.with_suffix(path.suffix + ".part")
            tmp.write_bytes(data)
            tmp.replace(path)
        record = ManifestRecord(
            document_id=document_id,
            source_id=ref.source_id,
            banca=ref.banca,
            title=ref.title,
            url=final_url or ref.url,
            sha256=sha256,
            size_bytes=len(data),
            content_type=content_type,
            fetched_at=datetime.now(UTC),
            local_path=str(path.relative_to(self.settings.root)),
            document_type=ref.document_type,
            year=ref.year,
            concurso=ref.concurso,
            cargo=ref.cargo,
            group_id=ref.group_id,
            external_id=ref.external_id,
            landing_url=ref.landing_url,
            license_status=ref.license_status,
            license_note=ref.license_note,
            redistribution=(
                "allowed"
                if ref.license_status == "synthetic"
                else "not_allowed"
                if ref.license_status == "public_download"
                else "unknown"
            ),
            status="downloaded",
            container=container,
        )
        self.write_sidecar(path, record)
        return record

    def store_file(
        self,
        ref: DocumentRef,
        path: Path,
        sha256: str,
        content_type: str,
        *,
        delete_source: bool = True,
    ) -> ManifestRecord:
        record = self.store_bytes(
            ref,
            path.read_bytes(),
            sha256=sha256,
            content_type=content_type,
            suffix=path.suffix or ".pdf",
        )
        if delete_source:
            path.unlink(missing_ok=True)
        return record


def load_records(paths: Iterable[Path]) -> list[ManifestRecord]:
    records: list[ManifestRecord] = []
    for path in paths:
        if path.is_dir():
            files = sorted(path.glob("*.json"))
        else:
            files = [path]
        for file in files:
            data = json.loads(file.read_text(encoding="utf-8"))
            if isinstance(data, list):
                records.extend(ManifestRecord.model_validate(item) for item in data)
            else:
                records.append(ManifestRecord.model_validate(data))
    return records
