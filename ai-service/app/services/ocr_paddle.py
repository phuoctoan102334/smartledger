"""PaddleOCR engine with a lazy, optional import.

Paddle is **not** a default dependency: importing this module must never touch
``paddle``/``paddleocr``. Construction happens once per request dependency and
fails as ``ocr_unavailable`` (503, retryable) when the optional extra is not
installed or the model cannot be loaded. Inference failures surface with the
same code, so ``/v1/extract/image`` can fall back to mode A cleanly.
"""

from __future__ import annotations

from io import BytesIO
from typing import Any

from app.errors import ApiError
from app.services.ocr import OcrLine


class PaddleOcrEngine:
    """Thin adapter around ``PaddleOCR(...).ocr``."""

    name = "paddle"

    def __init__(self, *, lang: str = "vi") -> None:
        self.lang = lang
        try:
            from paddleocr import PaddleOCR  # noqa: PLC0415 - lazy optional import
        except Exception as exc:  # ImportError and broken native wheels
            raise ApiError("ocr_unavailable") from exc
        try:
            # PaddleOCR 3.x dropped some 2.x keyword arguments; retry with the
            # minimal signature instead of failing a perfectly usable install.
            self._engine = PaddleOCR(use_angle_cls=True, lang=lang, show_log=False)
        except TypeError:
            try:
                self._engine = PaddleOCR(lang=lang)
            except Exception as exc:
                raise ApiError("ocr_unavailable") from exc
        except Exception as exc:
            raise ApiError("ocr_unavailable") from exc

    def recognize(self, jpeg: bytes) -> list[OcrLine]:
        """Run OCR on one in-memory JPEG; never raises anything but ApiError."""
        try:
            import numpy as np  # noqa: PLC0415 - ships with Paddle, imported lazily
            from PIL import Image

            with Image.open(BytesIO(jpeg)) as image:
                array = np.array(image.convert("RGB"))[:, :, ::-1]  # Paddle wants BGR
            try:
                result = self._engine.ocr(array, cls=True)
            except TypeError:
                # PaddleOCR 3.x: orientation handling moved to the constructor.
                result = self._engine.ocr(array)
        except ApiError:
            raise
        except Exception as exc:
            raise ApiError("ocr_unavailable") from exc
        try:
            return _to_ocr_lines(result)
        except Exception as exc:
            # Paddle 2.x/3.x shapes vary; a parse failure must degrade the
            # request (503), never surface as an unhandled 500.
            raise ApiError("ocr_unavailable") from exc


def _to_ocr_lines(result: Any) -> list[OcrLine]:
    """Normalise PaddleOCR 2.x/3.x output into ``OcrLine`` objects."""
    lines: list[OcrLine] = []
    for entry in _iter_entries(result):
        if isinstance(entry, dict):
            lines.extend(_dict_lines(entry))
            continue
        line = _pair_to_line(entry)
        if line is not None:
            lines.append(line)
    return lines


def _iter_entries(result: Any) -> list[Any]:
    """Flatten the per-image nesting PaddleOCR uses (2.x returns ``[[...]]``)."""
    if not isinstance(result, (list, tuple)):
        return []
    entries: list[Any] = []
    for item in result:
        if isinstance(item, (list, tuple)):
            entries.extend(item)
        elif item is not None:
            entries.append(item)
    return entries


def _pair_to_line(entry: Any) -> OcrLine | None:
    """PaddleOCR 2.x entry: ``[box, (text, score)]``."""
    if not isinstance(entry, (list, tuple)) or len(entry) != 2:
        return None
    box, payload = entry
    if not isinstance(payload, (list, tuple)) or len(payload) != 2:
        return None
    text, score = payload
    if not isinstance(text, str) or not text.strip():
        return None
    return OcrLine(text=text.strip(), box=_box(box), confidence=_score(score))


def _dict_lines(entry: dict[str, Any]) -> list[OcrLine]:
    """PaddleOCR 3.x result object with parallel ``rec_*`` arrays.

    The arrays are often numpy arrays, whose truth value is ambiguous —
    ``entry.get(...) or []`` raises ``ValueError`` on them. Check for ``None``
    instead so both Python lists and numpy arrays normalise the same way.
    """
    texts = entry.get("rec_texts")
    scores = entry.get("rec_scores")
    boxes = entry.get("rec_boxes")
    if boxes is None:
        boxes = entry.get("rec_polys")
    texts = [] if texts is None else texts
    scores = [] if scores is None else scores
    boxes = [] if boxes is None else boxes
    lines: list[OcrLine] = []
    for index, text in enumerate(texts):
        if not isinstance(text, str) or not text.strip():
            continue
        box = boxes[index] if index < len(boxes) else ()
        score = scores[index] if index < len(scores) else 0.5
        lines.append(OcrLine(text=text.strip(), box=_box(box), confidence=_score(score)))
    return lines


def _score(value: Any) -> float:
    try:
        score = float(value)
    except (TypeError, ValueError):
        return 0.0
    return min(1.0, max(0.0, score))


def _box(value: Any) -> tuple[float, float, float, float]:
    """Accept a 4-point polygon or ``[x0, y0, x1, y1]``; return a bounding box."""
    try:
        points = list(value)
        if len(points) == 4 and all(isinstance(point, (int, float)) for point in points):
            x0, y0, x1, y1 = (float(point) for point in points)
            return (min(x0, x1), min(y0, y1), max(x0, x1), max(y0, y1))
        pairs = [(float(point[0]), float(point[1])) for point in points]
        xs = [pair[0] for pair in pairs]
        ys = [pair[1] for pair in pairs]
        return (min(xs), min(ys), max(xs), max(ys))
    except (TypeError, ValueError, IndexError):
        return (0.0, 0.0, 0.0, 0.0)


__all__ = ["PaddleOcrEngine"]
