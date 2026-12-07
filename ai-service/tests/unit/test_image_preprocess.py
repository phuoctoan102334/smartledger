"""Image preprocessing (M4.4): limits, formats, EXIF stripping, resize."""

from __future__ import annotations

import zlib
from io import BytesIO

import pytest
from PIL import Image

from app.errors import ApiError
from app.services.image import MAX_EDGE, MAX_RECEIPT_PIXELS, prepare_image
from tests.fixtures.make_images import (
    jpeg_with_gps,
    receipt_png,
    receipt_webp,
    tall_image,
)


def _error_code(raw: bytes, max_mb: int = 10) -> str:
    with pytest.raises(ApiError) as excinfo:
        prepare_image(raw, max_mb)
    return excinfo.value.code


def test_empty_payload_is_unreadable() -> None:
    assert _error_code(b"") == "image_unreadable"


def test_size_limit_is_enforced_before_decoding() -> None:
    """Garbage bytes over the limit must be 413, not 422."""
    limit = 1024 * 1024
    assert _error_code(b"x" * (limit + 1), max_mb=1) == "payload_too_large"


def test_pdf_is_unsupported_media() -> None:
    assert _error_code(b"%PDF-1.7\n%\xe2\xe3\xcf\xd3\n") == "unsupported_media"


def test_garbage_bytes_are_unreadable() -> None:
    assert _error_code(b"definitely not an image") == "image_unreadable"


def test_png_is_reencoded_as_jpeg() -> None:
    output = prepare_image(receipt_png(), 10)

    with Image.open(BytesIO(output)) as image:
        assert image.format == "JPEG"
        assert image.mode == "RGB"
    assert output.startswith(b"\xff\xd8\xff")


def test_webp_is_unsupported() -> None:
    """Contract §2 allows only JPEG/PNG; WebP is rejected even if Pillow reads it."""
    assert _error_code(receipt_webp()) == "unsupported_media"


def _png_bomb(width: int, height: int) -> bytes:
    """A valid tiny PNG whose IHDR claims a huge canvas (no pixels allocated)."""
    buffer = BytesIO()
    Image.new("RGB", (1, 1)).save(buffer, format="PNG")
    raw = bytearray(buffer.getvalue())
    raw[16:20] = width.to_bytes(4, "big")
    raw[20:24] = height.to_bytes(4, "big")
    raw[29:33] = zlib.crc32(raw[12:29]).to_bytes(4, "big")
    return bytes(raw)


def test_decompression_bomb_is_rejected_before_decode() -> None:
    side = 7000  # 49 MP > 40 MP cap, but the payload is only ~70 bytes
    bomb = _png_bomb(side, side)

    assert len(bomb) < 1024
    assert side * side > MAX_RECEIPT_PIXELS
    assert _error_code(bomb) == "payload_too_large"


def test_exif_and_gps_are_stripped() -> None:
    original = jpeg_with_gps()
    assert b"Exif" in original  # the fixture really carries metadata

    output = prepare_image(original, 10)

    assert b"Exif" not in output
    with Image.open(BytesIO(output)) as image:
        assert dict(image.getexif()) == {}


def test_large_image_is_thumbnailed_to_max_edge() -> None:
    output = prepare_image(tall_image(2000, 900), 10)

    with Image.open(BytesIO(output)) as image:
        assert max(image.size) <= MAX_EDGE
        assert image.size[0] == MAX_EDGE
