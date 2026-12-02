from __future__ import annotations

from datetime import UTC, datetime

from prova_social_corpus.models import DocumentRef, ManifestRecord
from prova_social_corpus.storage import (
    DocumentIndex,
    RawStore,
    content_id,
    load_records,
    slugify,
)


def _ref(url: str = "https://example.test/prova.pdf") -> DocumentRef:
    return DocumentRef(
        source_id="teste",
        banca="Banca Ácida",
        url=url,
        title="Prova de teste",
        external_id="teste:1",
        document_type="prova",
        year=2026,
        group_id="teste:2026",
        license_status="synthetic",
        license_note="teste",
    )


def test_slugify_and_content_id_are_deterministic() -> None:
    assert slugify("Banca Ácida — 2026") == "banca-acida-2026"
    assert slugify("!!!") == "document"
    assert len(slugify("a" * 200)) == 60
    assert content_id("a" * 64) == "doc_" + "a" * 20


def test_raw_store_writes_pdf_sidecar_and_manifest(settings) -> None:
    store = RawStore(settings)
    ref = _ref()
    data = b"%PDF-1.7 synthetic"
    record = store.store_bytes(ref, data, sha256="f" * 64, content_type="application/pdf")

    path = settings.root / record.local_path
    assert path.read_bytes() == data
    sidecar = path.with_suffix(".pdf.meta.json")
    assert sidecar.exists()
    assert record.redistribution == "allowed"
    assert record.banca == "Banca Ácida"
    assert "Banca-Acida" not in record.local_path

    index = DocumentIndex(settings.manifest_path())
    index.append(record)
    assert index.find(ref.url) == record
    assert index.find("https://other.test/x.pdf", "f" * 64) == record
    assert index.downloaded("teste") == [record]
    assert load_records([settings.manifest_path()])[0].document_id == record.document_id


def test_document_index_deduplicates_by_url_and_sha(settings) -> None:
    path = settings.manifest_path()
    index = DocumentIndex(path)
    now = datetime.now(UTC)
    base = dict(
        source_id="teste",
        banca="Teste",
        title="Prova",
        sha256="a" * 64,
        size_bytes=10,
        content_type="application/pdf",
        fetched_at=now,
        local_path="datasets/raw/teste/2026/doc.pdf",
        document_type="prova",
        year=2026,
        external_id="teste:1",
    )
    first = ManifestRecord(document_id="doc_a", url="https://example.test/a.pdf", **base)
    index.append(first)
    assert index.find("https://example.test/a.pdf") == first
    assert index.find("https://example.test/other.pdf", "a" * 64) == first

    duplicate = ManifestRecord(document_id="doc_a", url="https://example.test/a.pdf", **base)
    index.append(duplicate)
    # Appending is append-only, but lookups keep the first downloaded record.
    assert index.find("https://example.test/a.pdf") == first
    assert len(index.downloaded()) == 2


def test_error_records_are_not_used_for_dedupe(settings) -> None:
    index = DocumentIndex(settings.manifest_path())
    now = datetime.now(UTC)
    error = ManifestRecord(
        document_id="doc_err",
        source_id="teste",
        banca="Teste",
        title="Prova",
        url="https://example.test/retry.pdf",
        sha256="",
        size_bytes=0,
        content_type="",
        fetched_at=now,
        local_path="",
        status="error",
        error="transient",
    )
    index.append(error)
    assert index.find("https://example.test/retry.pdf") is None
    assert index.downloaded() == []
