"""``POST /v1/extract/image`` end-to-end (M4.4), no Paddle and no GPU."""

from __future__ import annotations

import importlib.util
import json
import logging
import re
from typing import Any

import httpx
import pytest
import starlette.formparsers
from fastapi.testclient import TestClient

from app.config import Settings
from tests.fixtures.make_images import (
    jpeg_with_gps,
    large_receipt_png,
    receipt_png,
    receipt_webp,
)

ENDPOINT = "/v1/extract/image"
NOW = "2026-12-01T10:00:00+07:00"
TZ = "Asia/Ho_Chi_Minh"
CONTEXT = json.dumps(
    {
        "categories": [{"id": "c1", "name": "Ăn uống"}],
        "recent_merchants": ["PHỞ 24"],
    }
)
RECEIPT_TEXT = "NHÀ HÀNG PHỞ 24\nNgày 30/11/2026\nTổng cộng 185.000"
PIPELINE_VERSION_RE = re.compile(r"^parser-\d+\.\d+\+.+\+prompt-[0-9a-f]{8}$")


def _payload(**overrides: Any) -> str:
    item: dict[str, Any] = {
        "type": "expense",
        "amount": 185000,
        "occurred_at": "2026-11-30T12:00:00+07:00",
        "merchant": "NHÀ HÀNG PHỞ 24",
        "note": None,
        "category_id": "c1",
        "confidence": {"amount": 0.95, "date": 0.9, "type": 0.9, "category": 0.9},
        "flags": [],
        "evidence": {
            "amount_text": "185.000",
            "date_text": "30/11/2026",
            "source": "llm",
        },
    }
    item.update(overrides)
    return json.dumps({"items": [item]}, ensure_ascii=False)


def _post(
    client: TestClient,
    image: bytes,
    *,
    content_type: str = "image/png",
    now: str = NOW,
    timezone: str = TZ,
    context: str = CONTEXT,
) -> Any:
    return client.post(
        ENDPOINT,
        files={"file": ("receipt.png", image, content_type)},
        data={"now": now, "timezone": timezone, "context": context},
    )


def test_typical_receipt_rules_and_llm(llm_client) -> None:
    """FR-CAP-02: 185.000 / 2026-11-30 / merchant PHỞ 24, ocr_text kept."""
    client, handler = llm_client([_payload()], fake_ocr_text=RECEIPT_TEXT)

    response = _post(client, receipt_png())

    assert response.status_code == 200
    body = response.json()
    item = body["items"][0]
    assert body["schema_version"] == 1
    assert body["mode"] == "llm"
    assert body["warnings"] == []
    assert PIPELINE_VERSION_RE.match(body["pipeline_version"])
    assert isinstance(item["amount"], int)
    assert item["amount"] == 185000
    assert item["occurred_at"].startswith("2026-11-30T12:00:00")
    assert "PHỞ 24" in item["merchant"]
    assert item["category_id"] == "c1"
    assert "no_amount" not in item["flags"]
    assert "amount_not_in_ocr" not in item["flags"]
    assert body["ocr_text"] == RECEIPT_TEXT
    assert body["diagnostics"]["ocr_engine"] == "fake"
    assert body["diagnostics"]["llm_attempts"] == 1
    assert body["diagnostics"]["json_valid_first_try"] is True
    assert len(handler.requests) == 1
    assert handler.paths == ["/api/chat"]
    # The OCR text is passed to the model as data, never as system prompt.
    user_message = handler.requests[0]["messages"][1]["content"]
    assert "<data>" in user_message
    assert "Tổng cộng 185.000" in user_message


def test_llm_amount_absent_from_ocr_is_rejected(llm_client) -> None:
    evidence = {"amount_text": "200.000", "date_text": None, "source": "llm"}
    client, _ = llm_client(
        [_payload(amount=200000, evidence=evidence)],
        fake_ocr_text=RECEIPT_TEXT,
    )

    response = _post(client, receipt_png())

    assert response.status_code == 200
    item = response.json()["items"][0]
    assert item["amount"] == 185000
    assert "amount_not_in_ocr" in item["flags"]
    assert item["confidence"]["amount"] <= 0.5


def test_llm_amount_without_rules_amount_is_kept_but_flagged(llm_client) -> None:
    client, _ = llm_client(
        [_payload(amount=999000)],
        fake_ocr_text="NHÀ HÀNG PHỞ 24\nNgày 30/11/2026",
    )

    response = _post(client, receipt_png())

    item = response.json()["items"][0]
    assert item["amount"] == 999000
    assert "amount_not_in_ocr" in item["flags"]
    assert item["confidence"]["amount"] <= 0.5


def test_llm_down_returns_degraded_with_ocr_item(llm_client) -> None:
    """FR-CAP-10: model failure never fails the image request."""
    client, handler = llm_client(
        [httpx.ConnectError("ollama is off")],
        fake_ocr_text=RECEIPT_TEXT,
    )

    response = _post(client, receipt_png())

    assert response.status_code == 200
    body = response.json()
    assert body["mode"] == "degraded"
    assert body["warnings"] == ["llm_unavailable"]
    item = body["items"][0]
    assert item["amount"] == 185000
    assert item["evidence"]["source"] == "ocr"
    assert body["ocr_text"] == RECEIPT_TEXT
    assert body["diagnostics"]["llm_attempts"] == 1
    assert body["diagnostics"]["json_valid_first_try"] is False
    assert len(handler.requests) == 1


def test_invalid_llm_json_returns_degraded(llm_client) -> None:
    client, _ = llm_client(["{not json"], fake_ocr_text=RECEIPT_TEXT)

    body = _post(client, receipt_png()).json()

    assert body["mode"] == "degraded"
    assert "llm_unavailable" in body["warnings"]
    assert body["items"][0]["amount"] == 185000


def test_no_amount_returns_zero_and_flags(llm_client) -> None:
    client, _ = llm_client(
        [httpx.ConnectError("off")],
        fake_ocr_text="NHÀ HÀNG PHỞ 24\nNgày 30/11/2026",
    )

    response = _post(client, receipt_png())

    assert response.status_code == 200
    item = response.json()["items"][0]
    assert item["amount"] == 0
    assert {"no_amount", "needs_review"} <= set(item["flags"])


@pytest.mark.parametrize(
    ("field", "value"),
    [
        ("now", "không-phải-thời-gian"),
        ("timezone", "Không/Có"),
        ("context", "not json"),
    ],
)
def test_invalid_form_fields_return_400(client: TestClient, field: str, value: str) -> None:
    response = _post(client, receipt_png(), **{field: value})

    assert response.status_code == 400
    assert response.json()["code"] == "invalid_request"


def test_without_total_largest_amount_needs_review(llm_client) -> None:
    client, _ = llm_client(
        [httpx.ConnectError("off")],
        fake_ocr_text="Cà phê 35.000\nBánh mì 45.000",
    )

    body = _post(client, receipt_png()).json()

    item = body["items"][0]
    assert item["amount"] == 45000
    assert {"multiple_amounts", "needs_review"} <= set(item["flags"])


def test_health_and_image_share_pipeline_version(llm_client) -> None:
    client, _ = llm_client([_payload()], fake_ocr_text=RECEIPT_TEXT)

    health_version = client.get("/v1/health").json()["pipeline_version"]
    body = _post(client, receipt_png()).json()

    assert body["pipeline_version"] == health_version


def test_paddle_missing_returns_503_retryable(client_factory) -> None:
    if importlib.util.find_spec("paddleocr") is not None:
        pytest.skip("PaddleOCR is installed; missing-module path not testable")
    client = client_factory(
        Settings(_env_file=None, service_token="", ocr_engine="paddle")
    )

    response = _post(client, receipt_png())

    assert response.status_code == 503
    body = response.json()
    assert body["code"] == "ocr_unavailable"
    assert body["retryable"] is True


def test_oversized_image_returns_413(client_factory) -> None:
    client = client_factory(
        Settings(_env_file=None, service_token="", max_image_mb=1)
    )
    oversized = b"\xff" * (1024 * 1024 + 1)

    response = _post(client, oversized, content_type="image/jpeg")

    assert response.status_code == 413
    assert response.json()["code"] == "payload_too_large"


def test_pdf_returns_415(client: TestClient) -> None:
    response = _post(client, b"%PDF-1.7\n...", content_type="application/pdf")

    assert response.status_code == 415
    assert response.json()["code"] == "unsupported_media"


def test_pdf_disguised_as_jpeg_returns_415(client: TestClient) -> None:
    response = _post(client, b"%PDF-1.7\n...", content_type="image/jpeg")

    assert response.status_code == 415
    assert response.json()["code"] == "unsupported_media"


def test_unknown_content_type_returns_415(client: TestClient) -> None:
    response = _post(client, b"hello", content_type="text/plain")

    assert response.status_code == 415
    assert response.json()["code"] == "unsupported_media"


def test_garbage_bytes_return_422(client: TestClient) -> None:
    response = _post(client, b"not an image at all", content_type="image/jpeg")

    assert response.status_code == 422
    assert response.json()["code"] == "image_unreadable"


def test_empty_file_returns_422(client: TestClient) -> None:
    response = _post(client, b"", content_type="image/jpeg")

    assert response.status_code == 422
    assert response.json()["code"] == "image_unreadable"


def test_webp_is_unsupported(client: TestClient) -> None:
    """Contract §2 allows only JPEG/PNG, even if Pillow can decode WebP."""
    response = _post(client, receipt_webp(), content_type="image/webp")

    assert response.status_code == 415
    assert response.json()["code"] == "unsupported_media"


def test_large_valid_upload_stays_in_ram(llm_client, monkeypatch) -> None:
    """A ~3 MB image must not roll the multipart spool to disk (review C1)."""
    spools: list[Any] = []
    max_sizes: list[int] = []
    real_spool = starlette.formparsers.SpooledTemporaryFile

    class SpySpool(real_spool):  # type: ignore[valid-type,misc]
        def __init__(self, max_size: int = 0, mode: str = "w+b", **kwargs: Any) -> None:
            super().__init__(max_size=max_size, mode=mode, **kwargs)
            spools.append(self)
            max_sizes.append(max_size)

    monkeypatch.setattr(starlette.formparsers, "SpooledTemporaryFile", SpySpool)
    client, _ = llm_client([httpx.ConnectError("off")], fake_ocr_text=RECEIPT_TEXT)
    image = large_receipt_png()

    response = _post(client, image)

    assert response.status_code == 200
    assert spools, "parser must spool the image part"
    assert all(spool._rolled is False for spool in spools)
    assert all(size > len(image) for size in max_sizes)


def test_image_requires_token_when_configured(llm_client) -> None:
    client, _ = llm_client(
        [_payload()],
        fake_ocr_text=RECEIPT_TEXT,
        service_token="secret-token",
    )

    unauthorised = _post(client, receipt_png())
    assert unauthorised.status_code == 401
    assert unauthorised.json()["code"] == "unauthorized"

    allowed = client.post(
        ENDPOINT,
        files={"file": ("receipt.png", receipt_png(), "image/png")},
        data={"now": NOW, "timezone": TZ, "context": CONTEXT},
        headers={"Authorization": "Bearer secret-token"},
    )
    assert allowed.status_code == 200


def test_exif_gps_never_reaches_ocr_or_response(llm_client, caplog) -> None:
    caplog.set_level(logging.DEBUG)
    client, _ = llm_client(
        [httpx.ConnectError("off")],
        fake_ocr_text=RECEIPT_TEXT,
    )

    response = _post(client, jpeg_with_gps(), content_type="image/jpeg")

    assert response.status_code == 200
    # Pillow logs EXIF tags at DEBUG on both fixture creation and decode; those
    # are third-party logs. The app's own logs and response must stay clean.
    app_logs = "\n".join(
        record.getMessage()
        for record in caplog.records
        if record.name.startswith("ai_service")
    )
    assert app_logs
    for secret in ("GPSInfo", "10.5", "105.75", "0x8825"):
        assert secret not in app_logs
    assert "gps" not in json.dumps(response.json()).lower()


def test_logs_never_contain_ocr_text_or_amount(llm_client, caplog) -> None:
    caplog.set_level(logging.DEBUG)
    client, _ = llm_client([_payload()], fake_ocr_text=RECEIPT_TEXT)

    assert _post(client, receipt_png()).status_code == 200

    for secret in ("PHỞ", "Tổng cộng", "185.000", "185000", "30/11/2026"):
        assert secret not in caplog.text
