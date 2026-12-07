"""OCR abstraction: one protocol, one fake engine and one real Paddle engine.

Everything here is stateless and in-memory. ``OcrLine`` is deliberately tiny so
rule code (``pipelines/receipt_rules.py``) can be tested without any OCR
dependency. The real engine is imported lazily; a missing Paddle install is a
contract error (``ocr_unavailable``, 503, retryable) and never a startup crash.
"""

from __future__ import annotations

from dataclasses import dataclass
from functools import lru_cache
from typing import Protocol, runtime_checkable

from app.config import Settings


@dataclass(frozen=True, slots=True)
class OcrLine:
    """One recognised text line.

    ``box`` is ``(x0, y0, x1, y1)`` in pixels. ``block_id`` is filled by
    ``group_lines`` when several physical lines belong to one visual block.
    """

    text: str
    box: tuple[float, float, float, float]
    confidence: float
    block_id: int | None = None


@runtime_checkable
class OcrEngine(Protocol):
    """A recogniser that turns normalised JPEG bytes into text lines."""

    name: str

    def recognize(self, jpeg: bytes) -> list[OcrLine]:
        """Return recognised lines; raises ``ApiError("ocr_unavailable")``."""
        ...


@lru_cache(maxsize=8)
def _build_ocr_engine(engine: str, lang: str, fake_text: str) -> OcrEngine:
    """Construct once per configuration; Paddle loads a model on first use."""
    if engine == "paddle":
        from app.services.ocr_paddle import PaddleOcrEngine

        return PaddleOcrEngine(lang=lang)

    from app.services.ocr_fake import FakeOcrEngine

    return FakeOcrEngine(fake_text)


def get_ocr_engine(settings: Settings) -> OcrEngine:
    """Return the configured engine, shared across requests with same config.

    A missing model still fails as ``ocr_unavailable`` on the first request;
    later requests reuse the same engine instead of reloading it every time.
    """
    return _build_ocr_engine(settings.ocr_engine, settings.ocr_lang, settings.fake_ocr_text)


__all__ = ["OcrEngine", "OcrLine", "get_ocr_engine"]
