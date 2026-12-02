from __future__ import annotations

import json

import pytest
from pydantic import ValidationError

from conftest import sample_document
from prova_social_corpus.models import BBox, Question


def test_bbox_geometry_and_iou() -> None:
    box = BBox(x0=0, y0=0, x1=10, y1=20)
    assert box.width == 10 and box.height == 20
    assert box.to_tuple() == (0, 0, 10, 20)
    assert box.iou(box) == 1.0
    assert box.iou(BBox(x0=20, y0=20, x1=30, y1=40)) == 0.0


def test_schema_roundtrip() -> None:
    document = sample_document()
    payload = json.loads(document.model_dump_json())
    assert payload["schema_version"] == "1.0.0"
    assert payload["review"]["status"] == "reviewed"
    assert payload["questions"][0]["alternatives"][1]["label"] == "B"
    restored = type(document).model_validate_json(document.model_dump_json())
    assert restored == document


def test_extra_fields_are_forbidden() -> None:
    payload = json.loads(sample_document().model_dump_json())
    payload["unexpected"] = True
    with pytest.raises(ValidationError):
        type(sample_document()).model_validate(payload)


def test_alternative_labels_must_be_unique() -> None:
    document = sample_document()
    question = document.questions[0]
    with pytest.raises(ValidationError):
        Question.model_validate(
            {
                **question.model_dump(),
                "alternatives": [
                    {"label": "A", "text": "x"},
                    {"label": "A", "text": "y"},
                ],
            }
        )


def test_review_status_separates_machine_and_ground_truth() -> None:
    assert sample_document().review.status == "reviewed"
    automatic = sample_document(review_status="automatic")
    assert automatic.review.status == "automatic"
    assert automatic.review.status != "reviewed"


def test_no_ground_truth_document_is_marked_reviewed_by_default() -> None:
    payload = json.loads(sample_document().model_dump_json())
    payload.pop("review")
    restored = type(sample_document()).model_validate(payload)
    assert restored.review.status == "automatic"
