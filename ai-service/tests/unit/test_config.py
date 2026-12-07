"""Config tests: the documented `.env.example` copy must start with defaults."""

from __future__ import annotations

import os
from pathlib import Path

import pytest

from app.config import Settings


def test_env_example_loads_with_defaults(tmp_path: Path, monkeypatch) -> None:
    for key in list(os.environ):
        if key.startswith("AI_"):
            monkeypatch.delenv(key)

    source = Path(__file__).resolve().parents[2] / ".env.example"
    env_file = tmp_path / ".env"
    env_file.write_text(source.read_text(encoding="utf-8"), encoding="utf-8")

    settings = Settings(_env_file=env_file)

    assert settings.service_token == ""
    assert settings.llm_model == "qwen2.5:3b-instruct-q4_K_M"
    assert settings.llm_timeout_seconds == 8.0
    assert settings.ocr_engine == "fake"
    assert settings.rate_limit_per_minute == 30
    assert settings.log_level == "INFO"


def test_invalid_log_level_is_rejected() -> None:
    with pytest.raises(ValueError):
        Settings(_env_file=None, log_level="LOUD")
