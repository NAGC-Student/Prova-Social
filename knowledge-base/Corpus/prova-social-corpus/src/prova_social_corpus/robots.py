"""robots.txt handling with conservative failure modes.

Policy:
* 2xx with a valid robots body: parse it.
* 401/403: treat as a blanket denial.
* other 4xx: RFC 9309 says the crawler may access the resource.
* 5xx, timeouts or network errors: deny (fail closed).
* 2xx that is clearly an HTML page: treat as unavailable but flag it.  The
  source catalogue decides whether a collector may run.
"""

from __future__ import annotations

from urllib.parse import urlparse
from urllib.robotparser import RobotFileParser

from .http_client import Fetcher, FetchError
from .logging_utils import get_logger
from .models import RobotsResult

log = get_logger(__name__)


class RobotsChecker:
    def __init__(self, fetcher: Fetcher):
        self.fetcher = fetcher
        self._loaded: dict[str, RobotsResult] = {}
        self._parsers: dict[str, RobotFileParser] = {}

    def _robots_url(self, url: str) -> str:
        parsed = urlparse(url)
        return f"{parsed.scheme}://{parsed.netloc}/robots.txt"

    def _load(self, url: str) -> RobotsResult:
        parsed = urlparse(url)
        host_key = f"{parsed.scheme}://{parsed.netloc}"
        if host_key in self._loaded:
            return self._loaded[host_key]

        robots_url = self._robots_url(url)
        try:
            response = self.fetcher.get(robots_url, retries=2)
        except FetchError as exc:
            result = RobotsResult(url=robots_url, decision="error", detail=str(exc))
            self._loaded[host_key] = result
            return result

        status = response.status_code
        if status in {401, 403}:
            result = RobotsResult(
                url=robots_url,
                decision="disallow",
                status_code=status,
                detail="robots.txt denied access",
            )
            self._loaded[host_key] = result
            return result
        if 400 <= status < 500:
            result = RobotsResult(
                url=robots_url,
                decision="unavailable",
                status_code=status,
                detail="robots.txt not found; access is not restricted by robots",
            )
            self._loaded[host_key] = result
            return result
        if status >= 500:
            result = RobotsResult(
                url=robots_url,
                decision="error",
                status_code=status,
                detail="robots.txt server error; failing closed",
            )
            self._loaded[host_key] = result
            return result

        text = response.text
        content_type = response.headers.get("Content-Type", "").lower()
        if "html" in content_type or text.lstrip().lower().startswith("<!doctype html"):
            result = RobotsResult(
                url=robots_url,
                decision="unavailable",
                status_code=status,
                detail="robots.txt returned an HTML document (invalid); treated as unavailable",
            )
            self._loaded[host_key] = result
            return result

        parser = RobotFileParser()
        parser.set_url(robots_url)
        parser.parse(text.splitlines())
        delay = parser.crawl_delay(self.fetcher.settings.user_agent) or parser.crawl_delay("*")
        result = RobotsResult(
            url=robots_url,
            decision="allow",
            status_code=status,
            crawl_delay=float(delay) if delay else None,
            detail="parsed robots.txt",
        )
        self._parsers[host_key] = parser
        self._loaded[host_key] = result
        log.info(
            "robots evaluated",
            extra={
                "host": host_key,
                "decision": result.decision,
                "crawl_delay": result.crawl_delay,
            },
        )
        return result

    def check(self, url: str) -> RobotsResult:
        """Return the robots decision for one concrete URL.

        The downloaded robots.txt is cached per host, but allow/disallow is
        always re-evaluated for the requested path.  Caching the first path's
        verdict would make a disallowed directory poison the whole host.
        """

        loaded = self._load(url)
        if loaded.decision != "allow":
            return loaded
        host_key = f"{urlparse(url).scheme}://{urlparse(url).netloc}"
        parser = self._parsers.get(host_key)
        if parser is None:  # pragma: no cover - defensive
            return loaded.model_copy(
                update={"decision": "error", "detail": "robots parser missing"}
            )
        allowed = parser.can_fetch(self.fetcher.settings.user_agent, url)
        return loaded.model_copy(update={"decision": "allow" if allowed else "disallow"})

    def can_fetch(self, url: str) -> tuple[bool, RobotsResult]:
        result = self.check(url)
        return result.decision in {"allow", "unavailable"}, result
