"""``POST /v1/extract/text`` — text/voice transcript to draft items."""

from __future__ import annotations

from typing import Annotated

from fastapi import APIRouter, Depends, Request

from app.config import Settings, get_settings
from app.pipelines.text import TextPipeline
from app.schemas import ExtractResponse, ExtractTextRequest
from app.services.ollama import OllamaClient

router = APIRouter(tags=["extract"])

SettingsDep = Annotated[Settings, Depends(get_settings)]


def get_ollama_client(settings: SettingsDep) -> OllamaClient:
    """Build the Ollama client from settings; tests override this dependency."""
    return OllamaClient(
        settings.ollama_url,
        model=settings.llm_model,
        timeout=settings.llm_timeout_seconds,
    )


OllamaClientDep = Annotated[OllamaClient, Depends(get_ollama_client)]


def get_text_pipeline(settings: SettingsDep, client: OllamaClientDep) -> TextPipeline:
    return TextPipeline(client=client, settings=settings)


PipelineDep = Annotated[TextPipeline, Depends(get_text_pipeline)]


@router.post("/extract/text", response_model=ExtractResponse)
async def extract_text(
    payload: ExtractTextRequest,
    request: Request,
    pipeline: PipelineDep,
) -> ExtractResponse:
    """Return draft items; the app merges and the user confirms (BR-01)."""
    request_id = getattr(request.state, "request_id", "-")
    return await pipeline.run(payload, request_id=request_id)
