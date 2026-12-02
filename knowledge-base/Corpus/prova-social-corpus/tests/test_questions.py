from __future__ import annotations

from conftest import make_page
from prova_social_corpus.normalization.questions import extract_questions


def _explicit_pages() -> list:
    return [
        make_page(
            1,
            [
                "QUESTÃO 1 — Qual é a capital?",
                "Considere o texto acima.",
                "A) Rio de Janeiro",
                "B) Brasília",
                "C) São Paulo",
                "D) Salvador",
                "QUESTÃO 2 — Quanto é 2 + 2?",
                "A) 3",
                "B) 4",
                "C) 5",
                "D) 6",
            ],
        )
    ]


def test_explicit_questions_and_alternatives() -> None:
    result = extract_questions(_explicit_pages())
    assert [q.number for q in result.questions] == [1, 2]
    assert result.questions[0].alternatives[1].label == "B"
    assert result.questions[0].alternatives[1].text == "Brasília"
    assert result.questions[1].alternatives[1].text == "4"
    assert all(question.confidence >= 0.8 for question in result.questions)


def test_enem_style_alternatives_with_space_separator() -> None:
    page = make_page(
        1,
        [
            "Questão 01",
            "Texto de apoio para a primeira questão.",
            "A denunciar a violência.",
            "B descrever costumes.",
            "C valorizar vestimentas.",
            "D criticar a exploração.",
            "E sugerir ações.",
            "Questão 02",
            "Outro texto de apoio.",
            "A primeira alternativa.",
            "B segunda alternativa.",
            "C terceira alternativa.",
            "D quarta alternativa.",
            "E quinta alternativa.",
        ],
    )
    result = extract_questions([page])
    assert [q.number for q in result.questions] == [1, 2]
    for question in result.questions:
        assert [a.label for a in question.alternatives] == ["A", "B", "C", "D", "E"]
    assert result.questions[0].alternatives[0].text == "denunciar a violência."
    assert result.questions[1].alternatives[-1].text == "quinta alternativa."


def test_statement_line_starting_with_a_is_not_an_alternative() -> None:
    page = make_page(
        1,
        [
            "QUESTÃO 1 — Leia o texto.",
            "A empresa divulgou o resultado.",
            "A) Alternativa correta",
            "B) Alternativa incorreta",
        ],
    )
    result = extract_questions([page])
    question = result.questions[0]
    assert "A empresa divulgou o resultado." in question.statement.text
    assert [a.label for a in question.alternatives] == ["A", "B"]


def test_cross_page_question_continuity() -> None:
    pages = [
        make_page(1, ["QUESTÃO 1 — Leia o texto a seguir.", "O texto continua na próxima página."]),
        make_page(2, ["A) Primeira", "B) Segunda", "C) Terceira"]),
    ]
    result = extract_questions(pages)
    question = result.questions[0]
    assert question.statement.page_start == 1
    assert question.statement.page_end == 1
    assert question.alternatives[0].page == 2
    assert question.spans_pages is True


def test_certo_errado_alternatives() -> None:
    page = make_page(
        1,
        [
            "QUESTÃO 1 — Julgue o item.",
            "O item está correto.",
            "CERTO",
            "ERRADO",
            "QUESTÃO 2 — Julgue outro item.",
            "Outro enunciado suficientemente longo.",
            "CERTO",
            "ERRADO",
        ],
    )
    result = extract_questions([page])
    assert [a.label for a in result.questions[0].alternatives] == ["CERTO", "ERRADO"]


def test_language_variants_are_preserved_for_duplicate_numbers() -> None:
    pages = [
        make_page(
            1,
            [
                "Questões de 01 a 05 (opção inglês)",
                "Questão 01",
                "English statement for the first question.",
                "A option one",
                "B option two",
                "C option three",
            ],
        ),
        make_page(
            2,
            [
                "Questões de 01 a 05 (opção espanhol)",
                "Questão 01",
                "Enunciado en español para la primera cuestión.",
                "A opción uno",
                "B opción dos",
                "C opción tres",
            ],
        ),
    ]
    result = extract_questions(pages)
    assert [q.number for q in result.questions] == [1, 1]
    assert [q.variant for q in result.questions] == ["ingles", "espanhol"]
    assert not any("appears 2 times" in warning for warning in result.warnings)


def test_no_question_starts_yields_warning() -> None:
    result = extract_questions([make_page(1, ["Apenas um texto sem questões."])])
    assert result.questions == []
    assert result.warnings
