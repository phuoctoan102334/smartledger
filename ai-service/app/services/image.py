"""Image normalisation for ``/v1/extract/image``.

Images are decoded and re-encoded **in memory only**; nothing is written to
disk. Re-encoding through a fresh RGB image drops every EXIF/GPS tag, and the
size limit is enforced before decoding so a huge payload never reaches Pillow.

Error mapping follows ``docs/api/ai-service.md`` §6:
empty/garbage → ``image_unreadable`` (422), oversize → ``payload_too_large``
(413), PDF/other formats → ``unsupported_media`` (415).
"""

from __future__ import annotations

from io import BytesIO

from PIL import Image, ImageOps, UnidentifiedImageError

from app.errors import ApiError

#: Longest output edge; keeps OCR fast without losing receipt legibility.
MAX_EDGE = 1_600
JPEG_QUALITY = 85
SUPPORTED_FORMATS = frozenset({"JPEG", "PNG"})
#: A tiny PNG can claim a huge canvas; never let Pillow expand it in memory.
MAX_RECEIPT_PIXELS = 40_000_000
_MEGABYTE = 1024 * 1024


def prepare_image(raw: bytes, max_mb: int) -> bytes:
    """Validate, strip metadata and re-encode ``raw`` as a JPEG.

    Raises ``ApiError`` with a contract code; returns JPEG bytes on success.
    """
    if not raw:
        raise ApiError("image_unreadable")
    if len(raw) > max_mb * _MEGABYTE:
        raise ApiError("payload_too_large")
    # Sniff the PDF header before Pillow: "unsupported" and "unreadable" are
    # different messages for the user (re-pick a file vs. shoot again).
    if raw[:1024].lstrip().startswith(b"%PDF-"):
        raise ApiError("unsupported_media")

    try:
        with Image.open(BytesIO(raw)) as opened:
            if opened.format not in SUPPORTED_FORMATS:
                raise ApiError("unsupported_media")
            # Check the declared canvas before any decode/transpose: Pillow
            # reads IHDR lazily, so a 100-byte bomb can claim gigapixels.
            if opened.width * opened.height > MAX_RECEIPT_PIXELS:
                raise ApiError("payload_too_large")
            # EXIF orientation is honoured then thrown away with the metadata.
            upright = ImageOps.exif_transpose(opened)
            image = upright.convert("RGB")
    except ApiError:
        raise
    except (
        UnidentifiedImageError,
        OSError,
        SyntaxError,
        ValueError,
        Image.DecompressionBombError,
    ) as exc:
        raise ApiError("image_unreadable") from exc

    image.thumbnail((MAX_EDGE, MAX_EDGE), Image.Resampling.LANCZOS)
    output = BytesIO()
    # No ``exif=``/``icc_profile=`` argument: the saved file carries no tags.
    image.save(output, format="JPEG", quality=JPEG_QUALITY)
    return output.getvalue()


__all__ = [
    "MAX_EDGE",
    "MAX_RECEIPT_PIXELS",
    "SUPPORTED_FORMATS",
    "prepare_image",
]
