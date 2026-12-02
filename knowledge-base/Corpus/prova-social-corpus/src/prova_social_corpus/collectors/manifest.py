"""Collector for curated manifests.

A manifest is a reviewed list of direct URLs published by an official source.
It exists for sources that publish stable PDFs but do not expose a stable,
machine-readable archive index (currently FUVEST).  The collector never
guesses URLs: every entry must be in the manifest and the source catalogue
must declare ``collection = "curated_manifest"``.
"""

from __future__ import annotations

import json
from collections.abc import Iterator

from ..models import DocumentRef
from ..sources import get_source
from .base import BaseCollector


class ManifestCollector(BaseCollector):
    def __init__(self, settings, *, source_id: str, fetcher=None):
        self.source_id = source_id
        super().__init__(settings, fetcher=fetcher)
        self.entry = get_source(settings, source_id)

    def discover(self) -> Iterator[DocumentRef]:
        path = self.settings.sources_dir / "manifests" / f"{self.source_id}.json"
        payload = json.loads(path.read_text(encoding="utf-8"))
        for item in payload.get("documents", []):
            ref = DocumentRef.model_validate(item)
            if ref.source_id != self.source_id:
                raise ValueError(f"manifest entry has source_id={ref.source_id!r}")
            yield ref
