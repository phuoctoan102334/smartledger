"""Ollama client contract (M4.3): deterministic chat payload and error mapping."""

from __future__ import annotations

import httpx
import pytest

from app.services.ollama import (
    DEFAULT_OPTIONS,
    OllamaClient,
    OllamaResponseError,
    OllamaTimeout,
    OllamaUnavailable,
)

SCHEMA: dict[str, object] = {"type": "object", "properties": {"items": {"type": "array"}}}
MESSAGES = [{"role": "user", "content": "xin chào"}]


async def _call(client: OllamaClient) -> str:
    return await client.chat_json(
        model="test-model",
        messages=MESSAGES,
        schema=SCHEMA,
    )


async def test_chat_json_sends_contract_options(fake_ollama) -> None:
    client, handler = fake_ollama(['{"items": []}'])

    content = await _call(client)

    assert content == '{"items": []}'
    body = handler.requests[0]
    assert body["model"] == "test-model"
    assert body["messages"] == MESSAGES
    assert body["stream"] is False
    assert body["format"] == SCHEMA
    assert body["options"] == DEFAULT_OPTIONS
    assert body["options"]["temperature"] == 0
    assert body["options"]["top_p"] == 0.1
    assert body["options"]["num_predict"] == 512
    assert body["options"]["num_ctx"] == 2048
    assert body["keep_alive"] == "10m"
    assert handler.paths == ["/api/chat"]


def test_client_default_timeouts_match_contract(fake_ollama) -> None:
    client, _ = fake_ollama([])

    assert client.timeout == 8.0
    assert client.connect_timeout == 2.0


async def test_base_url_trailing_slash_is_normalised(fake_ollama) -> None:
    handler = fake_ollama(['{"items": []}'])[1]
    client = OllamaClient(
        "http://ollama.test/",
        model="test-model",
        transport=httpx.MockTransport(handler),
    )

    await _call(client)

    assert handler.paths == ["/api/chat"]


async def test_timeout_raises_ollama_timeout(fake_ollama) -> None:
    client, _ = fake_ollama([httpx.ReadTimeout("slow")])

    with pytest.raises(OllamaTimeout):
        await _call(client)


async def test_connection_error_raises_unavailable(fake_ollama) -> None:
    client, _ = fake_ollama([httpx.ConnectError("offline")])

    with pytest.raises(OllamaUnavailable):
        await _call(client)


async def test_http_error_status_raises_unavailable(fake_ollama) -> None:
    client, _ = fake_ollama([httpx.Response(500, json={"error": "boom"})])

    with pytest.raises(OllamaUnavailable):
        await _call(client)


async def test_missing_message_content_raises_response_error(fake_ollama) -> None:
    client, _ = fake_ollama([httpx.Response(200, json={"message": {"content": ""}})])

    with pytest.raises(OllamaResponseError):
        await _call(client)


async def test_non_json_envelope_raises_response_error(fake_ollama) -> None:
    client, _ = fake_ollama([httpx.Response(200, content=b"not-json")])

    with pytest.raises(OllamaResponseError):
        await _call(client)
