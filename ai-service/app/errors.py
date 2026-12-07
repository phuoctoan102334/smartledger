"""Error codes and the single error envelope.

The table mirrors ``docs/api/ai-service.md`` §6. Keep it in sync with that
document and the shared fixtures; the contract test asserts both sides.
"""

from __future__ import annotations

import secrets
import time

from fastapi import Request
from fastapi.responses import JSONResponse

from app.schemas import ErrorEnvelope

_CROCKFORD = "0123456789ABCDEFGHJKMNPQRSTVWXYZ"

# code -> (http status, retryable, default message)
ERROR_DEFINITIONS: dict[str, tuple[int, bool, str]] = {
    "invalid_request": (400, False, "Dữ liệu request không hợp lệ."),
    "unauthorized": (401, False, "Token không hợp lệ hoặc bị thiếu."),
    "payload_too_large": (413, False, "Ảnh vượt quá kích thước cho phép."),
    "unsupported_media": (415, False, "Định dạng tệp không được hỗ trợ."),
    "image_unreadable": (422, False, "Không đọc được ảnh. Hãy chụp lại hoặc nhập tay."),
    "rate_limited": (429, True, "Quá nhiều yêu cầu. Vui lòng thử lại sau."),
    "ocr_unavailable": (503, True, "Bộ OCR chưa sẵn sàng."),
    "model_unavailable": (503, True, "Mô hình LLM chưa sẵn sàng. Vui lòng thử lại."),
    "invalid_model_output": (502, False, "Mô hình trả kết quả không hợp lệ."),
    "timeout": (504, True, "Dịch vụ xử lý quá lâu. Vui lòng thử lại."),
    "internal": (500, False, "Lỗi nội bộ của dịch vụ."),
}

# Framework-raised HTTP statuses mapped onto contract codes.
HTTP_STATUS_TO_CODE: dict[int, str] = {
    400: "invalid_request",
    401: "unauthorized",
    413: "payload_too_large",
    415: "unsupported_media",
    422: "image_unreadable",
    429: "rate_limited",
    500: "internal",
    502: "invalid_model_output",
    503: "model_unavailable",
    504: "timeout",
}


class ApiError(Exception):
    """Raise to produce a contract-shaped error response."""

    def __init__(self, code: str, message: str | None = None) -> None:
        if code not in ERROR_DEFINITIONS:
            raise ValueError(f"Unknown error code: {code}")
        self.code = code
        self.message = message or ERROR_DEFINITIONS[code][2]
        super().__init__(self.message)


def new_request_id() -> str:
    """Generate a ULID-shaped ``req_`` id (timestamp + 80 random bits)."""
    value = (int(time.time() * 1000) << 80) | secrets.randbits(80)
    chars: list[str] = []
    for _ in range(26):
        chars.append(_CROCKFORD[value & 31])
        value >>= 5
    return "req_" + "".join(reversed(chars))


def error_response(request: Request, code: str, message: str | None = None) -> JSONResponse:
    """Build the error envelope and remember the code for the access log."""
    status_code, retryable, default_message = ERROR_DEFINITIONS[code]
    request_id = getattr(request.state, "request_id", None) or new_request_id()
    request.state.request_id = request_id
    request.state.error_code = code
    envelope = ErrorEnvelope(
        code=code,
        message=message or default_message,
        retryable=retryable,
        request_id=request_id,
    )
    return JSONResponse(
        status_code=status_code,
        content=envelope.model_dump(),
        headers={"X-Request-Id": request_id},
    )
