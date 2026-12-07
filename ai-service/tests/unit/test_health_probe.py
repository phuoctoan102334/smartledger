"""Ollama probe tests for the degraded/healthy branches (contract §3.1)."""

from __future__ import annotations

from collections.abc import Callable

import httpx

from app.config import Settings
from app.routers import health


def _settings(**overrides) -> Settings:
    return Settings(_env_file=None, service_token="", **overrides)


def _install(monkeypatch, handler: Callable[[httpx.Request], httpx.Response]) -> None:
    transport = httpx.MockTransport(handler)

    def fake_client() -> httpx.AsyncClient:
        return httpx.AsyncClient(transport=transport, timeout=1.0)

    monkeypatch.setattr(health, "_client", fake_client)


async def test_probe_true_when_model_tag_present(monkeypatch) -> None:
    _install(
        monkeypatch,
        lambda request: httpx.Response(
            200, json={"models": [{"name": "qwen2.5:3b-instruct-q4_K_M"}]}
        ),
    )

    assert await health.probe_ollama(_settings()) is True


async def test_probe_false_when_model_tag_missing(monkeypatch) -> None:
    _install(
        monkeypatch,
        lambda request: httpx.Response(200, json={"models": [{"name": "other:latest"}]}),
    )

    assert await health.probe_ollama(_settings()) is False


async def test_probe_false_on_http_error(monkeypatch) -> None:
    _install(monkeypatch, lambda request: httpx.Response(503))

    assert await health.probe_ollama(_settings()) is False


async def test_probe_false_on_invalid_json(monkeypatch) -> None:
    _install(monkeypatch, lambda request: httpx.Response(200, content=b"not-json"))

    assert await health.probe_ollama(_settings()) is False


async def test_probe_false_on_transport_error(monkeypatch) -> None:
    def handler(request: httpx.Request) -> httpx.Response:
        raise httpx.ConnectError("offline", request=request)

    _install(monkeypatch, handler)

    assert await health.probe_ollama(_settings()) is False
