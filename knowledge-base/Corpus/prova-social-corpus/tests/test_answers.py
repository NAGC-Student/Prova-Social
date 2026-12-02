from __future__ import annotations

from conftest import make_page, make_table_page
from prova_social_corpus.normalization.answers import extract_answer_keys


def test_table_answer_grid() -> None:
    page = make_table_page(
        1,
        [["1", "2", "3", "4", "5"], ["B", "C", "A", "D", "E"]],
    )
    result = extract_answer_keys(
        [page],
        document_id="doc",
        source_url="https://example.test/key.pdf",
        document_type="gabarito",
    )
    assert len(result.answer_keys) == 1
    entries = result.answer_keys[0].entries
    assert [(entry.question_number, entry.answer) for entry in entries] == [
        (1, "B"),
        (2, "C"),
        (3, "A"),
        (4, "D"),
        (5, "E"),
    ]


def test_annulled_answers_are_preserved() -> None:
    page = make_table_page(
        1,
        [["1", "2", "3", "4"], ["B", "X", "ANULADA", "E"]],
    )
    result = extract_answer_keys(
        [page], document_id="doc", source_url=None, document_type="gabarito"
    )
    entries = result.answer_keys[0].entries
    assert entries[1].annulled and entries[1].answer is None
    assert entries[2].annulled and entries[2].answer is None
    assert entries[0].answer == "B"


def test_text_grid_split_over_two_lines() -> None:
    page = make_page(
        1,
        [
            "GABARITO OFICIAL",
            "1 2 3 4 5",
            "B C A D E",
        ],
    )
    result = extract_answer_keys(
        [page], document_id="doc", source_url=None, document_type="gabarito"
    )
    entries = result.answer_keys[0].entries
    assert [entry.answer for entry in entries] == ["B", "C", "A", "D", "E"]


def test_text_pairs_and_variant() -> None:
    page = make_page(
        1,
        [
            "GABARITO OFICIAL — DIA 1",
            "1 A 2 B 3 C 4 D 5 E",
        ],
    )
    result = extract_answer_keys(
        [page], document_id="doc", source_url=None, document_type="gabarito"
    )
    key = result.answer_keys[0]
    assert all(entry.variant == "DIA 1" for entry in key.entries)
    assert len(key.entries) == 5


def test_non_key_document_without_heading_is_ignored() -> None:
    page = make_page(1, ["QUESTÃO 1 — texto qualquer", "A) alternativa", "B) alternativa"])
    result = extract_answer_keys([page], document_id="doc", source_url=None, document_type="prova")
    assert result.answer_keys == []
    assert result.warnings == []


def test_duplicate_answers_are_deduplicated_with_warning() -> None:
    page = make_page(
        1,
        [
            "GABARITO OFICIAL",
            "1 A 2 B 3 C 4 D 5 E",
            "1 A 2 B 3 C 4 D 5 E",
        ],
    )
    result = extract_answer_keys(
        [page], document_id="doc", source_url=None, document_type="gabarito"
    )
    assert len(result.answer_keys[0].entries) == 5
    assert not result.warnings
