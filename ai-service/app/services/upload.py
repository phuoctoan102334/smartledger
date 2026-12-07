"""Bounded, RAM-only multipart parsing for ``/v1/extract/image``.

``File()``/``Form()`` parameters make Starlette parse the whole body before the
route runs. Its ``MultiPartParser`` spools file parts over 1 MB to disk, which
breaks the RAM-only contract and spends disk I/O before our size check can
answer 413. We therefore parse manually with an explicit byte budget and a
spool threshold above the largest accepted request, so valid photos never roll
over to a temporary file.
"""

from __future__ import annotations

from collections.abc import AsyncGenerator, AsyncIterator
from dataclasses import dataclass

from starlette.datastructures import UploadFile
from starlette.formparsers import MultiPartException, MultiPartParser
from starlette.requests import Request

from app.errors import ApiError

_MEGABYTE = 1024 * 1024
#: Room for boundaries, part headers and the three text fields.
_FORM_OVERHEAD = 64 * 1024
#: A `context` JSON string never needs more than 64 KB.
MAX_FIELD_BYTES = 64 * 1024

ALLOWED_IMAGE_TYPES = frozenset({"image/jpeg", "image/jpg", "image/png"})


@dataclass(frozen=True, slots=True)
class ImageForm:
    """Validated multipart contents; the image bytes are already in memory."""

    image: bytes
    now: str
    timezone: str
    context: str


async def read_image_form(request: Request, max_image_mb: int) -> ImageForm:
    """Parse one image plus three text fields under a hard byte budget."""
    limit = max_image_mb * _MEGABYTE
    total_limit = limit + _FORM_OVERHEAD
    _check_content_length(request, total_limit)

    content_type = request.headers.get("content-type", "")
    media_type, _, params = content_type.partition(";")
    if media_type.strip().lower() != "multipart/form-data" or "boundary=" not in params:
        raise ApiError("invalid_request", "Request multipart không hợp lệ.")

    parser = MultiPartParser(
        request.headers,
        _bounded_stream(request.stream(), total_limit),
        max_files=1,
        max_fields=3,
        max_part_size=MAX_FIELD_BYTES,
    )
    # Rollover starts above the whole accepted request size: a file within
    # `max_image_mb` stays in RAM. The parser closes these on any parse error.
    parser.spool_max_size = total_limit + 1
    try:
        form = await parser.parse()
    except MultiPartException as exc:
        raise ApiError("invalid_request", "Request multipart không hợp lệ.") from exc

    try:
        file = form.get("file")
        if not isinstance(file, UploadFile):
            raise ApiError("invalid_request", "Thiếu phần `file`.")
        now = form.get("now")
        timezone_name = form.get("timezone")
        context = form.get("context")
        if not isinstance(now, str) or not now.strip():
            raise ApiError("invalid_request", "Thiếu hoặc rỗng `now`.")
        if not isinstance(timezone_name, str) or not timezone_name.strip():
            raise ApiError("invalid_request", "Thiếu hoặc rỗng `timezone`.")
        if not isinstance(context, str) or not context.strip():
            raise ApiError("invalid_request", "Thiếu hoặc rỗng `context`.")
        _check_media_type(file.content_type)
        image = await file.read()
    finally:
        await form.close()

    return ImageForm(image=image, now=now, timezone=timezone_name, context=context)


def _check_content_length(request: Request, total_limit: int) -> None:
    """Reject a declared oversize before a single body byte is consumed."""
    raw = request.headers.get("content-length")
    if raw is None:
        raise ApiError("invalid_request", "Thiếu Content-Length.")
    try:
        declared = int(raw)
    except ValueError as exc:
        raise ApiError("invalid_request", "Content-Length không hợp lệ.") from exc
    if declared < 0 or declared > total_limit:
        raise ApiError("payload_too_large")


def _check_media_type(content_type: str | None) -> None:
    media_type = (content_type or "").split(";", 1)[0].strip().lower()
    if media_type not in ALLOWED_IMAGE_TYPES:
        raise ApiError("unsupported_media")


async def _bounded_stream(
    stream: AsyncIterator[bytes], limit: int
) -> AsyncGenerator[bytes, None]:
    """Stop feeding the parser once the body exceeds ``limit`` bytes."""
    received = 0
    async for chunk in stream:
        received += len(chunk)
        if received > limit:
            raise ApiError("payload_too_large")
        yield chunk


__all__ = ["ImageForm", "MAX_FIELD_BYTES", "read_image_form"]
