"""Bounded multipart parsing (M4.4 review C1): no body read past the budget."""

from __future__ import annotations

import pytest
from starlette.requests import Request

from app.errors import ApiError
from app.services.upload import read_image_form


def _request(headers: dict[str, str], body: bytes = b"") -> tuple[Request, list[int]]:
    reads: list[int] = []
    sent = False

    async def receive():
        nonlocal sent
        reads.append(1)
        if sent:
            return {"type": "http.request", "body": b"", "more_body": False}
        sent = True
        return {"type": "http.request", "body": body, "more_body": False}

    scope = {
        "type": "http",
        "method": "POST",
        "path": "/v1/extract/image",
        "headers": [
            (name.lower().encode("latin-1"), value.encode("latin-1"))
            for name, value in headers.items()
        ],
    }
    return Request(scope, receive), reads


async def test_oversized_content_length_is_rejected_before_reading_body() -> None:
    request, reads = _request(
        {
            "content-type": "multipart/form-data; boundary=x",
            "content-length": "999999999",
        }
    )

    with pytest.raises(ApiError) as excinfo:
        await read_image_form(request, 1)

    assert excinfo.value.code == "payload_too_large"
    assert reads == []


async def test_missing_content_length_is_invalid_request() -> None:
    request, reads = _request({"content-type": "multipart/form-data; boundary=x"})

    with pytest.raises(ApiError) as excinfo:
        await read_image_form(request, 1)

    assert excinfo.value.code == "invalid_request"
    assert reads == []


async def test_non_multipart_request_is_invalid_request() -> None:
    request, reads = _request(
        {"content-type": "application/json", "content-length": "10"}, b"{}"
    )

    with pytest.raises(ApiError) as excinfo:
        await read_image_form(request, 1)

    assert excinfo.value.code == "invalid_request"
    assert reads == []


async def test_multipart_without_boundary_is_invalid_request() -> None:
    request, reads = _request(
        {"content-type": "multipart/form-data", "content-length": "2"}, b"--"
    )

    with pytest.raises(ApiError) as excinfo:
        await read_image_form(request, 1)

    assert excinfo.value.code == "invalid_request"
    assert reads == []


async def test_form_without_file_part_is_invalid_request() -> None:
    body = (
        b"--x\r\n"
        b'Content-Disposition: form-data; name="now"\r\n\r\n'
        b"2026-12-01T10:00:00+07:00\r\n--x--\r\n"
    )
    request, _ = _request(
        {
            "content-type": "multipart/form-data; boundary=x",
            "content-length": str(len(body)),
        },
        body,
    )

    with pytest.raises(ApiError) as excinfo:
        await read_image_form(request, 1)

    assert excinfo.value.code == "invalid_request"


async def test_field_over_budget_is_invalid_request() -> None:
    huge_context = b'{"categories":[' + b"x" * (64 * 1024 + 1) + b"]}"
    body = (
        b"--x\r\n"
        b'Content-Disposition: form-data; name="context"\r\n\r\n'
        + huge_context
        + b"\r\n--x--\r\n"
    )
    request, _ = _request(
        {
            "content-type": "multipart/form-data; boundary=x",
            "content-length": str(len(body)),
        },
        body,
    )

    with pytest.raises(ApiError) as excinfo:
        await read_image_form(request, 10)

    assert excinfo.value.code == "invalid_request"
