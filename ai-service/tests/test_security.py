"""Auth, rate limit, CORS and error-envelope tests (M4.2)."""

from __future__ import annotations

from fastapi.testclient import TestClient

from app.config import Settings
from app.errors import ERROR_DEFINITIONS

# Mirror of docs/api/ai-service.md §6; the app table must match it exactly.
CONTRACT_ERRORS = {
    "invalid_request": (400, False),
    "unauthorized": (401, False),
    "payload_too_large": (413, False),
    "unsupported_media": (415, False),
    "image_unreadable": (422, False),
    "rate_limited": (429, True),
    "ocr_unavailable": (503, True),
    "model_unavailable": (503, True),
    "invalid_model_output": (502, False),
    "timeout": (504, True),
    "internal": (500, False),
}

TOKEN = "test-token-abc"


def test_error_table_matches_contract() -> None:
    actual = {
        code: (status, retryable)
        for code, (status, retryable, _message) in ERROR_DEFINITIONS.items()
    }
    assert actual == CONTRACT_ERRORS


def test_missing_token_is_unauthorized(client_factory) -> None:
    client = client_factory(Settings(_env_file=None, service_token=TOKEN))
    response = client.get("/v1/health")

    assert response.status_code == 401
    body = response.json()
    assert set(body) == {"code", "message", "retryable", "request_id"}
    assert body["code"] == "unauthorized"
    assert body["retryable"] is False
    assert body["request_id"] == response.headers["X-Request-Id"]


def test_wrong_token_is_unauthorized(client_factory) -> None:
    client = client_factory(Settings(_env_file=None, service_token=TOKEN))
    response = client.get("/v1/health", headers={"Authorization": "Bearer wrong"})

    assert response.status_code == 401
    assert response.json()["code"] == "unauthorized"


def test_valid_token_allows_request(client_factory) -> None:
    client = client_factory(Settings(_env_file=None, service_token=TOKEN))
    response = client.get("/v1/health", headers={"Authorization": f"Bearer {TOKEN}"})

    assert response.status_code == 200


def test_empty_token_allows_loopback(client: TestClient) -> None:
    assert client.get("/v1/health").status_code == 200


def test_empty_token_rejects_non_loopback(client_factory) -> None:
    client = client_factory(
        Settings(_env_file=None, service_token=""),
        host="203.0.113.9",
    )
    response = client.get("/v1/health")

    assert response.status_code == 401
    assert response.json()["code"] == "unauthorized"


def test_rate_limit_returns_retryable_envelope(client_factory) -> None:
    settings = Settings(_env_file=None, service_token="", rate_limit_per_minute=2)
    client = client_factory(settings)

    assert client.get("/v1/health").status_code == 200
    assert client.get("/v1/health").status_code == 200
    response = client.get("/v1/health")

    assert response.status_code == 429
    body = response.json()
    assert body["code"] == "rate_limited"
    assert body["retryable"] is True
    assert response.headers["Retry-After"]


def test_validation_error_uses_envelope(client: TestClient) -> None:
    @client.app.get("/test/validation")
    def _validation(value: int) -> dict[str, int]:
        return {"value": value}

    response = client.get("/test/validation", params={"value": "not-an-int"})

    assert response.status_code == 400
    body = response.json()
    assert set(body) == {"code", "message", "retryable", "request_id"}
    assert body["code"] == "invalid_request"
    assert body["retryable"] is False


def test_unknown_route_uses_envelope(client: TestClient) -> None:
    response = client.get("/v1/not-a-route")

    assert response.status_code == 404
    body = response.json()
    assert set(body) == {"code", "message", "retryable", "request_id"}
    assert body["code"] == "invalid_request"


def test_cors_disabled_by_default(client: TestClient) -> None:
    response = client.get("/v1/health", headers={"Origin": "http://example.test"})

    assert "access-control-allow-origin" not in response.headers


def test_cors_enabled_for_configured_origin(client_factory) -> None:
    settings = Settings(_env_file=None, cors_origins="http://localhost:3000")
    client = client_factory(settings)
    response = client.get("/v1/health", headers={"Origin": "http://localhost:3000"})

    assert response.headers["access-control-allow-origin"] == "http://localhost:3000"
