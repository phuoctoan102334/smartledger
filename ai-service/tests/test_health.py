"""Health contract tests (M4.2): shape matches the shared fixture."""

from __future__ import annotations

import json
import re
from pathlib import Path

from fastapi.testclient import TestClient

from app.config import Settings
from app.pipelines.common import prompt_fingerprint
from app.routers import health

FIXTURES = Path(__file__).resolve().parents[2] / "docs" / "api" / "fixtures"
PIPELINE_VERSION_RE = re.compile(r"^parser-\d+\.\d+\+.+\+prompt-[0-9a-f]{8}$")


def test_health_contract_shape(client: TestClient) -> None:
    response = client.get("/v1/health")
    assert response.status_code == 200
    body = response.json()
    fixture = json.loads((FIXTURES / "health_response.json").read_text(encoding="utf-8"))

    assert set(body) >= set(fixture)
    assert body["schema_version"] == fixture["schema_version"] == 1
    assert body["status"] in {"ok", "degraded"}
    assert set(body["models"]) == {"llm", "ocr"}
    assert set(body["capabilities"]) >= {"text", "image", "voice"}
    assert PIPELINE_VERSION_RE.match(body["pipeline_version"])
    assert body["capabilities"]["text"] is True
    assert body["capabilities"]["voice"] is False
    assert response.headers["X-Request-Id"]


def test_health_ok_when_model_and_ocr_available(client: TestClient) -> None:
    body = client.get("/v1/health").json()

    assert body["status"] == "ok"
    assert body["models"]["llm"] == "qwen2.5:3b-instruct-q4_K_M"
    assert body["models"]["ocr"] == "fake"
    assert body["capabilities"]["image"] is True
    assert body["pipeline_version"] == (
        f"parser-3.0+qwen2.5:3b-instruct-q4_K_M+prompt-{prompt_fingerprint()}"
    )


def test_health_degraded_when_model_missing(
    client_factory,
    settings,
) -> None:
    client = client_factory(settings, ollama_available=False)
    body = client.get("/v1/health").json()

    assert body["status"] == "degraded"
    assert body["models"]["llm"] is None
    assert body["models"]["ocr"] == "fake"


def test_health_degraded_when_paddle_ocr_not_installed(client_factory) -> None:
    client = client_factory(
        Settings(_env_file=None, service_token="", ocr_engine="paddle"),
        ollama_available=True,
    )
    body = client.get("/v1/health").json()

    assert body["status"] == "degraded"
    assert body["models"]["ocr"] is None
    assert body["capabilities"]["image"] is False


def test_health_ok_when_paddle_extra_is_installed(client_factory, monkeypatch) -> None:
    """A Paddle install must not be reported as degraded (M4.4 review I1)."""
    monkeypatch.setattr(
        health,
        "find_spec",
        lambda name: object() if name == "paddleocr" else None,
    )
    client = client_factory(
        Settings(_env_file=None, service_token="", ocr_engine="paddle", ocr_lang="vi"),
        ollama_available=True,
    )

    body = client.get("/v1/health").json()

    fixture = json.loads((FIXTURES / "health_response.json").read_text(encoding="utf-8"))

    assert body["status"] == "ok"
    assert body["models"]["ocr"] == "paddle:vi"
    assert body["models"]["ocr"] == fixture["models"]["ocr"]
    assert body["capabilities"]["image"] is True


def test_request_id_header_is_echoed(client: TestClient) -> None:
    response = client.get("/v1/health", headers={"X-Request-Id": "req_test_echo"})

    assert response.status_code == 200
    assert response.headers["X-Request-Id"] == "req_test_echo"
