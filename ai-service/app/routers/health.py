"""``GET /v1/health`` — liveness, loaded models and capabilities."""

from __future__ import annotations

import logging
from importlib.util import find_spec
from typing import Annotated, Any

import httpx
from fastapi import APIRouter, Depends

from app.config import Settings, get_settings
from app.pipelines.common import build_pipeline_version, prompt_fingerprint
from app.schemas import Capabilities, HealthResponse, ModelsInfo

logger = logging.getLogger("ai_service.health")

router = APIRouter(tags=["health"])

SettingsDep = Annotated[Settings, Depends(get_settings)]


def _client() -> httpx.AsyncClient:
    """HTTP client for the Ollama probe; tests inject a MockTransport."""
    return httpx.AsyncClient(timeout=httpx.Timeout(1.0, connect=0.5))


async def probe_ollama(settings: SettingsDep) -> bool:
    """Probe ``GET /api/tags`` (1 s) and check the configured model tag.

    Never blocks startup: the endpoint reports ``degraded`` when Ollama is down
    and the app falls back to mode A.
    """
    url = f"{settings.ollama_url.rstrip('/')}/api/tags"
    try:
        async with _client() as client:
            response = await client.get(url)
            response.raise_for_status()
            payload: Any = response.json()
    except (httpx.HTTPError, ValueError) as exc:
        logger.debug("ollama probe failed: %s", type(exc).__name__)
        return False

    models = payload.get("models") if isinstance(payload, dict) else None
    if not isinstance(models, list):
        return False
    names = {item.get("name") for item in models if isinstance(item, dict)}
    return settings.llm_model in names


def _ocr_model(settings: Settings) -> str | None:
    """OCR tag actually usable today.

    ``fake`` works without extra dependencies. Paddle only reports a model tag
    when its optional extra is installed; importing it would load weights and
    block health, so an import-spec probe is enough for a capability flag.
    """
    if settings.ocr_engine == "fake":
        return "fake"
    try:
        installed = find_spec("paddleocr") is not None
    except (ImportError, ValueError):
        installed = False
    return f"paddle:{settings.ocr_lang}" if installed else None


@router.get("/health", response_model=HealthResponse)
async def health(
    settings: SettingsDep,
    ollama_available: Annotated[bool, Depends(probe_ollama)],
) -> HealthResponse:
    ocr_model = _ocr_model(settings)
    image_available = ocr_model is not None
    healthy = ollama_available and image_available
    return HealthResponse(
        status="ok" if healthy else "degraded",
        pipeline_version=build_pipeline_version(
            settings.pipeline_parser_version,
            settings.llm_model,
            prompt_fingerprint(),
        ),
        models=ModelsInfo(
            llm=settings.llm_model if ollama_available else None,
            ocr=ocr_model,
        ),
        capabilities=Capabilities(
            text=True,
            image=image_available,
            voice=False,
        ),
    )
