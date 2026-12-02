"""Source catalogue loading and policy validation."""

from __future__ import annotations

import json
from pathlib import Path

from .config import Settings
from .models import SourceEntry


class CatalogError(RuntimeError):
    pass


def catalog_path(settings: Settings) -> Path:
    return settings.sources_dir / "catalog.json"


def load_catalog(settings: Settings) -> list[SourceEntry]:
    path = catalog_path(settings)
    if not path.exists():
        raise CatalogError(f"source catalogue not found: {path}")
    payload = json.loads(path.read_text(encoding="utf-8"))
    entries = [SourceEntry.model_validate(item) for item in payload["sources"]]
    validate_catalog(entries, settings)
    return entries


def get_source(settings: Settings, source_id: str) -> SourceEntry:
    for entry in load_catalog(settings):
        if entry.id == source_id:
            return entry
    known = ", ".join(e.id for e in load_catalog(settings))
    raise CatalogError(f"unknown source {source_id!r}; known sources: {known}")


def validate_catalog(entries: list[SourceEntry], settings: Settings) -> None:
    ids = [entry.id for entry in entries]
    if len(ids) != len(set(ids)):
        raise CatalogError("source ids must be unique")
    for entry in entries:
        if entry.collection == "automated":
            if not entry.collector:
                raise CatalogError(f"{entry.id}: automated source requires a collector")
            if entry.robots_decision == "disallow":
                raise CatalogError(f"{entry.id}: automated source is disallowed by robots.txt")
        if entry.collection == "curated_manifest" and not entry.collector:
            raise CatalogError(f"{entry.id}: curated_manifest requires a collector")
        if entry.collection in {"manual_only", "not_permitted"} and entry.collector:
            raise CatalogError(f"{entry.id}: {entry.collection} must not declare a collector")
        if entry.collector == "manifest":
            manifest = settings.sources_dir / "manifests" / f"{entry.id}.json"
            if not manifest.exists():
                raise CatalogError(f"{entry.id}: missing manifest {manifest}")
        if not entry.evidence:
            raise CatalogError(f"{entry.id}: at least one verification evidence item is required")


def source_index(entries: list[SourceEntry]) -> dict[str, SourceEntry]:
    return {entry.id: entry for entry in entries}
