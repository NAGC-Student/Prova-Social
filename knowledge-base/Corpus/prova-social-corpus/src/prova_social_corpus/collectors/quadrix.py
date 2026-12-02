"""Quadrix collector.

Verified:
  https://quadrix.org.br/
  https://quadrix.org.br/informacoes/<id>/
  https://anexos-r2.selecao.net.br/uploads/861/concursos/<id>/anexos/<uuid>.pdf|.zip

Quadrix publishes "Provas aplicadas" as a ZIP and separate answer-key PDFs.
robots.txt declares ``Content-Signal: ai-train=no, use=reference``; the
catalogue therefore treats this as reference-only research material and the
repository does not redistribute the files.
"""

from __future__ import annotations

import re
from collections.abc import Iterator
from urllib.parse import urlparse

from ..html_utils import anchors, first_year, page_title, visible_text
from ..models import DocumentRef
from .base import BaseCollector


class QuadrixCollector(BaseCollector):
    source_id = "quadrix"
    base_url = "https://quadrix.org.br"

    def __init__(self, settings, *, fetcher=None, max_concursos: int = 8, max_files: int = 8):
        super().__init__(settings, fetcher=fetcher)
        self.max_concursos = max_concursos
        self.max_files = max_files
        self.listing_pages = 3

    def _concurso_ids(self) -> list[str]:
        ids: list[str] = []
        seen: set[str] = set()
        pages = [self.base_url + "/"]
        pages.extend(
            f"{self.base_url}/index/3/?&ord=&dir=&pg={page}&q=&pp=10"
            for page in range(1, self.listing_pages + 1)
        )
        for page_url in pages:
            response = self.fetcher.get(page_url)
            if response.status_code >= 400:
                continue
            for anchor in anchors(response.text, self.base_url):
                match = re.fullmatch(r"/informacoes/(\d+)/?", urlparse(anchor.href).path)
                if match and match.group(1) not in seen:
                    seen.add(match.group(1))
                    ids.append(match.group(1))
        return ids

    def discover(self) -> Iterator[DocumentRef]:
        for concurso_id in self._concurso_ids()[: self.max_concursos]:
            landing = f"{self.base_url}/informacoes/{concurso_id}/"
            response = self.fetcher.get(landing)
            if response.status_code >= 400:
                continue
            title = page_title(response.text) or f"Quadrix {concurso_id}"
            text_sample = visible_text(response.text)[:5000]
            year = first_year(title, text_sample)
            emitted = 0
            seen_urls: set[str] = set()
            for anchor in anchors(response.text, landing):
                url = anchor.href
                lower_text = anchor.text.lower()
                if url in seen_urls:
                    continue
                is_key = (
                    url.lower().endswith(".pdf")
                    and "gabarito" in lower_text
                    and not any(
                        word in lower_text
                        for word in ("justificativa", "anula", "alteração", "retifica")
                    )
                )
                is_exam = (
                    url.lower().endswith(".zip")
                    and "provas aplicadas" in lower_text
                    and "libras" not in lower_text
                    and "acessibilidade" not in lower_text
                )
                if not (is_key or is_exam):
                    continue
                seen_urls.add(url)
                yield DocumentRef(
                    source_id=self.source_id,
                    banca="Quadrix",
                    url=url,
                    title=anchor.text or title,
                    external_id=f"{concurso_id}:{urlparse(url).path.rsplit('/', 1)[-1]}",
                    document_type="gabarito" if is_key else "prova",
                    year=year,
                    concurso=title,
                    cargo=None,
                    group_id=f"quadrix:{concurso_id}",
                    landing_url=landing,
                    license_status="public_download",
                    license_note=(
                        "Documento publicado para download pela Quadrix. "
                        "robots.txt sinaliza ai-train=no; uso apenas como referência de pesquisa."
                    ),
                )
                emitted += 1
                if emitted >= self.max_files:
                    break
