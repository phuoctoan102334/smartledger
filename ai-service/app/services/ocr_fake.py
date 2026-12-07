"""Deterministic fake OCR for development and tests.

No image is decoded: the engine returns the newline-separated lines configured
through ``AI_FAKE_OCR_TEXT`` with synthetic boxes. This is what lets API tests
exercise the whole image pipeline without Paddle or a GPU.
"""

from __future__ import annotations

from app.config import Settings
from app.services.ocr import OcrLine

#: Vertical distance between synthetic lines; kept larger than 0.6 × line
#: height so ``group_lines`` keeps each configured line separate.
_LINE_STEP = 60.0
_LINE_HEIGHT = 30.0
_LINE_WIDTH = 400.0
_DEFAULT_CONFIDENCE = 0.95


class FakeOcrEngine:
    """Returns the configured lines for every image."""

    name = "fake"

    def __init__(self, text: str | Settings = "") -> None:
        if isinstance(text, Settings):
            text = text.fake_ocr_text
        self._lines = [line.strip() for line in text.splitlines() if line.strip()]

    def recognize(self, jpeg: bytes) -> list[OcrLine]:
        """Ignore the image bytes; return the configured lines top to bottom."""
        return [
            OcrLine(
                text=text,
                box=(0.0, index * _LINE_STEP, _LINE_WIDTH, index * _LINE_STEP + _LINE_HEIGHT),
                confidence=_DEFAULT_CONFIDENCE,
            )
            for index, text in enumerate(self._lines)
        ]


__all__ = ["FakeOcrEngine"]
