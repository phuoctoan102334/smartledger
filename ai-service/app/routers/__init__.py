"""API routers mounted under ``/v1``."""

from __future__ import annotations

from fastapi import APIRouter

from app.routers.classify import router as classify_router
from app.routers.extract import router as extract_router
from app.routers.health import router as health_router

api_router = APIRouter()
api_router.include_router(health_router)
api_router.include_router(extract_router)
api_router.include_router(classify_router)

__all__ = ["api_router"]
