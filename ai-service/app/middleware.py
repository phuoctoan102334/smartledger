"""Request context, rate limiting, auth and privacy-safe access log."""

from __future__ import annotations

import ipaddress
import logging
import secrets
import threading
import time
from collections import deque

from fastapi import Request
from starlette.middleware.base import BaseHTTPMiddleware, RequestResponseEndpoint
from starlette.responses import Response
from starlette.types import ASGIApp

from app.config import Settings
from app.errors import ApiError, error_response, new_request_id

logger = logging.getLogger("ai_service.access")

_WINDOW_SECONDS = 60.0
_MAX_REQUEST_ID_LENGTH = 64
_REQUEST_ID_CHARS = frozenset(
    "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_.:-"
)


def is_loopback(host: str | None) -> bool:
    """True for loopback literals; anything else (or unknown) is remote."""
    if not host:
        return False
    if host == "localhost":
        return True
    try:
        return ipaddress.ip_address(host).is_loopback
    except ValueError:
        return False


class RateLimiter:
    """In-memory sliding-window limiter keyed by client IP.

    The service is a single local process, so an in-memory window is enough.
    ``limit_per_minute <= 0`` disables the limit.
    """

    def __init__(self, limit_per_minute: int) -> None:
        self.limit_per_minute = limit_per_minute
        self._hits: dict[str, deque[float]] = {}
        self._lock = threading.Lock()

    def hit(self, key: str) -> tuple[bool, int]:
        """Record a hit; return ``(allowed, retry_after_seconds)``."""
        if self.limit_per_minute <= 0:
            return True, 0
        now = time.monotonic()
        with self._lock:
            window = self._hits.setdefault(key, deque())
            cutoff = now - _WINDOW_SECONDS
            while window and window[0] <= cutoff:
                window.popleft()
            if len(window) >= self.limit_per_minute:
                retry_after = max(1, int(_WINDOW_SECONDS - (now - window[0])))
                return False, retry_after
            window.append(now)
            return True, 0


def _request_id_from_header(request: Request) -> str | None:
    raw = request.headers.get("x-request-id", "").strip()
    if not raw or len(raw) > _MAX_REQUEST_ID_LENGTH:
        return None
    if any(char not in _REQUEST_ID_CHARS for char in raw):
        return None
    return raw


class RequestContextMiddleware(BaseHTTPMiddleware):
    """Assign a request id, enforce the rate limit and log safely.

    The log line carries only request id, route, status, latency and error
    code. Request bodies, query strings, headers, tokens and extracted text
    never reach the logger (NFR-14).
    """

    def __init__(self, app: ASGIApp, settings: Settings, limiter: RateLimiter) -> None:
        super().__init__(app)
        self.settings = settings
        self.limiter = limiter

    async def dispatch(self, request: Request, call_next: RequestResponseEndpoint) -> Response:
        request_id = _request_id_from_header(request) or new_request_id()
        request.state.request_id = request_id
        request.state.error_code = None
        started = time.perf_counter()
        status_code = 500
        try:
            client_host = request.client.host if request.client else None
            allowed, retry_after = self.limiter.hit(client_host or "unknown")
            if not allowed:
                limited = error_response(request, "rate_limited")
                limited.headers["Retry-After"] = str(retry_after)
                status_code = limited.status_code
                return limited

            # Authenticate before Starlette reads the request body: otherwise a
            # large unauthenticated upload would be buffered before the 401.
            if request.url.path.startswith("/v1"):
                try:
                    check_auth(request)
                except ApiError as exc:
                    denied = error_response(request, exc.code, exc.message)
                    status_code = denied.status_code
                    return denied

            response = await call_next(request)
            status_code = response.status_code
            response.headers["X-Request-Id"] = request_id
            return response
        finally:
            latency_ms = int((time.perf_counter() - started) * 1000)
            logger.info(
                "request_id=%s route=%s status=%s latency_ms=%d error_code=%s",
                request_id,
                request.url.path,
                status_code,
                latency_ms,
                request.state.error_code or "-",
            )


def check_auth(request: Request) -> None:
    """Raise ``ApiError("unauthorized")`` unless the request may call ``/v1``.

    Bearer token is required when configured. With no token the service is
    loopback-only (mode B local); a reverse proxy on loopback must therefore
    set ``AI_SERVICE_TOKEN``.
    """
    settings: Settings = request.app.state.settings
    if settings.service_token:
        scheme, _, token = request.headers.get("authorization", "").partition(" ")
        expected = settings.service_token.encode("utf-8")
        if scheme.lower() != "bearer" or not secrets.compare_digest(
            token.encode("utf-8"), expected
        ):
            raise ApiError("unauthorized")
        return

    client_host = request.client.host if request.client else None
    if not is_loopback(client_host):
        raise ApiError("unauthorized")


def require_auth(request: Request) -> None:
    """Route dependency kept as defense-in-depth behind the middleware check."""
    check_auth(request)
