"""Collector registry.

Only sources declared as ``automated`` or ``curated_manifest`` in the
catalogue are buildable.  Manual-only and not-permitted sources deliberately
have no collector class.
"""

from __future__ import annotations

from collections.abc import Callable

from ..config import Settings
from ..models import SourceEntry
from ..sources import load_catalog
from .base import BaseCollector, PolicyError
from .cebraspe import CebraspeCollector
from .fgv import FgvCollector
from .inep import InepEnemCollector
from .manifest import ManifestCollector
from .quadrix import QuadrixCollector

CollectorFactory = Callable[..., BaseCollector]

COLLECTORS: dict[str, type[BaseCollector]] = {
    "inep": InepEnemCollector,
    "fgv": FgvCollector,
    "cebraspe": CebraspeCollector,
    "quadrix": QuadrixCollector,
}

COLLECTOR_IDS = tuple(sorted(COLLECTORS)) + ("manifest",)


def build_collector(settings: Settings, entry: SourceEntry, **kwargs: object) -> BaseCollector:
    """Instantiate the collector declared by a catalogue entry."""

    if entry.collection in {"manual_only", "not_permitted"}:
        raise PolicyError(f"{entry.id}: collection mode {entry.collection!r} is not automated")
    if entry.collector == "manifest":
        return ManifestCollector(settings, source_id=entry.id, **kwargs)
    if entry.collector in COLLECTORS:
        return COLLECTORS[entry.collector](settings, **kwargs)
    raise PolicyError(f"{entry.id}: unknown collector {entry.collector!r}")


def collectable_sources(settings: Settings) -> list[SourceEntry]:
    return [
        entry
        for entry in load_catalog(settings)
        if entry.collection in {"automated", "curated_manifest"}
    ]


__all__ = [
    "COLLECTORS",
    "COLLECTOR_IDS",
    "BaseCollector",
    "PolicyError",
    "build_collector",
    "collectable_sources",
]
