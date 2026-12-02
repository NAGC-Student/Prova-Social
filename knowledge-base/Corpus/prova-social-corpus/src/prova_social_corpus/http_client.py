"""HTTP fetching with a per-host rate limit, retries and provenance-friendly output."""

from __future__ import annotations

import hashlib
import time
from dataclasses import dataclass
from pathlib import Path
from urllib.parse import urlparse

import httpx

from .config import Settings
from .logging_utils import get_logger

log = get_logger(__name__)


@dataclass
class Download:
    url: str
    final_url: str
    content_type: str
    status_code: int
    size_bytes: int
    sha256: str
    path: Path


class FetchError(RuntimeError):
    pass


class Fetcher:
    """Small synchronous client.

    The corpus is not a search engine: one request at a time per host, an
    explicit delay, a bounded number of retries and no CAPTCHA/auth bypass.
    """

    def __init__(self, settings: Settings, client: httpx.Client | None = None):
        self.settings = settings
        self._last_request: dict[str, float] = {}
        headers = {
            "User-Agent": settings.user_agent,
            "Accept": "text/html,application/xhtml+xml,application/json,application/pdf;q=0.9,*/*;q=0.8",
            "Accept-Language": "pt-BR,pt;q=0.9,en;q=0.5",
        }
        if settings.contact:
            headers["From"] = settings.contact
        self._headers = headers
        self._client = client or httpx.Client(
            headers=headers,
            timeout=settings.timeout_seconds,
            follow_redirects=True,
        )
        self._insecure_client: httpx.Client | None = None
        self._insecure_hosts = set(settings.tls_insecure_hosts)

    def close(self) -> None:
        self._client.close()
        if self._insecure_client is not None:
            self._insecure_client.close()

    def _client_for(self, url: str) -> httpx.Client:
        host = (urlparse(url).hostname or "").lower()
        if host not in self._insecure_hosts:
            return self._client
        log.warning(
            "TLS verification disabled for host by explicit configuration", extra={"host": host}
        )
        if self._insecure_client is None:
            self._insecure_client = httpx.Client(
                headers=self._headers,
                timeout=self.settings.timeout_seconds,
                follow_redirects=True,
                verify=False,
            )
        return self._insecure_client

    def __enter__(self) -> Fetcher:
        return self

    def __exit__(self, *exc: object) -> None:
        self.close()

    def _verify_for(self, url: str) -> bool:
        host = (urlparse(url).hostname or "").lower()
        if host in self._insecure_hosts:
            log.warning(
                "TLS verification disabled for host by explicit configuration",
                extra={"host": host},
            )
            return False
        return True

    def _throttle(self, url: str, crawl_delay: float | None = None) -> None:
        host = (urlparse(url).hostname or "").lower()
        delay = max(self.settings.rate_limit_seconds, crawl_delay or 0.0)
        elapsed = time.monotonic() - self._last_request.get(host, 0.0)
        if elapsed < delay:
            time.sleep(delay - elapsed)
        self._last_request[host] = time.monotonic()

    def get(
        self,
        url: str,
        *,
        crawl_delay: float | None = None,
        retries: int | None = None,
    ) -> httpx.Response:
        attempts = (retries if retries is not None else self.settings.max_retries) + 1
        last_exc: Exception | None = None
        client = self._client_for(url)
        for attempt in range(attempts):
            self._throttle(url, crawl_delay)
            try:
                response = client.get(url, follow_redirects=True)
            except httpx.HTTPError as exc:
                last_exc = exc
                log.warning(
                    "request failed", extra={"url": url, "attempt": attempt + 1, "error": str(exc)}
                )
            else:
                if response.status_code in {429, 500, 502, 503, 504} and attempt + 1 < attempts:
                    retry_after = response.headers.get("Retry-After")
                    wait = (
                        min(float(retry_after), 30.0)
                        if retry_after and retry_after.isdigit()
                        else 2.0**attempt
                    )
                    log.warning(
                        "transient HTTP status",
                        extra={"url": url, "status": response.status_code, "sleep": wait},
                    )
                    time.sleep(wait)
                    continue
                return response
            if attempt + 1 < attempts:
                time.sleep(2.0**attempt)
        raise FetchError(f"could not fetch {url}: {last_exc}")

    def download(
        self,
        url: str,
        destination: Path,
        *,
        max_bytes: int | None = None,
        crawl_delay: float | None = None,
        expected_types: tuple[str, ...] = (
            "application/pdf",
            "application/octet-stream",
            "binary/octet-stream",
            "application/zip",
            "application/x-zip-compressed",
        ),
    ) -> Download:
        limit = max_bytes or self.settings.max_bytes
        self._throttle(url, crawl_delay)
        client = self._client_for(url)
        digest = hashlib.sha256()
        size = 0
        destination.parent.mkdir(parents=True, exist_ok=True)
        tmp = destination.with_suffix(destination.suffix + ".part")
        try:
            with client.stream("GET", url, follow_redirects=True) as response:
                if response.status_code >= 400:
                    raise FetchError(f"HTTP {response.status_code} for {url}")
                content_type = (
                    response.headers.get("Content-Type", "").split(";")[0].strip().lower()
                )
                if expected_types and content_type not in expected_types:
                    raise FetchError(f"unexpected content-type {content_type!r} for {url}")
                with tmp.open("wb") as handle:
                    for chunk in response.iter_bytes():
                        size += len(chunk)
                        if size > limit:
                            raise FetchError(f"document exceeds max_bytes ({limit}): {url}")
                        digest.update(chunk)
                        handle.write(chunk)
                final_url = str(response.url)
        except Exception:
            tmp.unlink(missing_ok=True)
            raise
        tmp.replace(destination)
        return Download(
            url=url,
            final_url=final_url,
            content_type=content_type,
            status_code=response.status_code,
            size_bytes=size,
            sha256=digest.hexdigest(),
            path=destination,
        )
