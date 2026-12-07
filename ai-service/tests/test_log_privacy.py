"""Access log must never contain user content or tokens (NFR-14)."""

from __future__ import annotations

import logging

from fastapi import FastAPI

from app.config import Settings
from app.errors import ApiError

SENSITIVE_TEXT = "ăn phở 45000"
SENSITIVE_TOKEN = "tok_super_secret_123"


def _add_echo_route(app: FastAPI) -> None:
    @app.get("/test/echo")
    def _echo(q: str) -> dict[str, str]:
        raise ApiError("invalid_request")


def test_access_log_has_no_content_and_no_token(
    client_factory,
    caplog,
) -> None:
    settings = Settings(
        _env_file=None,
        service_token=SENSITIVE_TOKEN,
        rate_limit_per_minute=0,
        log_level="DEBUG",
    )
    client = client_factory(settings)
    _add_echo_route(client.app)
    caplog.set_level(logging.DEBUG, logger="ai_service.access")

    response = client.get(
        "/test/echo",
        params={"q": SENSITIVE_TEXT},
        headers={
            "Authorization": f"Bearer {SENSITIVE_TOKEN}",
            "X-Request-Id": "req_log_test",
        },
    )
    unauthorized = client.get("/v1/health", headers={"Authorization": "Bearer wrong-token"})

    assert response.status_code == 400
    assert unauthorized.status_code == 401

    logged = caplog.text
    assert "req_log_test" in logged
    assert "route=/test/echo" in logged
    assert "status=400" in logged
    assert "error_code=invalid_request" in logged
    assert "error_code=unauthorized" in logged
    assert SENSITIVE_TEXT not in logged
    assert "45000" not in logged
    assert SENSITIVE_TOKEN not in logged
    assert "wrong-token" not in logged
