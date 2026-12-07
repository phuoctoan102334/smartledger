"""Schema-level money guards: integer đồng only, no silent decimal inflation."""

from __future__ import annotations

import pytest
from pydantic import ValidationError

from app.schemas import MAX_AMOUNT, ExtractItem, PayloadItem


@pytest.mark.parametrize(
    ("raw", "expected"),
    [("45000", 45_000), ("45.000", 45_000), ("45,000", 45_000), ("45 000", 45_000)],
)
def test_payload_amount_accepts_vietnamese_integer_formats(raw: str, expected: int) -> None:
    assert PayloadItem.model_validate({"amount": raw}).amount == expected


@pytest.mark.parametrize("raw", ["45.5", "45,5", "abc", "1.2.3"])
def test_payload_amount_rejects_fractions_and_garbage(raw: str) -> None:
    with pytest.raises(ValidationError):
        PayloadItem.model_validate({"amount": raw})


def test_extract_item_rejects_unbounded_amount() -> None:
    with pytest.raises(ValidationError):
        ExtractItem(
            type="expense",
            amount=MAX_AMOUNT + 1,
            confidence={"amount": 1, "date": 1, "type": 1, "category": 1},
        )
