from __future__ import annotations

from prova_social_corpus.html_utils import (
    anchors,
    first_year,
    is_probably_html,
    page_title,
    same_host,
    tab_urls,
    visible_text,
)


def test_anchors_resolve_relative_urls_and_text() -> None:
    html = """
    <html><body>
      <a href="/concursos/foo">  Concurso &amp; Foo </a>
      <a href="https://example.org/x.pdf" target="_blank">PDF</a>
      <a>sem href</a>
    </body></html>
    """
    items = anchors(html, "https://example.org/base/")
    assert [item.href for item in items] == [
        "https://example.org/concursos/foo",
        "https://example.org/x.pdf",
    ]
    assert items[0].text == "Concurso & Foo"
    assert items[1].attrs["target"] == "_blank"


def test_tab_urls_only_returns_matching_fragment_without_duplicates() -> None:
    html = """
    <div data-url="/provas-e-gabaritos/2025"></div>
    <div data-url="/provas-e-gabaritos/2024"></div>
    <div data-url="/provas-e-gabaritos/2025"></div>
    <div data-url="/outra-coisa/2023"></div>
    """
    assert tab_urls(html, "/provas-e-gabaritos/20") == [
        "/provas-e-gabaritos/2025",
        "/provas-e-gabaritos/2024",
    ]


def test_page_title_and_visible_text_strip_markup_and_scripts() -> None:
    html = (
        "<html><head><title>  Prova &amp; Gabarito </title>"
        "<style>body{color:red}</style></head>"
        "<body><h1>Olá</h1><script>alert(1)</script><p>mundo</p></body></html>"
    )
    assert page_title(html) == "Prova & Gabarito"
    assert visible_text(html) == "Prova & Gabarito Olá mundo"


def test_html_detection_host_and_year_helpers() -> None:
    assert is_probably_html("  <!DOCTYPE html><html>")
    assert is_probably_html("<html><body>")
    assert not is_probably_html('{"json": true}')
    assert same_host("https://WWW.Example.org/a", "www.example.org")
    assert not same_host("https://example.org/a", "other.example.org")
    assert first_year("concurso-2024", "edital 2023") == 2024
    assert first_year(None, "sem ano") is None
