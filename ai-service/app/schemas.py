"""Pydantic models shared by the API contract (health and error first)."""

from __future__ import annotations

from typing import Literal

from pydantic import BaseModel, ConfigDict


class ModelsInfo(BaseModel):
    """LLM/OCR tags actually loaded; ``null`` when unavailable."""

    model_config = ConfigDict(extra="forbid")

    llm: str | None
    ocr: str | None


class Capabilities(BaseModel):
    """Feature flags exposed to the app."""

    model_config = ConfigDict(extra="forbid")

    text: bool = True
    image: bool
    voice: Literal[False] = False


class HealthResponse(BaseModel):
    """``GET /v1/health`` response (docs/api/ai-service.md §3.1)."""

    model_config = ConfigDict(extra="forbid")

    schema_version: Literal[1] = 1
    status: Literal["ok", "degraded"]
    pipeline_version: str
    models: ModelsInfo
    capabilities: Capabilities


class ErrorEnvelope(BaseModel):
    """Single error envelope used by every failure response (§6)."""

    model_config = ConfigDict(extra="forbid")

    code: str
    message: str
    retryable: bool
    request_id: str
