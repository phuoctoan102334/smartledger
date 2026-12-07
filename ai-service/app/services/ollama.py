"""Minimal Ollama client for JSON extraction (``POST /api/chat``).

The client is deliberately small: one call, no tools, no streaming and no
memory. It returns the model's raw content string; the pipeline decides
whether that string is valid JSON. Timeouts map to the contract's 504 code and
connection/HTTP failures to 503 ``model_unavailable`` (docs/api/ai-service.md
§2 and §6). No request or response content is ever logged.
"""

from __future__ import annotations

from typing import Any

import httpx

#: Contract §2: LLM read timeout 8 s, connect timeout 2 s.
DEFAULT_TIMEOUT_SECONDS = 8.0
DEFAULT_CONNECT_TIMEOUT_SECONDS = 2.0

#: Deterministic decoding: same input -> same draft.
DEFAULT_OPTIONS: dict[str, int | float] = {
    "temperature": 0,
    "top_p": 0.1,
    "num_predict": 512,
    "num_ctx": 2048,
}


class OllamaError(Exception):
    """Base class for Ollama integration failures."""


class OllamaTimeout(OllamaError):
    """The model did not answer inside the read timeout."""


class OllamaUnavailable(OllamaError):
    """Ollama is down, unreachable or refused the request."""


class OllamaResponseError(OllamaError):
    """Ollama answered with an unexpected envelope (no ``message.content``)."""


class OllamaClient:
    """Calls ``/api/chat`` with a JSON schema and deterministic options."""

    def __init__(
        self,
        base_url: str,
        *,
        model: str,
        timeout: float = DEFAULT_TIMEOUT_SECONDS,
        connect_timeout: float = DEFAULT_CONNECT_TIMEOUT_SECONDS,
        keep_alive: str = "10m",
        transport: httpx.AsyncBaseTransport | None = None,
    ) -> None:
        self.base_url = base_url.rstrip("/")
        self.model = model
        self.timeout = timeout
        self.connect_timeout = connect_timeout
        self.keep_alive = keep_alive
        # Tests inject ``httpx.MockTransport`` here; production leaves it None.
        self._transport = transport

    def _client(self, timeout: float) -> httpx.AsyncClient:
        return httpx.AsyncClient(
            transport=self._transport,
            timeout=httpx.Timeout(timeout, connect=min(self.connect_timeout, timeout)),
        )

    async def chat_json(
        self,
        *,
        model: str | None = None,
        messages: list[dict[str, str]],
        schema: dict[str, Any],
        timeout: float | None = None,
    ) -> str:
        """Return the model content for a schema-constrained chat completion."""
        body: dict[str, Any] = {
            "model": model or self.model,
            "messages": messages,
            "stream": False,
            "format": schema,
            "options": dict(DEFAULT_OPTIONS),
            "keep_alive": self.keep_alive,
        }
        url = f"{self.base_url}/api/chat"
        try:
            async with self._client(timeout if timeout is not None else self.timeout) as client:
                response = await client.post(url, json=body)
        except httpx.TimeoutException as exc:
            raise OllamaTimeout("ollama timed out") from exc
        except httpx.HTTPError as exc:
            raise OllamaUnavailable("ollama is unreachable") from exc

        if response.status_code >= 400:
            raise OllamaUnavailable(f"ollama returned status {response.status_code}")

        try:
            payload: Any = response.json()
        except ValueError as exc:
            raise OllamaResponseError("ollama response is not JSON") from exc

        message = payload.get("message") if isinstance(payload, dict) else None
        content = message.get("content") if isinstance(message, dict) else None
        if not isinstance(content, str) or not content.strip():
            raise OllamaResponseError("ollama response has no message content")
        return content
