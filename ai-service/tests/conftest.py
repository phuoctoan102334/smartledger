"""Shared test fixtures.

Each factory call builds a fresh app and rate limiter, so tests never leak
state into each other. The Ollama probe is replaced to keep tests offline.
"""

from __future__ import annotations

import json
from collections.abc import Callable, Sequence
from pathlib import Path
from typing import Any

import httpx
import pytest
from fastapi.testclient import TestClient

from app.config import Settings
from app.main import create_app
from app.routers.extract import get_ollama_client
from app.routers.health import probe_ollama
from app.services.ollama import OllamaClient

FIXTURES_DIR = Path(__file__).resolve().parents[2] / "docs" / "api" / "fixtures"


def make_client(
    settings: Settings,
    *,
    host: str = "127.0.0.1",
    ollama_available: bool = True,
) -> TestClient:
    app = create_app(settings)
    app.dependency_overrides[probe_ollama] = lambda: ollama_available
    return TestClient(app, client=(host, 50_000))


@pytest.fixture
def settings() -> Settings:
    return Settings(
        _env_file=None,
        service_token="",
        rate_limit_per_minute=30,
        log_level="DEBUG",
    )


@pytest.fixture
def client(settings: Settings) -> TestClient:
    return make_client(settings)


@pytest.fixture
def client_factory() -> Callable[..., TestClient]:
    return make_client


class FakeOllamaTransport:
    """Queue of model contents/responses/exceptions; records request bodies."""

    def __init__(self, responses: Sequence[str | httpx.Response | BaseException]) -> None:
        self._responses = list(responses)
        self.requests: list[dict[str, Any]] = []
        self.paths: list[str] = []

    def __call__(self, request: httpx.Request) -> httpx.Response:
        self.paths.append(request.url.path)
        self.requests.append(json.loads(request.content))
        if not self._responses:
            raise AssertionError("unexpected extra Ollama call")
        item = self._responses.pop(0)
        if isinstance(item, BaseException):
            raise item
        if isinstance(item, httpx.Response):
            return item
        return httpx.Response(
            200,
            json={"message": {"role": "assistant", "content": item}},
        )


@pytest.fixture
def fake_ollama() -> Callable[..., tuple[OllamaClient, FakeOllamaTransport]]:
    """Build a client backed by ``httpx.MockTransport`` (no real model)."""

    def _make(
        responses: Sequence[str | httpx.Response | BaseException],
    ) -> tuple[OllamaClient, FakeOllamaTransport]:
        handler = FakeOllamaTransport(responses)
        client = OllamaClient(
            "http://ollama.test",
            model="qwen2.5:3b-instruct-q4_K_M",
            transport=httpx.MockTransport(handler),
        )
        return client, handler

    return _make


@pytest.fixture
def llm_client(
    client_factory: Callable[..., TestClient],
    settings: Settings,
    fake_ollama: Callable[..., tuple[OllamaClient, FakeOllamaTransport]],
) -> Callable[..., tuple[TestClient, FakeOllamaTransport]]:
    """App client whose ``get_ollama_client`` dependency is a fake transport."""

    def _make(
        responses: Sequence[str | httpx.Response | BaseException],
        **settings_overrides: Any,
    ) -> tuple[TestClient, FakeOllamaTransport]:
        ollama, handler = fake_ollama(responses)
        resolved = (
            settings.model_copy(update=settings_overrides) if settings_overrides else settings
        )
        test_client = client_factory(resolved)
        test_client.app.dependency_overrides[get_ollama_client] = lambda: ollama
        return test_client, handler

    return _make


@pytest.fixture
def extract_text_request() -> dict[str, Any]:
    """The shared fixture request; never copied into the test tree (M4.1)."""
    return json.loads((FIXTURES_DIR / "extract_text_request.json").read_text(encoding="utf-8"))


@pytest.fixture
def valid_llm_payload() -> dict[str, Any]:
    """A schema-valid model payload for the shared text fixture."""
    return {
        "items": [
            {
                "type": "expense",
                "amount": 45000,
                "occurred_at": "2026-12-03T12:00:00+07:00",
                "merchant": None,
                "note": "ăn phở",
                "category_id": "c1",
                "confidence": {"amount": 0.98, "date": 0.95, "type": 0.9, "category": 0.9},
                "flags": ["needs_review"],
                "evidence": {
                    "amount_text": "45k",
                    "date_text": "hôm qua",
                    "source": "llm",
                },
            }
        ]
    }
