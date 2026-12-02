"""FGV Conhecimento collector.

Verified:
  https://conhecimento.fgv.br/concursos
  https://conhecimento.fgv.br/concursos/<slug>
  https://conhecimento.fgv.br/sites/default/files/concursos/*.pdf

The listing is server-rendered and paginated with ``?page=N``.  Only PDFs
explicitly linked from a concurso page are collected; no URL is guessed.
"""

from __future__ import annotations

import re
from collections.abc import Iterator
from urllib.parse import urlparse

from ..html_utils import anchors, first_year, page_title
from ..models import DocumentRef
from .base import BaseCollector

EXCLUDE_WORDS = (
    "resultado",
    "edital",
    "retifica",
    "convoc",
    "cronograma",
    "recurso",
    "homolog",
    "comunicado",
    "portaria",
    "orienta",
    "isencao",
    "isenção",
    "nota de esclarecimento",
    "demanda",
    "relacao de candidatos",
    "relação de candidatos",
    "curso de formacao",
    "curso de formação",
)


def year_from_slug(slug: str) -> int | None:
    match = re.search(r"(20\d{2})", slug)
    if match:
        return int(match.group(1))
    match = re.search(r"(\d{2})$", slug)
    if match:
        value = int(match.group(1))
        if 0 <= value <= 40:
            return 2000 + value
    return None


class FgvCollector(BaseCollector):
    source_id = "fgv"
    base_url = "https://conhecimento.fgv.br"
    listing_url = "https://conhecimento.fgv.br/concursos"

    def __init__(self, settings, *, fetcher=None, max_pages: int = 4, max_per_concurso: int = 6):
        super().__init__(settings, fetcher=fetcher)
        self.max_pages = max_pages
        self.max_per_concurso = max_per_concurso

    def _concurso_slugs(self) -> list[str]:
        found: list[str] = []
        seen: set[str] = set()
        for page_number in range(self.max_pages):
            url = self.listing_url if page_number == 0 else f"{self.listing_url}?page={page_number}"
            response = self.fetcher.get(url)
            if response.status_code >= 400:
                break
            page_slugs: list[str] = []
            for anchor in anchors(response.text, self.base_url):
                path = urlparse(anchor.href).path
                if not re.fullmatch(r"/concursos/[a-zA-Z0-9._-]+", path):
                    continue
                slug = path.rsplit("/", 1)[-1]
                if slug in {"nosso-portfolio"} or slug in seen:
                    continue
                seen.add(slug)
                page_slugs.append(slug)
            if not page_slugs:
                break
            found.extend(page_slugs)
        return found

    def discover(self) -> Iterator[DocumentRef]:
        for slug in self._concurso_slugs():
            landing = f"{self.base_url}/concursos/{slug}"
            response = self.fetcher.get(landing)
            if response.status_code >= 400:
                continue
            title = page_title(response.text)
            year = first_year(slug) or year_from_slug(slug)
            emitted = 0
            seen_urls: set[str] = set()
            for anchor in anchors(response.text, landing):
                url = anchor.href
                if not url.lower().endswith(".pdf") or url in seen_urls:
                    continue
                host = (urlparse(url).hostname or "").lower()
                if host not in {"conhecimento.fgv.br", "www.conhecimento.fgv.br"}:
                    continue
                blob = f"{anchor.text} {urlparse(url).path.rsplit('/', 1)[-1]}".lower()
                if any(word in blob for word in EXCLUDE_WORDS):
                    continue
                is_key = "gabarito" in blob
                is_exam = (
                    "tipo" in blob or "caderno" in blob or ("prova" in blob and "objetiva" in blob)
                )
                if not (is_key or is_exam):
                    continue
                seen_urls.add(url)
                group = f"fgv:{slug}"
                yield DocumentRef(
                    source_id=self.source_id,
                    banca="FGV",
                    url=url,
                    title=anchor.text or urlparse(url).path.rsplit("/", 1)[-1],
                    external_id=f"{slug}:{urlparse(url).path.rsplit('/', 1)[-1]}",
                    document_type="gabarito" if is_key else "prova",
                    year=year,
                    concurso=title or slug,
                    cargo=None,
                    group_id=group,
                    landing_url=landing,
                    license_status="public_download",
                    license_note=(
                        "Documento publicado pela FGV Conhecimento. Termos de uso da FGV; "
                        "redistribuição não presumida."
                    ),
                )
                emitted += 1
                if emitted >= self.max_per_concurso:
                    break
