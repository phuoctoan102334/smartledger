"""Paddle output normalisation, importable without Paddle or numpy (review I2)."""

from __future__ import annotations

import builtins
import types

import pytest

from app.errors import ApiError
from app.services import ocr_paddle
from app.services.ocr import OcrLine
from tests.fixtures.make_images import receipt_jpeg


class ArrayLike:
    """Mimics a numpy array: ambiguous truth value, list-like length/access."""

    def __init__(self, values: list) -> None:
        self._values = values

    def __bool__(self) -> bool:
        raise ValueError("truth value of an array with more than one element is ambiguous")

    def __len__(self) -> int:
        return len(self._values)

    def __iter__(self):
        return iter(self._values)

    def __getitem__(self, index):
        return self._values[index]


def test_dict_shape_with_array_values() -> None:
    result = [
        {
            "rec_texts": ArrayLike(["Tổng 10.000"]),
            "rec_scores": ArrayLike([0.9]),
            "rec_boxes": ArrayLike([[[0, 0], [10, 0], [10, 20], [0, 20]]]),
        }
    ]

    assert ocr_paddle._to_ocr_lines(result) == [
        OcrLine(text="Tổng 10.000", box=(0.0, 0.0, 10.0, 20.0), confidence=0.9)
    ]


def test_pair_shape_from_paddle_2x() -> None:
    result = [[[( [0, 0], [20, 0], [20, 20], [0, 20] ), ("PHỞ 24", 0.88)]]]

    assert ocr_paddle._to_ocr_lines(result) == [
        OcrLine(text="PHỞ 24", box=(0.0, 0.0, 20.0, 20.0), confidence=0.88)
    ]


def test_parse_failure_becomes_ocr_unavailable(monkeypatch) -> None:
    """A malformed result must degrade to 503, never leak an unhandled 500."""

    class FakeArray:
        def __getitem__(self, key):
            return self

    real_import = builtins.__import__

    def fake_import(name, globals=None, locals=None, fromlist=(), level=0):
        if name == "numpy":
            return types.SimpleNamespace(array=lambda value: FakeArray())
        return real_import(name, globals, locals, fromlist, level)

    monkeypatch.setattr(builtins, "__import__", fake_import)
    monkeypatch.setattr(
        ocr_paddle,
        "_to_ocr_lines",
        lambda result: (_ for _ in ()).throw(ValueError("bad result shape")),
    )
    engine = object.__new__(ocr_paddle.PaddleOcrEngine)
    engine._engine = types.SimpleNamespace(ocr=lambda array, cls=True: [])

    with pytest.raises(ApiError) as excinfo:
        engine.recognize(receipt_jpeg())

    assert excinfo.value.code == "ocr_unavailable"
