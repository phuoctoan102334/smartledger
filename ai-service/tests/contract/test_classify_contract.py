"""Contract test for POST /v1/classify (FR-CAT-04)."""

from __future__ import annotations

import json
from pathlib import Path
from typing import Any

import pytest

from app.schemas import ClassifyRequest, ClassifyResponse

FIXTURES = Path(__file__).resolve().parents[3] / "docs" / "api" / "fixtures"
ENDPOINT = "/v1/classify"


def _load(name: str) -> dict[str, Any]:
    return json.loads((FIXTURES / name).read_text(encoding="utf-8"))


def test_classify_request_fixture_parses() -> None:
    req = ClassifyRequest.model_validate(_load("classify_request.json"))
    assert req.merchant == "PHO 24"
    assert req.context.category_ids == frozenset({"cat-food", "cat-transport", "cat-other"})


def test_classify_response_fixture_parses() -> None:
    res = ClassifyResponse.model_validate(_load("classify_response.json"))
    assert res.schema_version == 1
    assert isinstance(res.suggestions[0].confidence, float)
    assert 0 <= res.suggestions[0].confidence <= 1
    assert 0 <= res.suggestions[0].margin <= 1


def test_classify_endpoint_returns_suggestions(llm_client) -> None:
    llm_payload = {
        "suggestions": [
            {"category_id": "cat-food", "confidence": 0.93, "reason": "merchant_note"},
            {"category_id": "cat-other", "confidence": 0.22, "reason": "fallback"},
        ]
    }
    client, _ = llm_client([json.dumps(llm_payload, ensure_ascii=False)])
    response = client.post(ENDPOINT, json=_load("classify_request.json"))
    assert response.status_code == 200
    body = response.json()
    assert body["schema_version"] == 1
    assert body["mode"] == "llm"
    assert body["suggestions"][0]["category_id"] == "cat-food"
    assert body["suggestions"][0]["confidence"] >= body["suggestions"][1]["confidence"]
    assert body["suggestions"][0]["margin"] == pytest.approx(0.71, abs=0.001)
    assert body["diagnostics"]["llm_attempts"] == 1


def test_classify_degrades_when_llm_unavailable(llm_client) -> None:
    import httpx

    client, _ = llm_client([httpx.ConnectError("down")])
    response = client.post(ENDPOINT, json=_load("classify_request.json"))
    assert response.status_code == 200
    body = response.json()
    assert body["mode"] == "degraded"
    assert body["suggestions"] == []
    assert "model_unavailable" in body["warnings"]
