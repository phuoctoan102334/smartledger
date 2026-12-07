"""Shared test fixtures.

Each factory call builds a fresh app and rate limiter, so tests never leak
state into each other. The Ollama probe is replaced to keep tests offline.
"""

from __future__ import annotations

from collections.abc import Callable

import pytest
from fastapi.testclient import TestClient

from app.config import Settings
from app.main import create_app
from app.routers.health import probe_ollama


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
