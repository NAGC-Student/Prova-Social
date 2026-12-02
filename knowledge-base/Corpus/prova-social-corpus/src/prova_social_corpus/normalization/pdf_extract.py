"""PDF extraction with page geometry, reading order, images and tables.

The extractor is deliberately independent from question segmentation: it
produces a faithful structural view of the PDF (pages, blocks, lines, spans,
images and tables) and the question parser works on top of it.  This keeps
normalization auditable and makes it possible to swap the parser without
re-reading the PDF.
"""

from __future__ import annotations

import hashlib
from pathlib import Path
from typing import Any

import pymupdf

from ..config import Settings
from ..logging_utils import get_logger
from ..models import BBox, Block, ImageRef, Page, Span, TableData, TextLine

log = get_logger(__name__)

MATH_FONT_MARKERS = (
    "cmmi",
    "cmsy",
    "cmex",
    "cmr",
    "symbol",
    "stix",
    "euclid",
    "mtmi",
    "mtsy",
    "math",
)
MATH_CHARS = set("∑∫√∞≈≠≤≥±×÷∂∆∇∈∉⊂⊃∪∩αβγδθλμπσφωΩ→←↔⇒⇔²³¹⁰⁴⁵⁶⁷⁸⁹½¼¾")


def _bbox(raw: Any) -> BBox:
    values = tuple(float(v) for v in raw)
    return BBox(x0=values[0], y0=values[1], x1=values[2], y1=values[3])


def _join(values: list[str]) -> str:
    return " ".join(part.strip() for part in values if part and part.strip()).strip()


def _is_math_span(span: dict[str, Any]) -> bool:
    font = str(span.get("font") or "").lower()
    text = str(span.get("text") or "")
    if any(marker in font for marker in MATH_FONT_MARKERS):
        return True
    return bool(text) and any(char in MATH_CHARS for char in text)


def _line_from_raw(raw: dict[str, Any]) -> TextLine | None:
    spans: list[Span] = []
    for span_raw in raw.get("spans", []):
        text = str(span_raw.get("text") or "")
        if not text:
            continue
        spans.append(
            Span(
                text=text,
                bbox=_bbox(span_raw["bbox"]),
                font=span_raw.get("font"),
                size=float(span_raw["size"]) if span_raw.get("size") is not None else None,
                flags=int(span_raw["flags"]) if span_raw.get("flags") is not None else None,
                color=int(span_raw["color"]) if span_raw.get("color") is not None else None,
            )
        )
    if not spans:
        return None
    return TextLine(
        text=_join([span.text for span in spans]),
        bbox=_bbox(raw["bbox"]),
        spans=spans,
    )


def _block_math(block_raw: dict[str, Any], text: str) -> bool:
    spans = [span for line in block_raw.get("lines", []) for span in line.get("spans", [])]
    if any(_is_math_span(span) for span in spans):
        return True
    if len(text) > 220:
        return False
    compressed = text.replace(" ", "")
    if not compressed:
        return False
    math_count = sum(1 for char in compressed if char in MATH_CHARS)
    return math_count >= 2 and math_count / len(compressed) >= 0.04


def _column_order(
    blocks: list[dict[str, Any]], width: float, height: float
) -> list[dict[str, Any]]:
    """Order blocks by left column, full-width middle blocks, right column.

    Blocks are classified by their horizontal centre, not by a single edge.
    Question numbers are often narrow blocks sitting exactly on the column
    boundary; edge-based tests put those labels in the wrong column and split
    a number from its statement.  Headers and footers are left in place; the
    question parser removes page furniture by repetition and margin
    heuristics.
    """

    if len(blocks) <= 2:
        return sorted(blocks, key=lambda b: (round(b["bbox"].y0, 1), b["bbox"].x0))

    left: list[dict[str, Any]] = []
    right: list[dict[str, Any]] = []
    middle: list[dict[str, Any]] = []
    for block in blocks:
        centre = (block["bbox"].x0 + block["bbox"].x1) / 2
        if centre < width * 0.48:
            left.append(block)
        elif centre > width * 0.52:
            right.append(block)
        else:
            middle.append(block)

    two_columns = len(left) >= 3 and len(right) >= 3 and len(middle) <= max(2, len(blocks) // 4)
    if not two_columns:
        return sorted(blocks, key=lambda b: (round(b["bbox"].y0, 1), b["bbox"].x0))

    def by_y(items: list[dict[str, Any]]) -> list[dict[str, Any]]:
        return sorted(items, key=lambda b: (round(b["bbox"].y0, 1), b["bbox"].x0))

    return by_y(left) + by_y(middle) + by_y(right)


def _table_markdown(cells: list[list[str | None]]) -> str:
    if not cells:
        return ""
    width = max(len(row) for row in cells)
    normalized = [
        [(cell or "").replace("\n", " ").replace("|", "\\|").strip() for cell in row]
        + [""] * (width - len(row))
        for row in cells
    ]
    header = normalized[0]
    lines = ["| " + " | ".join(header) + " |", "| " + " | ".join(["---"] * width) + " |"]
    for row in normalized[1:]:
        lines.append("| " + " | ".join(row) + " |")
    return "\n".join(lines)


def _overlaps_table(bbox: BBox, tables: list[dict[str, Any]]) -> bool:
    center_x = (bbox.x0 + bbox.x1) / 2
    center_y = (bbox.y0 + bbox.y1) / 2
    for table in tables:
        table_bbox = table["bbox"]
        if bbox.iou(table_bbox) >= 0.5:
            return True
        if (
            table_bbox.x0 <= center_x <= table_bbox.x1
            and table_bbox.y0 <= center_y <= table_bbox.y1
        ):
            return True
    return False


def _store_image(
    data: bytes,
    extension: str,
    settings: Settings,
    document_id: str,
    seen: dict[str, str],
) -> tuple[str, str, str, int]:
    sha = hashlib.sha256(data).hexdigest()
    ext = (extension or "png").lower().lstrip(".")
    if ext in {"jpeg", "jpg"}:
        media_type, ext = "image/jpeg", "jpg"
    elif ext == "jp2":
        media_type = "image/jp2"
    elif ext == "png":
        media_type = "image/png"
    elif ext in {"tif", "tiff"}:
        media_type, ext = "image/tiff", "tiff"
    else:
        media_type = f"image/{ext}"
    if sha in seen:
        return sha, media_type, seen[sha], len(data)
    absolute = settings.normalized_dir() / "assets" / document_id / f"{sha}.{ext}"
    absolute.parent.mkdir(parents=True, exist_ok=True)
    if not absolute.exists():
        absolute.write_bytes(data)
    relative = str(absolute.relative_to(settings.root))
    seen[sha] = relative
    return sha, media_type, relative, len(data)


def extract_pages(
    path: Path,
    settings: Settings,
    document_id: str,
    *,
    max_pages: int | None = None,
) -> tuple[list[Page], list[str]]:
    """Extract a PDF into the corpus page/block model."""

    warnings: list[str] = []
    pages: list[Page] = []
    seen_images: dict[str, str] = {}
    max_images = 400
    image_budget = settings.max_bytes
    image_count = 0

    try:
        document = pymupdf.open(path)
    except Exception as exc:  # pragma: no cover - depends on corrupt files
        raise ValueError(f"cannot open PDF {path}: {exc}") from exc

    try:
        if document.needs_pass:
            raise ValueError("encrypted PDF requires a password")
        if not document.is_pdf:
            raise ValueError(f"not a PDF: {path}")
        limit = max_pages or settings.max_pages_per_document
        if document.page_count > limit:
            warnings.append(
                f"PDF has {document.page_count} pages; only the first {limit} were extracted"
            )
        for page_index in range(min(document.page_count, limit)):
            try:
                page = document[page_index]
                width, height = float(page.rect.width), float(page.rect.height)
                raw = page.get_text("dict")
            except Exception as exc:  # pragma: no cover - damaged page
                warnings.append(f"page {page_index + 1}: extraction failed ({exc})")
                continue

            table_blocks: list[dict[str, Any]] = []
            if settings.table_detection:
                try:
                    finder = page.find_tables(strategy="lines")
                    for table in finder.tables:
                        try:
                            cells = table.extract()
                        except Exception:
                            continue
                        if not cells or len(cells) < 2 or max(len(row) for row in cells) < 2:
                            continue
                        markdown = _table_markdown(cells)
                        table_blocks.append(
                            {
                                "kind": "table",
                                "bbox": _bbox(table.bbox),
                                "cells": cells,
                                "row_count": len(cells),
                                "col_count": max(len(row) for row in cells),
                                "text": markdown,
                            }
                        )
                except Exception as exc:  # pragma: no cover - optional feature
                    warnings.append(f"page {page_index + 1}: table detection failed ({exc})")

            candidates: list[dict[str, Any]] = []
            for block_raw in raw.get("blocks", []):
                block_type = block_raw.get("type")
                if block_type == 0:
                    lines: list[TextLine] = []
                    for line_raw in block_raw.get("lines", []):
                        line = _line_from_raw(line_raw)
                        if line is not None:
                            lines.append(line)
                    if not lines:
                        continue
                    text = "\n".join(line.text for line in lines).strip()
                    if not text:
                        continue
                    bbox = _bbox(block_raw["bbox"])
                    if _overlaps_table(bbox, table_blocks):
                        continue
                    candidates.append(
                        {
                            "kind": "formula" if _block_math(block_raw, text) else "text",
                            "bbox": bbox,
                            "lines": lines,
                            "text": text,
                            "math": _block_math(block_raw, text),
                        }
                    )
                elif block_type == 1:
                    image_count += 1
                    if image_count > max_images:
                        warnings.append(
                            f"page {page_index + 1}: image limit ({max_images}) reached; extra images were not stored"
                        )
                        continue
                    data = block_raw.get("image")
                    xref = block_raw.get("xref")
                    if not data and xref:
                        try:
                            data = document.extract_image(int(xref))["image"]
                        except Exception:
                            data = None
                    image_ref = ImageRef(
                        xref=int(xref) if xref else None,
                        width=int(block_raw.get("width") or 0) or None,
                        height=int(block_raw.get("height") or 0) or None,
                        media_type=f"image/{block_raw.get('ext') or 'png'}",
                    )
                    if data:
                        if image_budget >= len(data):
                            sha, media_type, stored_path, size = _store_image(
                                data,
                                str(block_raw.get("ext") or "png"),
                                settings,
                                document_id,
                                seen_images,
                            )
                            image_budget -= size
                            image_ref = ImageRef(
                                xref=image_ref.xref,
                                width=image_ref.width,
                                height=image_ref.height,
                                sha256=sha,
                                media_type=media_type,
                                stored_path=stored_path,
                            )
                        else:
                            warnings.append(
                                f"page {page_index + 1}: image storage budget exhausted"
                            )
                    candidates.append(
                        {
                            "kind": "image",
                            "bbox": _bbox(block_raw["bbox"]),
                            "image": image_ref,
                            "text": None,
                        }
                    )

            candidates.extend(table_blocks)
            ordered = _column_order(candidates, width, height)
            blocks: list[Block] = []
            for order, candidate in enumerate(ordered):
                block_id = f"p{page_index + 1}-b{order}"
                if candidate["kind"] == "table":
                    blocks.append(
                        Block(
                            id=block_id,
                            page=page_index + 1,
                            reading_order=order,
                            kind="table",
                            bbox=candidate["bbox"],
                            text=candidate["text"],
                            table=TableData(
                                rows=candidate["row_count"],
                                cols=candidate["col_count"],
                                cells=candidate["cells"],
                                markdown=candidate["text"],
                            ),
                        )
                    )
                elif candidate["kind"] == "image":
                    blocks.append(
                        Block(
                            id=block_id,
                            page=page_index + 1,
                            reading_order=order,
                            kind="image",
                            bbox=candidate["bbox"],
                            image=candidate["image"],
                        )
                    )
                else:
                    blocks.append(
                        Block(
                            id=block_id,
                            page=page_index + 1,
                            reading_order=order,
                            kind=candidate["kind"],
                            bbox=candidate["bbox"],
                            text=candidate["text"],
                            lines=candidate["lines"],
                            math_font_detected=bool(candidate.get("math")),
                        )
                    )

            page_text = "\n\n".join(
                block.text for block in blocks if block.text and block.kind != "image"
            )
            pages.append(
                Page(
                    number=page_index + 1,
                    width=width,
                    height=height,
                    rotation=int(page.rotation or 0),
                    text=page_text,
                    blocks=blocks,
                )
            )
    finally:
        document.close()

    return pages, warnings
