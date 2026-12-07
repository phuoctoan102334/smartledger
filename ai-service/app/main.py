"""FastAPI application factory.

Docs/OpenAPI routes are disabled: they are outside the app contract and would
be reachable without the bearer token. The service is stateless and has no DB.
"""

from __future__ import annotations

import logging

from fastapi import Depends, FastAPI, Request
from fastapi.exceptions import RequestValidationError
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse
from starlette.exceptions import HTTPException as StarletteHTTPException

from app import __version__
from app.config import Settings, get_cached_settings
from app.errors import HTTP_STATUS_TO_CODE, ApiError, error_response
from app.middleware import RateLimiter, RequestContextMiddleware, require_auth
from app.routers import api_router

logger = logging.getLogger("ai_service")


def configure_logging(settings: Settings) -> None:
    """Set the service log level without installing handlers (uvicorn owns them)."""
    logging.getLogger("ai_service").setLevel(settings.log_level.upper())


def register_exception_handlers(app: FastAPI) -> None:
    """Every failure leaves through the same ``{code, message, retryable, request_id}``."""

    @app.exception_handler(ApiError)
    async def _api_error_handler(request: Request, exc: ApiError) -> JSONResponse:
        return error_response(request, exc.code, exc.message)

    @app.exception_handler(RequestValidationError)
    async def _validation_error_handler(
        request: Request, exc: RequestValidationError
    ) -> JSONResponse:
        # The payload may contain user text; never echo or log it.
        return error_response(request, "invalid_request")

    @app.exception_handler(StarletteHTTPException)
    async def _http_error_handler(
        request: Request, exc: StarletteHTTPException
    ) -> JSONResponse:
        code = HTTP_STATUS_TO_CODE.get(exc.status_code)
        if code is None:
            response = error_response(request, "invalid_request", "Yêu cầu không hợp lệ.")
            response.status_code = exc.status_code
            return response
        detail = exc.detail if isinstance(exc.detail, str) and exc.detail else None
        return error_response(request, code, detail)

    @app.exception_handler(Exception)
    async def _unhandled_error_handler(request: Request, exc: Exception) -> JSONResponse:
        # Log the exception type only; the message may carry user content.
        logger.error(
            "unhandled_error request_id=%s route=%s type=%s",
            getattr(request.state, "request_id", "-"),
            request.url.path,
            type(exc).__name__,
        )
        return error_response(request, "internal")


def create_app(settings: Settings | None = None) -> FastAPI:
    """Build the ASGI app. Tests pass explicit settings; uvicorn uses env."""
    resolved = settings or get_cached_settings()
    configure_logging(resolved)

    app = FastAPI(
        title="SmartLedger AI Service",
        version=__version__,
        docs_url=None,
        redoc_url=None,
        openapi_url=None,
    )
    app.state.settings = resolved
    app.state.rate_limiter = RateLimiter(resolved.rate_limit_per_minute)

    app.add_middleware(
        RequestContextMiddleware,
        settings=resolved,
        limiter=app.state.rate_limiter,
    )

    origins = resolved.cors_origin_list
    if origins:
        app.add_middleware(
            CORSMiddleware,
            allow_origins=origins,
            allow_methods=["GET", "POST"],
            allow_headers=["Authorization", "Content-Type", "X-Request-Id"],
            allow_credentials=False,
        )

    register_exception_handlers(app)
    app.include_router(api_router, prefix="/v1", dependencies=[Depends(require_auth)])
    return app


app = create_app()
