"""Runtime configuration.

Environment names use the ``AI_`` prefix (for example ``AI_SERVICE_TOKEN``).
Values are never logged. Defaults match the M4 contract in
``docs/api/ai-service.md``.
"""

from __future__ import annotations

from functools import lru_cache
from typing import Literal

from fastapi import Request
from pydantic import Field
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    """Settings loaded from ``AI_*`` environment variables and optional ``.env``."""

    model_config = SettingsConfigDict(
        env_prefix="AI_",
        env_file=".env",
        env_file_encoding="utf-8",
        extra="ignore",
        # `.env.example` lists every key with an empty value; treat "set but
        # empty" as absent so copying the file keeps the defaults.
        env_ignore_empty=True,
    )

    service_token: str = ""
    ollama_url: str = "http://127.0.0.1:11434"
    llm_model: str = Field(default="qwen2.5:3b-instruct-q4_K_M", min_length=1)
    llm_timeout_seconds: float = Field(default=8.0, gt=0, le=120)
    llm_retry: int = Field(default=1, ge=0, le=1)
    ocr_engine: Literal["fake", "paddle"] = "fake"
    ocr_lang: str = "vi"
    # Development/test only: newline-separated lines returned by the fake OCR
    # engine. Empty means "no text recognised". Never logged (NFR-14).
    fake_ocr_text: str = ""
    max_image_mb: int = Field(default=10, ge=1, le=100)
    cors_origins: str = ""
    rate_limit_per_minute: int = Field(default=30, ge=0, le=10_000)
    pipeline_parser_version: str = Field(default="3.0", pattern=r"^\d+\.\d+$")
    log_level: Literal["DEBUG", "INFO", "WARNING", "ERROR"] = "INFO"

    @property
    def cors_origin_list(self) -> list[str]:
        """Configured CORS origins, empty when CORS stays disabled."""
        return [origin.strip() for origin in self.cors_origins.split(",") if origin.strip()]


@lru_cache(maxsize=1)
def get_cached_settings() -> Settings:
    """Process-wide settings for ``uvicorn app.main:app``."""
    return Settings()


def get_settings(request: Request) -> Settings:
    """Settings bound to the running app; tests build apps via the factory."""
    settings: Settings = request.app.state.settings
    return settings
