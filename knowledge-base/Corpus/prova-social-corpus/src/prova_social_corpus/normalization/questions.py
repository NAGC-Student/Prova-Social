"""Question and alternative detection over the extracted page model.

The parser is intentionally conservative.  It prefers explicit question
labels and lettered alternatives and records confidence plus warnings instead
of silently inventing structure.  Board-specific behaviour is expressed as
patterns, never as URL or filename guesses.
"""

from __future__ import annotations

import re
from collections import Counter
from collections.abc import Iterable
from dataclasses import dataclass, field

from ..models import Alternative, BBox, Block, Page, Question, Statement

QUESTION_RE = re.compile(r"^\s*(?:QUEST[ÃA]O|QUESTAO|Q)\s*[:\-–—.]?\s*(\d{1,3})\b", re.IGNORECASE)
NUMBERED_RE = re.compile(r"^\s*(\d{1,3})\s*[\.\)\-–—]\s*(?=\S)")
BARE_RE = re.compile(r"^\s*(\d{1,3})\s*$")
BRACED_RE = re.compile(r"^\s*\{\s*(\d{1,3})\s*\}\s*$")
ALT_RE = re.compile(r"^\s*[\(\[]?([A-Ea-e])[\)\].:\-–—]\s*(.*\S)\s*$")
ALT_BARE_RE = re.compile(r"^\s*[\(\[]?([A-Ea-e])[\)\]]?\s*$")
# ENEM-style alternatives are printed as "A texto" (a single space, no
# punctuation).  They are only accepted when a run of at least three
# consecutive letters can be found, which keeps ordinary prose that happens to
# start with "A " from being misread as an alternative.
BARE_ALT_LINE_RE = re.compile(r"^\s*([A-E])\s+(?=\S)")
CE_RE = re.compile(r"^\s*(CERTO|ERRADO)\s*[\.\)]?\s*(.*)$", re.IGNORECASE)
ANSWER_HEADING_RE = re.compile(
    r"^\s*(?:GABARITO|GABARITOS|RESPOSTAS?|FOLHA DE RESPOSTAS|CHAVE DE RESPOSTAS)\b",
    re.IGNORECASE,
)
PAGE_NUMBER_RE = re.compile(r"^\s*(?:P[ÁA]GINA\s*)?\d{1,4}\s*(?:DE|/)\s*\d{1,4}\s*$", re.IGNORECASE)
INLINE_ALT_RE = re.compile(r"(?<![A-Za-zÀ-ÿ])([A-Ea-e])[\)\.]\s+")
VARIANT_RE = re.compile(r"op[çc][ãa]o\s+(ingl[êe]s|espanhol)", re.IGNORECASE)
SECTION_RE = re.compile(r"quest[õo]es\s+de\s+\d+\s+a\s+\d+", re.IGNORECASE)


@dataclass
class _LineItem:
    page: int
    block_id: str
    order: int
    text: str
    bbox: BBox
    parser: str = "line"


@dataclass
class _AssetItem:
    page: int
    block_id: str
    order: int
    kind: str
    bbox: BBox
    parser: str = "asset"


_Item = _LineItem | _AssetItem


@dataclass
class QuestionExtraction:
    questions: list[Question] = field(default_factory=list)
    warnings: list[str] = field(default_factory=list)


def _union(boxes: Iterable[BBox]) -> BBox | None:
    values = list(boxes)
    if not values:
        return None
    return BBox(
        x0=min(b.x0 for b in values),
        y0=min(b.y0 for b in values),
        x1=max(b.x1 for b in values),
        y1=max(b.y1 for b in values),
    )


def _normalize_repeat(text: str) -> str:
    text = re.sub(r"\d+", "#", text.strip().lower())
    return re.sub(r"\s+", " ", text)


def _join_lines(lines: list[str]) -> str:
    result = ""
    for raw in lines:
        text = raw.strip()
        if not text:
            continue
        if not result:
            result = text
        elif result.endswith("-") and not result.endswith("--"):
            result = result[:-1] + text
        else:
            result += " " + text
    return re.sub(r"\s+", " ", result).strip()


def _page_furniture(
    text: str,
    bbox: BBox,
    page_height: float,
    repeated: set[str],
    *,
    page_number: int | None = None,
    isolated: bool = False,
) -> bool:
    if not text:
        return True
    if PAGE_NUMBER_RE.fullmatch(text):
        return True
    if re.fullmatch(r"\d{1,4}", text) and (
        bbox.y1 <= page_height * 0.08 or bbox.y0 >= page_height * 0.92
    ):
        # Do not discard every number in a margin: many boards print question
        # labels at the top of a column.  Only an isolated number that equals
        # the current page number is confidently page furniture.
        if isolated and page_number is not None and text == str(page_number):
            return True
    if re.search(r"\bP[ÁA]GINA\s+\d+", text, re.IGNORECASE) and (
        bbox.y1 <= page_height * 0.10 or bbox.y0 >= page_height * 0.90
    ):
        return True
    near_margin = bbox.y1 <= page_height * 0.10 or bbox.y0 >= page_height * 0.90
    if near_margin and len(text) <= 140 and _normalize_repeat(text) in repeated:
        return True
    if near_margin and len(text) >= 40 and " " not in text:
        # Repeated watermark/security strings (e.g. ENEM2025ENEM2025...)
        # are printed in the margins and contain no word breaks.
        return True
    return False


def _variant_map(items: list[_Item]) -> dict[int, str | None]:
    """Track the language variant announced by section headings."""

    variants: dict[int, str | None] = {}
    current: str | None = None
    for index, item in enumerate(items):
        if isinstance(item, _LineItem):
            match = VARIANT_RE.search(item.text)
            if match:
                current = "ingles" if match.group(1).lower().startswith("ingl") else "espanhol"
            elif SECTION_RE.search(item.text):
                current = None
        variants[index] = current
    return variants


def _repeated_lines(pages: list[Page]) -> set[str]:
    if len(pages) < 3:
        return set()
    counts: Counter[str] = Counter()
    for page in pages:
        seen: set[str] = set()
        for block in page.blocks:
            if not block.text:
                continue
            for line in block.lines:
                raw_text = " ".join(line.text.split())
                if re.fullmatch(r"\d{1,4}", raw_text) or BRACED_RE.fullmatch(raw_text):
                    # Question labels at the top of a column repeat across
                    # pages just like page numbers; neither belongs to the
                    # running-header/footer set.
                    continue
                normalized = _normalize_repeat(raw_text)
                if 0 < len(normalized) <= 140 and normalized not in seen:
                    seen.add(normalized)
                    counts[normalized] += 1
    threshold = max(2, int(len(pages) * 0.6))
    return {text for text, count in counts.items() if count >= threshold}


def _clean_line(text: str) -> str:
    """Repair common PDF text artefacts without changing the wording."""

    cleaned = text.replace("\xa0", " ")
    if cleaned.count("\u00ac") >= 2:
        # FUVEST PDFs use the logical-not glyph as a soft hyphen between
        # almost every word.  Single occurrences are left untouched because
        # they may be genuine logic symbols.
        cleaned = cleaned.replace("\u00ac", " ")
    return " ".join(cleaned.split())


def _linear_items(pages: list[Page]) -> list[_Item]:
    repeated = _repeated_lines(pages)
    items: list[_Item] = []
    for page in pages:
        page_items: list[_Item] = []
        raw_lines: list[tuple[str, BBox, Block]] = []
        for block in page.blocks:
            for line in block.lines:
                text = _clean_line(line.text)
                if not text:
                    continue
                raw_lines.append((text, line.bbox, block))
        for block in page.blocks:
            if block.kind in {"image", "table"}:
                page_items.append(
                    _AssetItem(
                        page=page.number,
                        block_id=block.id,
                        order=block.reading_order,
                        kind=block.kind,
                        bbox=block.bbox,
                    )
                )
                continue
            for line in block.lines:
                text = _clean_line(line.text)
                if not text:
                    continue
                bbox = line.bbox
                isolated = True
                if re.fullmatch(r"\d{1,4}", text):
                    isolated = not any(
                        (other.x0 != bbox.x0 or other.y0 != bbox.y0)
                        and abs(((other.y0 + other.y1) / 2) - ((bbox.y0 + bbox.y1) / 2)) < 25
                        and other.x0 < bbox.x1
                        and other.x1 > bbox.x0
                        for _, other, _ in raw_lines
                    )
                if _page_furniture(
                    text,
                    bbox,
                    page.height,
                    repeated,
                    page_number=page.number,
                    isolated=isolated,
                ):
                    continue
                page_items.append(
                    _LineItem(
                        page=page.number,
                        block_id=block.id,
                        order=block.reading_order,
                        text=text,
                        bbox=bbox,
                    )
                )
        items.extend(page_items)
    return items


def _explicit_starts(items: list[_Item]) -> list[int]:
    starts: list[int] = []
    for index, item in enumerate(items):
        if isinstance(item, _LineItem) and QUESTION_RE.match(item.text):
            starts.append(index)
    return starts


def _bare_starts(items: list[_Item]) -> list[int]:
    starts: list[int] = []
    previous = 0
    for index, item in enumerate(items):
        if not isinstance(item, _LineItem):
            continue
        match = BARE_RE.match(item.text) or BRACED_RE.match(item.text)
        if not match:
            continue
        number = int(match.group(1))
        if not 1 <= number <= 200:
            continue
        next_text = ""
        for follow in items[index + 1 : index + 4]:
            if isinstance(follow, _LineItem) and follow.text.strip():
                next_text = follow.text.strip()
                break
        if len(next_text) < 15:
            continue
        if re.fullmatch(r"[-_–—\s]+", next_text):
            continue
        if number == 1 or number == previous + 1 or previous < number <= previous + 3:
            starts.append(index)
            previous = number
    return starts


def _numbered_starts(items: list[_Item]) -> list[int]:
    starts: list[int] = []
    expected = 0
    for index, item in enumerate(items):
        if not isinstance(item, _LineItem):
            continue
        match = NUMBERED_RE.match(item.text)
        if not match:
            continue
        number = int(match.group(1))
        if not 1 <= number <= 200:
            continue
        if number == 1 or number == expected + 1:
            starts.append(index)
            expected = number
    return starts


def _question_starts(items: list[_Item]) -> tuple[list[int], str]:
    explicit = _explicit_starts(items)
    bare = _bare_starts(items)
    numbered = _numbered_starts(items)
    # A few explicit labels can coexist with a document whose main body uses
    # bare numbers (e.g. FGV prints "QUESTÃO" only on the answer sheet).  Use
    # the most complete sequence instead of letting the rare label win.
    if len(explicit) >= 2 and len(explicit) >= len(bare) * 0.6:
        return explicit, "explicit_label"
    if len(bare) >= 2:
        return bare, "bare_number"
    if len(numbered) >= 2:
        return numbered, "numbered_line"
    if explicit:
        return explicit, "explicit_label"
    return bare or numbered, "weak_number"


def _strip_prefix(text: str, parser: str) -> str:
    if parser == "explicit_label":
        match = QUESTION_RE.match(text)
        if match:
            return text[match.end() :].lstrip(" -–—:.\u00b7\u2022")
    elif parser == "numbered_line":
        match = NUMBERED_RE.match(text)
        if match:
            return text[match.end() :].lstrip(" -–—:.\u00b7\u2022")
    elif parser == "bare_number":
        return ""
    return text.strip()


def _split_inline(text: str) -> list[str]:
    matches = list(INLINE_ALT_RE.finditer(text))
    if len(matches) < 2 or matches[0].start() > 8:
        return [text]
    pieces: list[str] = []
    for position, match in enumerate(matches):
        end = matches[position + 1].start() if position + 1 < len(matches) else len(text)
        pieces.append(text[match.start() : end].strip())
    prefix = text[: matches[0].start()].strip()
    if prefix:
        pieces.insert(0, prefix)
    return pieces


def _alternative_match(text: str) -> tuple[str, str] | None:
    match = ALT_RE.match(text)
    if match:
        return match.group(1).upper(), match.group(2).strip()
    match = ALT_BARE_RE.match(text)
    if match:
        return match.group(1).upper(), ""
    return None


def _bare_alternative_starts(items: list[_Item], start: int, end: int) -> dict[int, str]:
    """Find ENEM-style ``A texto`` alternative runs.

    Returns a mapping from absolute item index to label.  A run must start at
    ``A`` and contain at least three consecutive labels, so a statement line
    that merely begins with the article "A" is not promoted to an alternative.
    """

    candidates: dict[int, str] = {}
    for index in range(start, end):
        item = items[index]
        if not isinstance(item, _LineItem):
            continue
        match = BARE_ALT_LINE_RE.match(item.text)
        if not match:
            continue
        # A line whose entire content is one letter is handled by ALT_BARE_RE.
        if not item.text[match.end() :].strip():
            continue
        candidates[index] = match.group(1)

    accepted: dict[int, str] = {}
    positions = sorted(candidates)
    for position, first in enumerate(positions):
        if candidates[first] != "A":
            continue
        run: dict[int, str] = {first: "A"}
        expected = "B"
        previous = first
        for index in positions[position + 1 :]:
            if index - previous > 6:
                break
            if candidates[index] != expected:
                # Out-of-order letters mean this is a different run.
                break
            run[index] = expected
            previous = index
            expected = chr(ord(expected) + 1)
            if expected > "E":
                break
        if len(run) >= 3:
            accepted.update(run)
    return accepted


def _parse_segment(
    items: list[_Item],
    start: int,
    end: int,
    number: int,
    label: str,
    parser: str,
    variant: str | None = None,
) -> tuple[Question, list[str]]:
    warnings: list[str] = []
    first = items[start]
    assert isinstance(first, _LineItem)
    first_text = _strip_prefix(first.text, parser)
    bare_alternatives = _bare_alternative_starts(items, start, end)

    statement_lines: list[str] = []
    statement_ids: list[str] = []
    statement_boxes: list[BBox] = []
    alternative_order: list[str] = []
    alternative_text: dict[str, list[str]] = {}
    alternative_ids: dict[str, list[str]] = {}
    alternative_boxes: dict[str, list[BBox]] = {}
    current: str | None = None
    ce_candidates: list[tuple[str, str, int]] = []
    content_pages: list[int] = []
    statement_pages: list[int] = []
    asset_ids: list[str] = []
    alternative_pages: dict[str, list[int]] = {}

    for offset, item in enumerate(items[start:end]):
        if isinstance(item, _AssetItem):
            asset_ids.append(item.block_id)
            continue
        text = first_text if offset == 0 else item.text
        if not text:
            continue
        content_pages.append(item.page)
        if ANSWER_HEADING_RE.match(text) and offset > 0:
            warnings.append("answer-key heading stopped question parsing")
            break
        if SECTION_RE.match(text) and offset > 0:
            warnings.append("section heading stopped question parsing")
            break
        for piece_index, piece in enumerate(_split_inline(text)):
            if not piece:
                continue
            bare_match = None
            if piece_index == 0 and (start + offset) in bare_alternatives:
                candidate = BARE_ALT_LINE_RE.match(piece)
                if candidate and candidate.group(1) == bare_alternatives[start + offset]:
                    bare_match = (
                        candidate.group(1),
                        piece[candidate.end() :].strip(),
                    )
            match = bare_match or _alternative_match(piece)
            if match:
                current, alt_text = match
                if current not in alternative_text:
                    alternative_order.append(current)
                    alternative_text[current] = []
                    alternative_ids[current] = []
                    alternative_boxes[current] = []
                    alternative_pages[current] = []
                if alt_text:
                    alternative_text[current].append(alt_text)
                alternative_ids[current].append(item.block_id)
                alternative_boxes[current].append(item.bbox)
                alternative_pages[current].append(item.page)
                continue
            ce = CE_RE.match(piece)
            if ce:
                ce_candidates.append((ce.group(1).upper(), ce.group(2).strip(), item.page))
                alternative_ids.setdefault(ce.group(1).upper(), []).append(item.block_id)
                alternative_boxes.setdefault(ce.group(1).upper(), []).append(item.bbox)
                alternative_pages.setdefault(ce.group(1).upper(), []).append(item.page)
                continue
            if current is not None:
                alternative_text[current].append(piece)
                alternative_ids[current].append(item.block_id)
                alternative_boxes[current].append(item.bbox)
                alternative_pages[current].append(item.page)
            else:
                statement_lines.append(piece)
                statement_ids.append(item.block_id)
                statement_boxes.append(item.bbox)
                statement_pages.append(item.page)

    if len(ce_candidates) >= 2 and not alternative_order:
        for value, text, page_number in ce_candidates:
            if value not in alternative_text:
                alternative_order.append(value)
                alternative_text[value] = []
                alternative_ids.setdefault(value, [])
                alternative_boxes.setdefault(value, [])
                alternative_pages.setdefault(value, [])
            if text:
                alternative_text[value].append(text)
            alternative_pages[value].append(page_number)
    elif len(ce_candidates) == 1 and not alternative_order:
        value, text, page_number = ce_candidates[0]
        statement_lines.append(f"{value} {text}".strip())
        statement_pages.append(page_number)

    statement_text = _join_lines(statement_lines)
    if not statement_text and alternative_order:
        warnings.append("statement is empty; alternatives were found directly after the label")
    if len(statement_text) < 20:
        warnings.append("statement is very short")

    statement_page_start = min(statement_pages) if statement_pages else first.page
    statement_page_end = max(statement_pages) if statement_pages else first.page
    statement_boxes = statement_boxes or [first.bbox]

    alternatives: list[Alternative] = []
    for label_value in alternative_order:
        text = _join_lines(alternative_text.get(label_value, []))
        boxes = alternative_boxes.get(label_value, [])
        alt_pages = alternative_pages.get(label_value, [])
        alternatives.append(
            Alternative(
                label=label_value,
                text=text,
                page=min(alt_pages) if alt_pages else first.page,
                bbox=_union(boxes),
                block_ids=sorted(set(alternative_ids.get(label_value, []))),
            )
        )

    unique_assets = sorted(set(asset_ids))
    spans_pages = len(set(content_pages)) > 1
    confidence = 0.40
    if parser in {"explicit_label", "numbered_line"}:
        confidence += 0.20
    elif parser == "bare_number":
        confidence += 0.10
    if len(alternatives) >= 2:
        confidence += 0.20
    if len(statement_text) >= 40:
        confidence += 0.10
    if alternatives and alternatives[0].label == "A":
        confidence += 0.05
    if len(alternatives) < 2:
        warnings.append("fewer than two alternatives detected")
    confidence = min(0.95, confidence)

    question = Question(
        number=number,
        label=label,
        variant=variant,
        statement=Statement(
            text=statement_text,
            block_ids=sorted(set(statement_ids)),
            page_start=statement_page_start,
            page_end=statement_page_end,
            bbox=_union(statement_boxes),
        ),
        alternatives=alternatives,
        asset_block_ids=unique_assets,
        spans_pages=spans_pages,
        confidence=round(confidence, 3),
        extraction_method=f"heuristic:{parser}",
        warnings=warnings,
    )
    return question, warnings


def extract_questions(pages: list[Page]) -> QuestionExtraction:
    items = _linear_items(pages)
    starts, parser = _question_starts(items)
    if not starts:
        return QuestionExtraction(warnings=["no question starts detected"])
    variants = _variant_map(items)

    questions: list[Question] = []
    warnings: list[str] = []
    for position, start in enumerate(starts):
        end = starts[position + 1] if position + 1 < len(starts) else len(items)
        item = items[start]
        assert isinstance(item, _LineItem)
        match = QUESTION_RE.match(item.text)
        if match:
            number = int(match.group(1))
            label = match.group(0).strip()
        else:
            bare = BARE_RE.match(item.text) or BRACED_RE.match(item.text)
            numbered = NUMBERED_RE.match(item.text)
            number = int((bare or numbered).group(1))  # type: ignore[union-attr]
            label = number.__str__()
        question, question_warnings = _parse_segment(
            items, start, end, number, label, parser, variants.get(start)
        )
        questions.append(question)
        warnings.extend(f"question {number}: {warning}" for warning in question_warnings)

    numbers = Counter((question.number, question.variant) for question in questions)
    for (number, variant), count in numbers.items():
        if count > 1:
            suffix = f" (variant {variant})" if variant else ""
            warnings.append(f"question number {number}{suffix} appears {count} times")

    return QuestionExtraction(questions=questions, warnings=warnings)
