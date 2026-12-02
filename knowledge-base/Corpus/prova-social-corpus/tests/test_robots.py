from __future__ import annotations

from dataclasses import dataclass

from prova_social_corpus.http_client import FetchError
from prova_social_corpus.robots import RobotsChecker


@dataclass
class FakeResponse:
    text: str
    status_code: int = 200
    headers: dict[str, str] | None = None

    def __post_init__(self) -> None:
        if self.headers is None:
            self.headers = {"Content-Type": "text/plain"}


class FakeFetcher:
    def __init__(self, responses: dict[str, FakeResponse | Exception]):
        self.responses = responses
        self.settings = type("S", (), {"user_agent": "TestBot/1.0"})()

    def get(self, url: str, retries: int | None = None) -> FakeResponse:
        result = self.responses[url]
        if isinstance(result, Exception):
            raise result
        return result


def _checker(response: FakeResponse | Exception) -> RobotsChecker:
    return RobotsChecker(
        FakeFetcher({"https://example.test/robots.txt": response})  # type: ignore[arg-type]
    )


def test_robots_404_allows_and_403_denies() -> None:
    allowed, result = _checker(FakeResponse("not found", status_code=404)).can_fetch(
        "https://example.test/prova.pdf"
    )
    assert allowed and result.decision == "unavailable"

    denied, result = _checker(FakeResponse("forbidden", status_code=403)).can_fetch(
        "https://example.test/prova.pdf"
    )
    assert not denied and result.decision == "disallow"


def test_robots_html_200_is_unavailable_but_allowed() -> None:
    checker = _checker(
        FakeResponse(
            "<!doctype html><html>oops</html>",
            status_code=200,
            headers={"Content-Type": "text/html"},
        )
    )
    allowed, result = checker.can_fetch("https://example.test/prova.pdf")
    assert allowed
    assert result.decision == "unavailable"
    assert "HTML" in result.detail


def test_robots_parses_rules_and_crawl_delay() -> None:
    body = "User-agent: *\nDisallow: /privado/\nCrawl-delay: 2\n"
    checker = _checker(FakeResponse(body))
    denied, result = checker.can_fetch("https://example.test/privado/prova.pdf")
    assert not denied and result.crawl_delay == 2.0

    allowed, _ = checker.can_fetch("https://example.test/publico/prova.pdf")
    assert allowed


def test_robots_server_error_and_network_error_fail_closed() -> None:
    for response in (
        FakeResponse("boom", status_code=500),
        FetchError("timeout"),
    ):
        checker = _checker(response)
        allowed, result = checker.can_fetch("https://example.test/prova.pdf")
        assert not allowed
        assert result.decision == "error"


def test_robots_is_cached_per_host() -> None:
    fetcher = FakeFetcher(
        {"https://example.test/robots.txt": FakeResponse("User-agent: *\nAllow: /\n")}
    )
    checker = RobotsChecker(fetcher)  # type: ignore[arg-type]
    assert checker.can_fetch("https://example.test/a.pdf")[0]
    assert checker.can_fetch("https://example.test/b.pdf")[0]
