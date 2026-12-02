from __future__ import annotations

import json

import pytest

from prova_social_corpus.collectors import build_collector, collectable_sources
from prova_social_corpus.collectors.base import PolicyError
from prova_social_corpus.models import SourceEntry
from prova_social_corpus.sources import CatalogError, get_source, load_catalog


def test_catalogue_is_valid_and_has_unique_ids(project_settings) -> None:
    entries = load_catalog(project_settings)
    assert len(entries) >= 10
    ids = [entry.id for entry in entries]
    assert len(ids) == len(set(ids))
    for entry in entries:
        assert isinstance(entry, SourceEntry)
        assert entry.verified_at
        assert entry.base_url.startswith("https://")
        if entry.collection in {"manual_only", "not_permitted"}:
            assert entry.collector is None or entry.collection != "not_permitted"


def test_every_automated_source_declares_a_buildable_collector(project_settings) -> None:
    entries = load_catalog(project_settings)
    automated = [entry for entry in entries if entry.collection == "automated"]
    curated = [entry for entry in entries if entry.collection == "curated_manifest"]
    assert automated and curated
    for entry in automated + curated:
        assert entry.collector
        # Building opens no network connection; it only validates policy.
        collector = build_collector(project_settings, entry)
        collector.close()
        assert collector.entry.id == entry.id


def test_manifest_source_is_not_buildable(project_settings) -> None:
    entry = SourceEntry(
        id="blocked",
        name="Blocked",
        banca="Blocked",
        category="official",
        base_url="https://example.test",
        collection="not_permitted",
        verified_at="2026-11-01",
    )
    with pytest.raises(PolicyError):
        build_collector(project_settings, entry)


def test_get_source_and_unknown_source(project_settings) -> None:
    entry = get_source(project_settings, "fuvest")
    assert entry.banca == "FUVEST"
    with pytest.raises(CatalogError):
        get_source(project_settings, "does-not-exist")


def test_fuvest_manifest_only_contains_verified_official_urls(project_settings) -> None:
    path = project_settings.sources_dir / "manifests" / "fuvest.json"
    payload = json.loads(path.read_text(encoding="utf-8"))
    documents = payload["documents"]
    assert len(documents) >= 5
    for item in documents:
        assert item["source_id"] == "fuvest"
        assert item["url"].startswith("https://www.fuvest.br/")
        assert item["license_status"] == "public_download"
        assert item["document_type"] in {"prova", "gabarito"}
        assert item["group_id"]


def test_collectable_sources_exclude_disallowed_modes(project_settings) -> None:
    entries = collectable_sources(project_settings)
    assert all(entry.collection in {"automated", "curated_manifest"} for entry in entries)
    assert {entry.id for entry in entries} >= {"inep_enem", "fgv", "cebraspe", "quadrix", "fuvest"}
