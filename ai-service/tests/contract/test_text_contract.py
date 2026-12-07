"""Contract tests for ``POST /v1/extract/text`` (M4.3).

The shared files under ``docs/api/fixtures`` are the single source of truth;
they are read here, never copied into the test tree.
"""

from __future__ import annotations

import json
import re
from pathlib import Path
from typing import Any

from fastapi.testclient import TestClient

from app.errors import ERROR_DEFINITIONS
from app.schemas import ErrorEnvelope, ExtractResponse, ExtractTextRequest

FIXTURES = Path(__file__).resolve().parents[3] / "docs" / "api" / "fixtures"
PIPELINE_VERSION_RE = re.compile(r"^parser-\d+\.\d+\+.+\+prompt-[0-9a-f]{8}$")
ENDPOINT = "/v1/extract/text"


def _load(name: str) -> dict[str, Any]:
    return json.loads((FIXTURES / name).read_text(encoding="utf-8"))


def test_text_request_fixture_parses() -> None:
    request = ExtractTextRequest.model_validate(_load("extract_text_request.json"))

    assert request.input_type == "text"
    assert request.timezone == "Asia/Ho_Chi_Minh"
    assert request.context.category_ids == frozenset({"c1", "c2"})


def test_voice_request_fixture_parses() -> None:
    request = ExtractTextRequest.model_validate(_load("extract_text_request_voice.json"))

    assert request.input_type == "voice"
    assert request.text


def test_text_response_fixture_parses() -> None:
    response = ExtractResponse.model_validate(_load("extract_text_response.json"))

    item = response.items[0]
    assert response.schema_version == 1
    assert isinstance(item.amount, int)
    assert item.amount == 45000
    assert 0 <= item.confidence.amount <= 1
    assert 0 <= item.confidence.date <= 1
    assert response.ocr_text is None
    assert PIPELINE_VERSION_RE.match(response.pipeline_version)


def test_endpoint_matches_fixture_contract(
    llm_client,
    valid_llm_payload: dict[str, Any],
) -> None:
    fixture_response = _load("extract_text_response.json")
    client, _ = llm_client([json.dumps(valid_llm_payload, ensure_ascii=False)])

    response = client.post(ENDPOINT, json=_load("extract_text_request.json"))

    assert response.status_code == 200
    body = response.json()
    assert set(body) == set(fixture_response)
    assert body["schema_version"] == fixture_response["schema_version"] == 1
    assert set(body["items"][0]) == set(fixture_response["items"][0])
    assert isinstance(body["items"][0]["amount"], int)
    assert body["items"][0]["amount"] == 45000
    assert body["diagnostics"]["llm_attempts"] == 1
    assert body["diagnostics"]["json_valid_first_try"] is True
    assert body["ocr_text"] is None
    assert PIPELINE_VERSION_RE.match(body["pipeline_version"])


def test_error_fixtures_parse_and_match_error_table() -> None:
    for name in (
        "error_model_unavailable.json",
        "error_invalid_request.json",
        "error_image_unreadable.json",
    ):
        envelope = ErrorEnvelope.model_validate(_load(name))
        _, retryable, _ = ERROR_DEFINITIONS[envelope.code]
        assert envelope.retryable is retryable
        assert envelope.request_id


def test_missing_fields_return_invalid_request_envelope(client: TestClient) -> None:
    response = client.post(ENDPOINT, json={"text": "ăn phở 45k"})

    assert response.status_code == 400
    body = response.json()
    assert body["code"] == "invalid_request"
    assert body["retryable"] is False
    assert body["request_id"]


def test_health_and_extract_share_pipeline_version(
    client: TestClient,
    llm_client,
    extract_text_request: dict[str, Any],
    valid_llm_payload: dict[str, Any],
) -> None:
    """R-09: one process must advertise one prompt identity."""
    health_version = client.get("/v1/health").json()["pipeline_version"]
    extract_client, _ = llm_client([json.dumps(valid_llm_payload, ensure_ascii=False)])

    body = extract_client.post(ENDPOINT, json=extract_text_request).json()

    assert body["pipeline_version"] == health_version
