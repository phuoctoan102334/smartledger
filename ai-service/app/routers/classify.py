"""``POST /v1/classify`` - category suggestion, never writes (BR-01/BR-08/FR-CAT-04)."""

from __future__ import annotations

from typing import Annotated

from fastapi import APIRouter, Depends, Request

from app.config import Settings, get_settings
from app.pipelines.classify import ClassifyPipeline
from app.routers.extract import get_ollama_client
from app.schemas import ClassifyRequest, ClassifyResponse
from app.services.ollama import OllamaClient

router = APIRouter(tags=["classify"])

SettingsDep = Annotated[Settings, Depends(get_settings)]
OllamaClientDep = Annotated[OllamaClient, Depends(get_ollama_client)]


def get_classify_pipeline(settings: SettingsDep, client: OllamaClientDep) -> ClassifyPipeline:
    return ClassifyPipeline(client=client, settings=settings)


PipelineDep = Annotated[ClassifyPipeline, Depends(get_classify_pipeline)]


@router.post("/classify", response_model=ClassifyResponse)
async def classify(
    payload: ClassifyRequest,
    request: Request,
    pipeline: PipelineDep,
) -> ClassifyResponse:
    request_id = getattr(request.state, "request_id", "-")
    return await pipeline.run(payload, request_id=request_id)
