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
    assert "llm_unavailable" in body["warnings"]


def test_classify_single_suggestion_margin_is_zero(llm_client) -> None:
    """Contract §3.4: margin = top1 - top2, 0 when fewer than 2 suggestions."""
    llm_payload = {
        "suggestions": [
            {"category_id": "cat-food", "confidence": 0.9, "reason": "merchant_note"}
        ]
    }
    client, _ = llm_client([json.dumps(llm_payload)])
    response = client.post(ENDPOINT, json=_load("classify_request.json"))
    assert response.status_code == 200
    body = response.json()
    assert len(body["suggestions"]) == 1
    assert body["suggestions"][0]["margin"] == 0.0


def test_classify_filters_and_clamps_llm_output(llm_client) -> None:
    """Unknown ids are dropped, confidence clamps to [0,1], duplicates collapse."""
    llm_payload = {
        "suggestions": [
            {"category_id": "cat-hacked", "confidence": 0.99, "reason": "x"},
            {"category_id": "cat-food", "confidence": 1.5, "reason": "x"},
            {"category_id": "cat-food", "confidence": 0.4, "reason": "x"},
            {"category_id": "cat-transport", "confidence": -3, "reason": "x"},
        ]
    }
    client, _ = llm_client([json.dumps(llm_payload)])
    response = client.post(ENDPOINT, json=_load("classify_request.json"))
    assert response.status_code == 200
    body = response.json()
    ids = [row["category_id"] for row in body["suggestions"]]
    assert "cat-hacked" not in ids
    assert ids.count("cat-food") == 1
    assert set(ids) <= {"cat-food", "cat-transport", "cat-other"}
    by_id = {row["category_id"]: row for row in body["suggestions"]}
    assert by_id["cat-food"]["confidence"] == 1.0
    assert by_id["cat-transport"]["confidence"] == 0.0


def test_classify_warns_on_invalid_model_output(llm_client) -> None:
    """Broken JSON must be distinguishable from a legitimately empty answer."""
    client, _ = llm_client(["this is not json"])
    response = client.post(ENDPOINT, json=_load("classify_request.json"))
    assert response.status_code == 200
    body = response.json()
    assert body["mode"] == "llm"
    assert body["suggestions"] == []
    assert "invalid_model_output" in body["warnings"]
    assert body["diagnostics"]["json_valid_first_try"] is False
