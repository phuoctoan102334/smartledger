"""Pillow-generated fixtures for image tests (no binary images in the repo).

The fake OCR engine ignores pixels, so these images only need to be valid
JPEG/PNG/WebP payloads of a realistic size. ``jpeg_with_gps`` is used to prove
metadata is stripped before OCR.
"""

from __future__ import annotations

from io import BytesIO

from PIL import Image, ImageDraw

_PAPER = (250, 250, 245)
_INK = (40, 40, 40)


def _receipt_image(width: int = 480, height: int = 320) -> Image.Image:
    image = Image.new("RGB", (width, height), _PAPER)
    draw = ImageDraw.Draw(image)
    for index in range(6):
        top = 20 + index * (height - 40) // 7
        draw.line((20, top, width - 20, top), fill=_INK, width=2)
    return image


def receipt_png(width: int = 480, height: int = 320) -> bytes:
    buffer = BytesIO()
    _receipt_image(width, height).save(buffer, format="PNG")
    return buffer.getvalue()


def receipt_jpeg(width: int = 480, height: int = 320) -> bytes:
    buffer = BytesIO()
    _receipt_image(width, height).save(buffer, format="JPEG", quality=90)
    return buffer.getvalue()


def receipt_webp(width: int = 480, height: int = 320) -> bytes:
    buffer = BytesIO()
    _receipt_image(width, height).save(buffer, format="WEBP", quality=90)
    return buffer.getvalue()


def tall_image(width: int = 2000, height: int = 900) -> bytes:
    """A PNG wider than the 1600 px thumbnail bound."""
    buffer = BytesIO()
    _receipt_image(width, height).save(buffer, format="PNG")
    return buffer.getvalue()


def jpeg_with_gps(width: int = 640, height: int = 480) -> bytes:
    """JPEG carrying an EXIF orientation tag and a GPS IFD."""
    exif = Image.Exif()
    exif[0x0112] = 1  # Orientation
    exif[0x8825] = {  # GPSInfo: 10°30'0"N 105°45'0"E
        1: "N",
        2: (10.0, 30.0, 0.0),
        3: "E",
        4: (105.0, 45.0, 0.0),
    }
    buffer = BytesIO()
    _receipt_image(width, height).save(buffer, format="JPEG", quality=90, exif=exif)
    return buffer.getvalue()
