"""Answer-key extraction from tables and text.

Answer keys arrive in two common shapes: a grid whose first row is a sequence
of question numbers and whose second row is the answer sequence, or repeated
``number answer`` pairs.  The parser supports both and tags the variant (day,
type, colour) when the document declares one.
"""

from __future__ import annotations

import re
from collections import defaultdict
from collections.abc import Iterable
from dataclasses import dataclass, field

from ..models import AnswerEntry, AnswerKey, BBox, Page

ANSWER_TOKEN_RE = re.compile(r"^(?:[A-E]|C/E|CERTO|ERRADO|X|ANULAD[AO]|-|--|—)$", re.IGNORECASE)
PAIR_RE = re.compile(
    r"(?<![\d.])(\d{1,3})\s*[-–—.:)]?\s*(A|B|C|D|E|C/E|CERTO|ERRADO|X|ANULAD[AO])(?![\w])",
    re.IGNORECASE,
)
HEADING_RE = re.compile(
    r"^\s*(?:GABARITO|GABARITOS|RESPOSTAS?|CHAVE DE RESPOSTAS)\b", re.IGNORECASE
)
VARIANT_RE = re.compile(
    r"\b(?:DIA)\s*[ºo°.\-]?\s*([0-9]{1,2})\b"
    r"|\b(?:TIPO|VARIANTE)\s*[:.\-]?\s*([0-9]{1,2}|[A-Z])\b"
    r"|\bCADERNO\s*[:.\-]?\s*([0-9]{1,2})\b"
    r"|\bCOR\s*[:.\-]?\s*(AZUL|AMARELA|BRANCA|ROSA|VERDE|LARANJA|CINZA)\b"
    r"|\bPROVA\s*[:.\-]?\s*([A-Z]|\d{1,2})\b",
    re.IGNORECASE,
)
INT_LINE_RE = re.compile(r"^\s*\d{1,3}(?:\s+\d{1,3}){4,}\s*$")
TOKEN_LINE_RE = re.compile(
    r"^\s*(?:[A-E]|C/E|CERTO|ERRADO|X|ANULAD[AO])(?:\s+(?:[A-E]|C/E|CERTO|ERRADO|X|ANULAD[AO])){4,}\s*$",
    re.IGNORECASE,
)


@dataclass
class AnswerExtraction:
    answer_keys: list[AnswerKey] = field(default_factory=list)
    warnings: list[str] = field(default_factory=list)


def _normalize_token(value: str) -> tuple[str | None, bool]:
    token = value.strip().upper()
    if token in {"X", "-", "--", "—", "ANULADA", "ANULADO"}:
        return None, True
    if token == "CERTO":
        return "C", False
    if token == "ERRADO":
        return "E", False
    if token in {"A", "B", "C", "D", "E", "C/E"}:
        return token, False
    return None, False


def _variant(text: str) -> str | None:
    match = VARIANT_RE.search(text)
    if not match:
        return None
    groups = [group for group in match.groups() if group]
    if not groups:
        return None
    prefix = match.group(0).upper()
    value = groups[0].upper()
    if prefix.startswith("COR"):
        return f"COR {value}"
    if prefix.startswith("PROVA"):
        return f"PROVA {value}"
    if prefix.startswith("GABARITO"):
        return f"GABARITO {value}"
    if prefix.startswith("DIA"):
        return f"DIA {value}"
    if prefix.startswith("CADERNO"):
        return f"CADERNO {value}"
    if prefix.startswith("TIPO"):
        return f"TIPO {value}"
    if prefix.startswith("VARIANTE"):
        return f"VARIANTE {value}"
    return value


def _text_lines(page: Page) -> list[tuple[str, BBox]]:
    lines: list[tuple[str, BBox]] = []
    for block in page.blocks:
        if block.kind in {"image", "table"}:
            continue
        for line in block.lines:
            text = " ".join(line.text.split())
            if text:
                lines.append((text, line.bbox))
    return lines


LANG_HEADER_RE = re.compile(
    r"^\s*(INGL[ÊE]S|ESPANHOL|L[ÍI]NGUA\s+INGLESA|L[ÍI]NGUA\s+ESPANHOLA)\s*$",
    re.IGNORECASE,
)
LANG_LABELS = {"INGLÊS": "INGLÊS", "INGLES": "INGLÊS", "ESPANHOL": "ESPANHOL"}


def _x_center(box: BBox) -> float:
    return (box.x0 + box.x1) / 2


def _language_headers(lines: list[tuple[str, BBox]]) -> list[tuple[float, str]]:
    headers: list[tuple[float, str]] = []
    for text, bbox in lines:
        match = LANG_HEADER_RE.match(text)
        if not match:
            continue
        label = match.group(1).upper()
        if label.startswith("LÍNGUA") or label.startswith("LINGUA"):
            label = "INGLÊS" if "INGLESA" in label else "ESPANHOL"
        headers.append((_x_center(bbox), LANG_LABELS.get(label, label)))
    return headers


def _language_at(x: float, headers: list[tuple[float, str]], *, single: bool) -> str | None:
    if not headers:
        return None
    ranked = sorted(headers, key=lambda item: abs(item[0] - x))
    distance, label = abs(ranked[0][0] - x), ranked[0][1]
    if single and len(ranked) > 1:
        # A single answer centred between the two language columns is the
        # common answer, not a language-specific one.
        second = abs(ranked[1][0] - x)
        if distance > 15 or second - distance < 15:
            return None
    if distance > 60:
        return None
    return label


def _rows(lines: list[tuple[str, BBox]], tolerance: float = 4.0) -> list[list[tuple[str, BBox]]]:
    ordered = sorted(lines, key=lambda item: ((item[1].y0 + item[1].y1) / 2, item[1].x0))
    rows: list[list[tuple[str, BBox]]] = []
    centres: list[float] = []
    for text, bbox in ordered:
        centre = (bbox.y0 + bbox.y1) / 2
        if rows and abs(centre - centres[-1]) <= tolerance:
            rows[-1].append((text, bbox))
        else:
            rows.append([(text, bbox)])
            centres.append(centre)
    return rows


def _entry_from_token(
    number: int,
    token: str,
    *,
    variant: str | None,
    page: int,
    bbox: BBox,
) -> AnswerEntry | None:
    answer, annulled = _normalize_token(token)
    if answer is None and not annulled:
        return None
    return AnswerEntry(
        question_number=number,
        answer=answer,
        variant=variant,
        annulled=annulled,
        page=page,
        bbox=bbox,
    )


SECTION_HINT_RE = re.compile(r"\b(?:TIPO|TURNO)\b", re.IGNORECASE)
ANNULMENT_RE = re.compile(r"QUEST[ÃA]O\s+\d+.*ANULAD", re.IGNORECASE)


def _looks_like_section_label(text: str) -> bool:
    if len(text) < 8 or not SECTION_HINT_RE.search(text):
        return False
    if HEADING_RE.match(text) or ANNULMENT_RE.search(text):
        return False
    if re.fullmatch(r"[\d\s\-–—]+", text):
        return False
    return True


def _section_label_for_row(row_y: float, labels: list[tuple[float, str]]) -> str | None:
    best: tuple[float, str] | None = None
    for label_y, label in labels:
        if label_y > row_y + 10:
            continue
        if best is None or label_y > best[0]:
            best = (label_y, label)
    return best[1] if best else None


def _layout_entries(
    pages: list[Page],
    assume_key: bool,
    warnings: list[str],
) -> list[AnswerEntry]:
    """Pair question numbers and answers by their position on the page.

    This handles three layouts that plain text patterns miss: a row with one
    number and two language-specific answers, a row of numbers followed by a
    row of answers, and multiple number/answer columns side by side.
    """

    entries: list[AnswerEntry] = []
    found = 0
    for page in pages:
        if not _is_key_page(page, assume_key):
            continue
        lines = _text_lines(page)
        headers = _language_headers(lines)
        page_variant = next((variant for text, _ in lines if (variant := _variant(text))), None)
        section_labels = [
            ((bbox.y0 + bbox.y1) / 2, text)
            for text, bbox in lines
            if _looks_like_section_label(text)
        ]
        rows = _rows(lines)
        for row_index, row in enumerate(rows):
            row_y = (row[0][1].y0 + row[0][1].y1) / 2
            section_variant = _section_label_for_row(row_y, section_labels)
            numbers = [
                (int(text), bbox)
                for text, bbox in row
                if re.fullmatch(r"\d{1,3}", text) and 1 <= int(text) <= 300
            ]
            answers = [(text, bbox) for text, bbox in row if ANSWER_TOKEN_RE.fullmatch(text)]
            if numbers and answers:
                if len(numbers) == 1:
                    number = numbers[0][0]
                    for token, bbox in answers:
                        language = _language_at(_x_center(bbox), headers, single=len(answers) == 1)
                        entry = _entry_from_token(
                            number,
                            token,
                            variant=language or section_variant or page_variant,
                            page=page.number,
                            bbox=bbox,
                        )
                        if entry is not None:
                            entries.append(entry)
                            found += 1
                    continue
                assignments: dict[int, list[int]] = {index: [] for index in range(len(numbers))}
                for answer_index, (_, answer_box) in enumerate(answers):
                    distances = [
                        (abs(_x_center(answer_box) - _x_center(number_box)), number_index)
                        for number_index, (_, number_box) in enumerate(numbers)
                    ]
                    _, number_index = min(distances)
                    assignments[number_index].append(answer_index)
                for number_index, (number, _number_box) in enumerate(numbers):
                    assigned = assignments.get(number_index, [])
                    if not assigned:
                        continue
                    if len(assigned) == 1:
                        token, bbox = answers[assigned[0]]
                        language = _language_at(_x_center(bbox), headers, single=True)
                        entry = _entry_from_token(
                            number,
                            token,
                            variant=language or section_variant or page_variant,
                            page=page.number,
                            bbox=bbox,
                        )
                        if entry is not None:
                            entries.append(entry)
                            found += 1
                        continue
                    for answer_index in assigned:
                        token, bbox = answers[answer_index]
                        language = _language_at(_x_center(bbox), headers, single=False)
                        entry = _entry_from_token(
                            number,
                            token,
                            variant=language or section_variant or page_variant,
                            page=page.number,
                            bbox=bbox,
                        )
                        if entry is not None:
                            entries.append(entry)
                            found += 1
                continue
            if len(numbers) < 2 or answers:
                continue
            # A numbers row followed by an answers row (FGV-style).
            for follow_index in range(row_index + 1, min(row_index + 4, len(rows))):
                follow = rows[follow_index]
                follow_y = (follow[0][1].y0 + follow[0][1].y1) / 2
                row_y = (row[0][1].y0 + row[0][1].y1) / 2
                if follow_y - row_y > 45:
                    break
                follow_answers = [
                    (text, bbox) for text, bbox in follow if ANSWER_TOKEN_RE.fullmatch(text)
                ]
                if len(follow_answers) < max(2, len(numbers) // 2):
                    continue
                used = set()
                for number, number_box in numbers:
                    candidates = [
                        (abs(_x_center(bbox) - _x_center(number_box)), index)
                        for index, (_, bbox) in enumerate(follow_answers)
                        if index not in used
                    ]
                    if not candidates:
                        continue
                    distance, index = min(candidates)
                    if distance > 14:
                        continue
                    token, bbox = follow_answers[index]
                    used.add(index)
                    language = _language_at(_x_center(bbox), headers, single=False)
                    entry = _entry_from_token(
                        number,
                        token,
                        variant=language or section_variant or page_variant,
                        page=page.number,
                        bbox=bbox,
                    )
                    if entry is not None:
                        entries.append(entry)
                        found += 1
                break
    if found and not entries:
        warnings.append("layout answer parser found numbers but no usable tokens")
    return entries


def _is_key_page(page: Page, assume_key: bool) -> bool:
    if assume_key:
        return True
    return any(HEADING_RE.match(text) for text, _ in _text_lines(page))


def _table_variant(page: Page, bbox: BBox, fallback: str | None) -> str | None:
    best: tuple[float, str] | None = None
    for text, line_bbox in _text_lines(page):
        if line_bbox.y1 > bbox.y0 + 8:
            continue
        found = _variant(text)
        if found:
            distance = bbox.y0 - line_bbox.y1
            if best is None or distance < best[0]:
                best = (distance, found)
        elif HEADING_RE.match(text):
            distance = bbox.y0 - line_bbox.y1
            if best is None or distance < best[0]:
                best = (distance, fallback or "UNICO")
    return best[1] if best else fallback


def _version_grid_entries(rows: list[list[str]]) -> list[AnswerEntry]:
    """Parse FUVEST-style matrices with one column per prova version.

    Each version occupies a small horizontal block.  The block usually holds
    two number/answer pairs side by side (questions 1-45 and 46-90), so a
    version cannot be identified by a single question column.
    """

    header_index = -1
    labels: list[tuple[int, str]] = []
    for row_index, row in enumerate(rows[:4]):
        found = [
            (column, " ".join(cell.split()))
            for column, cell in enumerate(row)
            if re.fullmatch(r"PROVA\s*[A-Z0-9]{1,3}", cell, re.IGNORECASE)
        ]
        if len(found) >= 2:
            header_index = row_index
            labels = found
            break
    if header_index < 0:
        return []

    entries: list[AnswerEntry] = []
    max_columns = max(len(row) for row in rows)
    for position, (label_column, label) in enumerate(labels):
        start = max(0, label_column - 1)
        end = labels[position + 1][0] - 2 if position + 1 < len(labels) else max_columns - 1
        if end < start:
            continue
        seen: set[int] = set()
        for row in rows[header_index + 1 :]:
            last = min(end, len(row) - 2)
            for column in range(start, last + 1):
                number_cell = row[column]
                token = row[column + 1]
                if not re.fullmatch(r"\d{1,3}", number_cell):
                    continue
                number = int(number_cell)
                if not 1 <= number <= 300 or number in seen:
                    continue
                if not ANSWER_TOKEN_RE.fullmatch(token):
                    continue
                answer, annulled = _normalize_token(token)
                if answer is None and not annulled:
                    continue
                seen.add(number)
                entries.append(
                    AnswerEntry(
                        question_number=number,
                        answer=answer,
                        variant=label.upper(),
                        annulled=annulled,
                    )
                )
    return entries


def _table_label(cells: list[list[str | None]]) -> str | None:
    if not cells or not cells[0]:
        return None
    label = " ".join((cells[0][0] or "").split())
    label = re.sub(r"[\s\-–—]+$", "", label)
    if len(label) < 6 or not re.search(r"[A-Za-zÀ-ÿ]", label):
        return None
    if HEADING_RE.match(label) or label.upper().startswith("QUEST"):
        return None
    return label[:120]


def _clean_section_label(text: str) -> str:
    label = text.replace("|", " ")
    label = re.sub(r"\s+", " ", label).strip(" -–—")
    return label[:160]


def _section_row_label(row: list[str]) -> str | None:
    """Detect a cargo/type title embedded in an answer-key table."""

    cells = [cell for cell in row if cell]
    if not cells:
        return None
    if any(re.fullmatch(r"\d{1,3}", cell) for cell in cells):
        return None
    if any(ANSWER_TOKEN_RE.fullmatch(cell) for cell in cells):
        return None
    label = _clean_section_label(" ".join(cells))
    if not SECTION_HINT_RE.search(label):
        return None
    if HEADING_RE.match(label) or ANNULMENT_RE.search(label):
        return None
    return label or None


def _section_label_above(page: Page, bbox: BBox) -> str | None:
    """Find the nearest cargo/type heading above a table."""

    best: tuple[float, str] | None = None
    for text, line_bbox in _text_lines(page):
        if line_bbox.y1 > bbox.y0 + 8:
            continue
        if not _looks_like_section_label(text):
            continue
        distance = bbox.y0 - line_bbox.y1
        if distance > 200:
            continue
        if best is None or distance < best[0]:
            best = (distance, text)
    return best[1] if best else None


def _entries_from_grid(
    cells: list[list[str | None]],
    variant: str | None,
    method: str,
    warnings: list[str],
) -> list[AnswerEntry]:
    entries: list[AnswerEntry] = []
    rows = [[(" ".join((cell or "").split())) for cell in row] for row in cells]

    version_entries = _version_grid_entries(rows)
    if version_entries:
        return version_entries

    header = " ".join(cell for cell in rows[0] if cell) if rows else ""
    has_languages = "INGL" in header.upper() and "ESPANHOL" in header.upper()

    def add(number: int, token: str, entry_variant: str | None) -> None:
        answer, annulled = _normalize_token(token)
        if answer is None and not annulled:
            return
        entries.append(
            AnswerEntry(
                question_number=number,
                answer=answer,
                variant=entry_variant,
                annulled=annulled,
            )
        )

    # Layout 1: a row of numbers followed by a row of answer letters.  A
    # table may concatenate several cargos/types; an embedded title row
    # switches the variant for the rows that follow it.
    current_variant = variant
    for row_index, row in enumerate(rows):
        section_label = _section_row_label(row)
        if section_label:
            current_variant = section_label
            continue
        numbers: list[tuple[int, int]] = []
        for column, cell in enumerate(row):
            if re.fullmatch(r"\d{1,3}", cell):
                number = int(cell)
                if 1 <= number <= 300:
                    numbers.append((column, number))
        if len(numbers) < 4:
            continue
        if numbers[0][0] != 0 and len(numbers) < max(4, len(row) - 1):
            continue
        for next_index in range(row_index + 1, min(row_index + 4, len(rows))):
            answer_row = rows[next_index]
            if len(answer_row) < len(numbers):
                continue
            tokens = [answer_row[column] for column, _ in numbers]
            if not all(ANSWER_TOKEN_RE.fullmatch(token or "") for token in tokens):
                continue
            for (_, number), token in zip(numbers, tokens, strict=True):
                add(number, token, current_variant)
            break

    # Layout 2: each row contains one or more numbers followed by its answers
    # (INEP prints two language columns for the first five questions).
    if not entries:
        for row in rows:
            column = 0
            while column < len(row):
                cell = row[column]
                if not re.fullmatch(r"\d{1,3}", cell) or not 1 <= int(cell) <= 300:
                    column += 1
                    continue
                number = int(cell)
                tokens: list[str] = []
                next_column = column + 1
                while next_column < len(row):
                    candidate = row[next_column]
                    if re.fullmatch(r"\d{1,3}", candidate) and 1 <= int(candidate) <= 300:
                        break
                    if ANSWER_TOKEN_RE.fullmatch(candidate or ""):
                        tokens.append(candidate)
                    next_column += 1
                for token_index, token in enumerate(tokens):
                    if len(tokens) > 1 and has_languages:
                        entry_variant = "INGLÊS" if token_index == 0 else "ESPANHOL"
                    elif len(tokens) > 1:
                        entry_variant = f"COLUNA {token_index + 1}"
                    else:
                        entry_variant = variant
                    add(number, token, entry_variant)
                column = next_column

    if not entries:
        for row in rows:
            if len(row) < 2:
                continue
            pair_numbers = [
                (index, int(cell))
                for index, cell in enumerate(row[:-1])
                if re.fullmatch(r"\d{1,3}", cell)
            ]
            for column, number in pair_numbers:
                token = row[column + 1]
                if not ANSWER_TOKEN_RE.fullmatch(token or ""):
                    continue
                add(number, token, variant)
    if not entries:
        warnings.append(f"{method}: table on page {variant or '?'} had no usable answer rows")
    return entries


def _table_entries(
    pages: list[Page],
    assume_key: bool,
    warnings: list[str],
) -> list[AnswerEntry]:
    entries: list[AnswerEntry] = []
    for page in pages:
        if not _is_key_page(page, assume_key):
            continue
        for block in page.blocks:
            if block.kind != "table" or block.table is None:
                continue
            label = _table_label(block.table.cells) or _section_label_above(page, block.bbox)
            variant = label or _table_variant(page, block.bbox, None)
            table_entries = _entries_from_grid(block.table.cells, variant, "table", warnings)
            if not table_entries:
                continue
            for entry in table_entries:
                entry.page = page.number
                entry.bbox = block.bbox
            entries.extend(table_entries)
    return entries


def _text_entries(
    pages: list[Page],
    assume_key: bool,
    warnings: list[str],
) -> list[AnswerEntry]:
    entries: list[AnswerEntry] = []
    current_variant: str | None = None
    for page in pages:
        key_page = _is_key_page(page, assume_key)
        lines = _text_lines(page)
        for index, (text, bbox) in enumerate(lines):
            heading_match = HEADING_RE.match(text)
            found_variant = _variant(text)
            if found_variant:
                current_variant = found_variant
            if not key_page:
                continue
            if heading_match and not found_variant:
                current_variant = current_variant or "UNICO"
            # Grid split over two lines: numbers on one line, answers below.
            if INT_LINE_RE.match(text):
                numbers = [int(value) for value in text.split()]
                for follow_index in range(index + 1, min(index + 3, len(lines))):
                    follow_text = lines[follow_index][0]
                    if not TOKEN_LINE_RE.match(follow_text):
                        continue
                    tokens = follow_text.split()
                    if len(tokens) != len(numbers):
                        continue
                    for number, token in zip(numbers, tokens, strict=True):
                        answer, annulled = _normalize_token(token)
                        entries.append(
                            AnswerEntry(
                                question_number=number,
                                answer=answer,
                                variant=current_variant,
                                annulled=annulled,
                                page=page.number,
                                bbox=lines[follow_index][1],
                            )
                        )
                    break
            pairs = list(PAIR_RE.finditer(text))
            if not pairs:
                continue
            if len(pairs) < 2 and len(text) > 45:
                continue
            for match in pairs:
                answer, annulled = _normalize_token(match.group(2))
                entries.append(
                    AnswerEntry(
                        question_number=int(match.group(1)),
                        answer=answer,
                        variant=current_variant,
                        annulled=annulled,
                        page=page.number,
                        bbox=bbox,
                    )
                )
    return entries


def _deduplicate(entries: Iterable[AnswerEntry], warnings: list[str]) -> list[AnswerEntry]:
    seen: dict[tuple[str | None, int], AnswerEntry] = {}
    result: list[AnswerEntry] = []
    for entry in entries:
        key = (entry.variant, entry.question_number)
        previous = seen.get(key)
        if previous is not None:
            if previous.answer != entry.answer or previous.annulled != entry.annulled:
                warnings.append(
                    f"conflicting answers for question {entry.question_number}"
                    f" ({entry.variant or 'UNICO'}); kept the first"
                )
            continue
        seen[key] = entry
        result.append(entry)
    return sorted(result, key=lambda entry: (entry.variant or "", entry.question_number))


LANGUAGE_KEY_LABELS = {"INGLÊS", "INGLES", "ESPANHOL"}


def _merge_language_keys(keys: list[AnswerKey]) -> list[AnswerKey]:
    """Fold English/Spanish alternatives into the shared answer key.

    INEP prints two answers for questions 1-5 and one answer for the common
    questions.  Splitting those into separate keys would hide 85 answers from
    the associated exam, so language entries are attached to the one key that
    covers the same page and question numbers.
    """

    language_keys = [
        key
        for key in keys
        if key.entries and all(entry.variant in LANGUAGE_KEY_LABELS for entry in key.entries)
    ]
    if not language_keys:
        return keys
    base_keys = [key for key in keys if key not in language_keys]
    for language_key in language_keys:
        language_pages = {entry.page for entry in language_key.entries if entry.page}
        language_numbers = {entry.question_number for entry in language_key.entries}
        candidates = [
            key
            for key in base_keys
            if key.entries
            and (
                language_numbers & {entry.question_number for entry in key.entries}
                or (len(language_key.entries) <= 10 and len(key.entries) >= 20)
            )
            and (
                not language_pages
                or language_pages & {entry.page for entry in key.entries if entry.page}
            )
        ]
        if len(candidates) != 1:
            continue
        base = candidates[0]
        base.entries = sorted(
            [*base.entries, *language_key.entries],
            key=lambda entry: (entry.variant or "", entry.question_number),
        )
        if "language" not in base.method:
            base.method = f"{base.method}+language"
        base.warnings.append("English/Spanish answers merged into the shared key")
    return base_keys


def extract_answer_keys(
    pages: list[Page],
    *,
    document_id: str,
    source_url: str | None,
    document_type: str,
) -> AnswerExtraction:
    warnings: list[str] = []
    assume_key = document_type == "gabarito"
    if not assume_key and not any(_is_key_page(page, False) for page in pages):
        return AnswerExtraction()

    table_entries = _table_entries(pages, assume_key, warnings)
    layout_entries = _layout_entries(pages, assume_key, warnings)
    text_entries = _text_entries(pages, assume_key, warnings)
    entries = _deduplicate([*table_entries, *layout_entries, *text_entries], warnings)
    if not entries:
        return AnswerExtraction(warnings=["answer-key document had no parseable entries"])

    grouped: dict[str | None, list[AnswerEntry]] = defaultdict(list)
    for entry in entries:
        grouped[entry.variant].append(entry)

    keys: list[AnswerKey] = []
    for variant_entries in grouped.values():
        methods = set()
        if any(entry in table_entries for entry in variant_entries):
            methods.add("table")
        if any(entry in layout_entries for entry in variant_entries):
            methods.add("layout")
        if any(entry in text_entries for entry in variant_entries):
            methods.add("text")
        method = "+".join(sorted(methods)) or "text"
        confidence = 0.90 if "table" in methods else 0.82 if "layout" in methods else 0.75
        keys.append(
            AnswerKey(
                document_id=document_id,
                source_url=source_url,
                method=method,
                confidence=confidence,
                entries=variant_entries,
                warnings=[],
            )
        )
    keys = _merge_language_keys(keys)
    keys.sort(key=lambda key: key.entries[0].variant or "" if key.entries else "")
    return AnswerExtraction(answer_keys=keys, warnings=warnings)
