"""Minimal, dependency-free HTML helpers.

The collectors only need links, tab URLs and titles. A full parser dependency
would add weight without improving the provenance guarantees.
"""

from __future__ import annotations

import html as html_module
import re
from dataclasses import dataclass
from urllib.parse import urljoin, urlparse


@dataclass(frozen=True)
class Anchor:
    href: str
    text: str
    attrs: dict[str, str]


def anchors(html: str, base_url: str = "") -> list[Anchor]:
    from html.parser import HTMLParser

    class Parser(HTMLParser):
        def __init__(self) -> None:
            super().__init__(convert_charrefs=True)
            self.items: list[Anchor] = []
            self._current: dict[str, str] | None = None
            self._text: list[str] = []

        def handle_starttag(self, tag: str, attrs: list[tuple[str, str | None]]) -> None:
            if tag.lower() == "a":
                self._current = {k.lower(): (v or "") for k, v in attrs}
                self._text = []

        def handle_data(self, data: str) -> None:
            if self._current is not None:
                self._text.append(data)

        def handle_endtag(self, tag: str) -> None:
            if tag.lower() == "a" and self._current is not None:
                href = self._current.get("href", "")
                text = " ".join("".join(self._text).split())
                if href:
                    self.items.append(Anchor(urljoin(base_url, href), text, self._current))
                self._current = None
                self._text = []

    parser = Parser()
    parser.feed(html)
    return parser.items


def tab_urls(html: str, fragment: str) -> list[str]:
    """Return ``data-url`` values that contain a path fragment (INEP tabs)."""
    values = re.findall(r'data-url="([^"]+)"', html)
    seen: set[str] = set()
    result: list[str] = []
    for value in values:
        value = html_module.unescape(value)
        if fragment in value and value not in seen:
            seen.add(value)
            result.append(value)
    return result


def page_title(html: str) -> str:
    match = re.search(r"<title[^>]*>(.*?)</title>", html, re.S | re.I)
    if not match:
        return ""
    return " ".join(html_module.unescape(re.sub(r"<[^>]+>", " ", match.group(1))).split())


def visible_text(html: str) -> str:
    from html.parser import HTMLParser

    class TextParser(HTMLParser):
        def __init__(self) -> None:
            super().__init__(convert_charrefs=True)
            self.parts: list[str] = []
            self._skip = 0

        def handle_starttag(self, tag: str, attrs: list[tuple[str, str | None]]) -> None:
            if tag.lower() in {"script", "style"}:
                self._skip += 1

        def handle_endtag(self, tag: str) -> None:
            if tag.lower() in {"script", "style"} and self._skip:
                self._skip -= 1

        def handle_data(self, data: str) -> None:
            if not self._skip:
                self.parts.append(data)

    parser = TextParser()
    parser.feed(html)
    return " ".join(" ".join(parser.parts).split())


def is_probably_html(response_text: str) -> bool:
    head = response_text.lstrip()[:200].lower()
    return head.startswith("<!doctype html") or head.startswith("<html")


def same_host(url: str, expected_host: str) -> bool:
    return (urlparse(url).hostname or "").lower() == expected_host.lower()


def first_year(*values: str | None) -> int | None:
    for value in values:
        if not value:
            continue
        match = re.search(r"(19|20)\d{2}", value)
        if match:
            return int(match.group(0))
    return None
