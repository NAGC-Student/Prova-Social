"""INEP / ENEM collector.

Verified source:
  https://www.gov.br/inep/pt-br/areas-de-atuacao/avaliacao-e-exames-educacionais/enem/provas-e-gabaritos
The page exposes year tabs via ``data-url``; each tab lists PDFs on
``download.inep.gov.br``.  Some networks receive an incomplete TLS chain from
that download host, so verification is never disabled implicitly.
"""

from __future__ import annotations

import re
from collections.abc import Iterator
from urllib.parse import urlparse

from ..html_utils import anchors, tab_urls
from ..models import DocumentRef
from .base import BaseCollector

EXCLUDE_MARKERS = (
    "_nvda",
    "_dosvox",
    "_libras",
    "braille",
    "_ampliada",
    "superampliada",
    "atendimento_especializado",
    "atendimento especializado",
    "_ledor",
    "_eletronica",
    "_cd9",
    "_cd10",
)


class InepEnemCollector(BaseCollector):
    source_id = "inep_enem"
    index_url = (
        "https://www.gov.br/inep/pt-br/areas-de-atuacao/"
        "avaliacao-e-exames-educacionais/enem/provas-e-gabaritos"
    )

    def __init__(self, settings, *, fetcher=None, max_years: int = 6, max_per_year: int = 12):
        super().__init__(settings, fetcher=fetcher)
        self.max_years = max_years
        self.max_per_year = max_per_year

    def discover(self) -> Iterator[DocumentRef]:
        response = self.fetcher.get(self.index_url)
        response.raise_for_status()
        years: list[tuple[int, str]] = []
        for url in tab_urls(response.text, "/provas-e-gabaritos/20"):
            match = re.search(r"/(20\d{2})/?$", url)
            if match:
                years.append((int(match.group(1)), url))
        years = sorted(set(years), reverse=True)[: self.max_years]

        for year, year_url in years:
            page = self.fetcher.get(year_url)
            page.raise_for_status()
            seen: set[str] = set()
            emitted = 0
            for anchor in anchors(page.text, year_url):
                url = anchor.href
                parsed = urlparse(url)
                if not url.lower().endswith(".pdf"):
                    continue
                filename = parsed.path.rsplit("/", 1)[-1]
                if filename.lower() in seen:
                    continue
                seen.add(filename.lower())
                if any(marker in filename.lower() for marker in EXCLUDE_MARKERS):
                    continue
                if "download.inep.gov.br" not in (parsed.hostname or ""):
                    continue
                is_key = "GB_" in filename or "gabarito" in anchor.text.lower()
                title = anchor.text or filename
                day = re.search(r"_D(\d)(?=[_.]|$)", filename, re.IGNORECASE)
                booklet = re.search(r"_CD(\d)(?=[_.]|$)", filename, re.IGNORECASE)
                group = f"enem:{year}"
                if day:
                    group += f":D{day.group(1)}"
                if booklet:
                    group += f":CD{booklet.group(1)}"
                yield DocumentRef(
                    source_id=self.source_id,
                    banca="INEP",
                    url=url,
                    title=title,
                    external_id=filename,
                    document_type="gabarito" if is_key else "prova",
                    year=year,
                    concurso="ENEM",
                    cargo=None,
                    group_id=group,
                    landing_url=year_url,
                    license_status="public_download",
                    license_note=(
                        "Documento público do INEP. Acesso aberto para download; "
                        "não foi localizada licença explícita de redistribuição."
                    ),
                )
                emitted += 1
                if emitted >= self.max_per_year:
                    break
