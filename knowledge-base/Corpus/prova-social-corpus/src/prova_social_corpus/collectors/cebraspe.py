"""CEBRASPE collector driven by the public JSON API used by its own site.

Verified endpoints (read from the public bundle at
``https://www.cebraspe.org.br/concursos/static/js/main.*.chunk.js``):
  GET https://apis.cebraspe.org.br/cebraspe/eventos/tipo/concursos
  GET https://apis.cebraspe.org.br/cebraspe/eventos/tipo/concursos/fase/encerrado
  GET https://apis.cebraspe.org.br/cebraspe/eventos/<eventoURL>
Files live under:
  https://cdn.cebraspe.org.br/concursos/<eventoURL>/arquivos/<nomeArquivo>
"""

from __future__ import annotations

from collections.abc import Iterator
from typing import Any

from ..models import DocumentRef
from .base import BaseCollector

API_BASE = "https://apis.cebraspe.org.br/cebraspe"
CDN_BASE = "https://cdn.cebraspe.org.br/concursos"

EXCLUDE = (
    "RESULTADO",
    "EDITAL",
    "COMUNICADO",
    "HOMOLOGA",
    "RETIFICA",
    "CONVOCA",
    "CRONOGRAMA",
    "JUSTIFICATIVA",
    "PADRAO DE RESPOSTA",
    "PADRÃO DE RESPOSTA",
    "PADRAO DEFINITIVO",
    "PADRÃO DEFINITIVO",
    "ESPELHO",
    "RECURSO",
    "ORIENTA",
    "ISENCAO",
    "ISENÇÃO",
    "ADAPTADA",
    "SUPERAMPLIA",
    "LEDOR",
    "BRAILLE",
    "AMPLIADA",
)


def _classify(description: str, filename: str) -> str | None:
    blob = f"{description} {filename}".upper()
    if any(word in blob for word in EXCLUDE):
        return None
    if "GABARITO" in blob:
        return "gabarito"
    if any(word in blob for word in ("CADERNO", "PROVA", "PROVA OBJETIVA")):
        return "prova"
    return None


class CebraspeCollector(BaseCollector):
    source_id = "cebraspe"

    def __init__(self, settings, *, fetcher=None, max_events: int = 8, max_files: int = 10):
        super().__init__(settings, fetcher=fetcher)
        self.max_events = max_events
        self.max_files = max_files

    def _event_list(self) -> list[dict[str, Any]]:
        events: list[dict[str, Any]] = []
        seen: set[str] = set()
        for endpoint in (
            f"{API_BASE}/eventos/tipo/concursos/fase/encerrado",
            f"{API_BASE}/eventos/tipo/concursos",
        ):
            response = self.fetcher.get(endpoint)
            if response.status_code >= 400:
                continue
            payload = response.json()
            groups = payload if isinstance(payload, list) else [payload]
            for group in groups:
                for event in group.get("eventos", []) if isinstance(group, dict) else []:
                    key = str(event.get("eventoURL") or event.get("idEvento"))
                    if key in seen:
                        continue
                    seen.add(key)
                    events.append(event)
        return events

    def discover(self) -> Iterator[DocumentRef]:
        for event in self._event_list()[: self.max_events]:
            evento_url = event.get("eventoURL")
            if not evento_url:
                continue
            detail_response = self.fetcher.get(f"{API_BASE}/eventos/{evento_url}")
            if detail_response.status_code >= 400:
                continue
            detail = detail_response.json()
            files = detail.get("arquivosGabarito") or []
            emitted = 0
            for item in files:
                description = item.get("descricaoArquivo") or ""
                filename = item.get("nomeArquivo") or ""
                document_type = _classify(description, filename)
                if document_type is None or not filename.lower().endswith(".pdf"):
                    continue
                url = f"{CDN_BASE}/{evento_url}/arquivos/{filename}"
                yield DocumentRef(
                    source_id=self.source_id,
                    banca="CEBRASPE",
                    url=url,
                    title=description or filename,
                    external_id=f"{evento_url}:{filename}",
                    document_type=document_type,
                    year=detail.get("eventoAno"),
                    concurso=detail.get("eventoNomeAbreviado") or evento_url,
                    cargo=None,
                    group_id=f"cebraspe:{evento_url}",
                    landing_url=f"https://www.cebraspe.org.br/concursos/{evento_url}",
                    license_status="public_download",
                    license_note=(
                        "Documento publicado pelo CEBRASPE para download. "
                        "Não foi localizada licença explícita de redistribuição."
                    ),
                )
                emitted += 1
                if emitted >= self.max_files:
                    break
