"""``POST /v1/extract/text`` and ``/v1/extract/image`` — drafts, never writes."""

from __future__ import annotations

from datetime import datetime
from typing import Annotated

from fastapi import APIRouter, Depends, File, Form, Request, UploadFile
from pydantic import ValidationError

from app.config import Settings, get_settings
from app.errors import ApiError
from app.pipelines.image import ImagePipeline
from app.pipelines.text import TextPipeline
from app.schemas import ExtractContext, ExtractResponse, ExtractTextRequest
from app.services.ocr import OcrEngine, get_ocr_engine
from app.services.ollama import OllamaClient

router = APIRouter(tags=["extract"])

SettingsDep = Annotated[Settings, Depends(get_settings)]

ALLOWED_IMAGE_TYPES = frozenset(
    {"image/jpeg", "image/jpg", "image/png", "image/webp"}
)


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


def get_image_ocr_engine(settings: SettingsDep) -> OcrEngine:
    """Configured OCR engine; a missing Paddle install becomes 503 here."""
    return get_ocr_engine(settings)


OcrEngineDep = Annotated[OcrEngine, Depends(get_image_ocr_engine)]


def get_image_pipeline(
    settings: SettingsDep,
    client: OllamaClientDep,
    ocr_engine: OcrEngineDep,
) -> ImagePipeline:
    return ImagePipeline(client=client, settings=settings, ocr_engine=ocr_engine)


ImagePipelineDep = Annotated[ImagePipeline, Depends(get_image_pipeline)]


@router.post("/extract/text", response_model=ExtractResponse)
async def extract_text(
    payload: ExtractTextRequest,
    request: Request,
    pipeline: PipelineDep,
) -> ExtractResponse:
    """Return draft items; the app merges and the user confirms (BR-01)."""
    request_id = getattr(request.state, "request_id", "-")
    return await pipeline.run(payload, request_id=request_id)


@router.post("/extract/image", response_model=ExtractResponse)
async def extract_image(
    request: Request,
    pipeline: ImagePipelineDep,
    file: Annotated[UploadFile, File()],
    now: Annotated[str, Form()],
    timezone: Annotated[str, Form()],
    context: Annotated[str, Form()],
) -> ExtractResponse:
    """OCR a receipt photo and return one draft item (FR-CAP-02/10)."""
    request_id = getattr(request.state, "request_id", "-")
    parsed_now = _parse_now(now)
    parsed_context = _parse_context(context)
    _check_media_type(file.content_type)
    image = await file.read()
    return await pipeline.run(
        image=image,
        now=parsed_now,
        timezone_name=timezone,
        category_ids=parsed_context.category_ids,
        category_names=[
            {"id": category.id, "name": category.name}
            for category in parsed_context.categories
        ],
        recent_merchants=parsed_context.recent_merchants,
        request_id=request_id,
    )


def _parse_now(raw: str) -> datetime:
    try:
        value = datetime.fromisoformat(raw.strip())
    except ValueError as exc:
        raise ApiError("invalid_request", "`now` phải là ISO 8601 có offset.") from exc
    if value.tzinfo is None:
        raise ApiError("invalid_request", "`now` phải kèm offset múi giờ.")
    return value


def _parse_context(raw: str) -> ExtractContext:
    try:
        return ExtractContext.model_validate_json(raw)
    except ValidationError as exc:
        raise ApiError("invalid_request", "`context` không hợp lệ.") from exc


def _check_media_type(content_type: str | None) -> None:
    media_type = (content_type or "").split(";", 1)[0].strip().lower()
    if media_type not in ALLOWED_IMAGE_TYPES:
        raise ApiError("unsupported_media")
