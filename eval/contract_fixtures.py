#!/usr/bin/env python3
"""Validate the app <-> ai-service contract v1 fixtures (M4.1).

Run:  py -3 eval/contract_fixtures.py

Exit 0 when every fixture exists and matches the minimal contract shape.
Exit 1 when a fixture is missing or violates the contract (wrong money type,
confidence out of range, unknown error code, ...).

The same files under ``docs/api/fixtures/`` are the single source of truth for
the Python contract tests (M4.3/M4.4) and the Dart contract test (M4.6). Do not
copy them into the test trees.

Stdlib only: this script must run before ``ai-service`` is scaffolded (M4.2).
"""

from __future__ import annotations

import json
import re
import sys
from datetime import datetime
from pathlib import Path
from typing import Any

REPO_ROOT = Path(__file__).resolve().parent.parent
FIXTURES_DIR = REPO_ROOT / "docs" / "api" / "fixtures"

REQUIRED_FILES = (
    "health_response.json",
    "extract_text_request.json",
    "extract_text_request_voice.json",
    "extract_text_response.json",
    "extract_image_response.json",
    "error_model_unavailable.json",
    "error_invalid_request.json",
    "error_image_unreadable.json",
    "classify_request.json",
    "classify_response.json",
)

# parser-{major}.{minor}+{model}+prompt-{sha256[:8]}
PIPELINE_VERSION_RE = re.compile(r"^parser-\d+\.\d+\+.+\+prompt-[0-9a-f]{8}$")

# code -> retryable, matching docs/api/ai-service.md and the M4 plan.
ERROR_CODES: dict[str, bool] = {
    "invalid_request": False,
    "unauthorized": False,
    "payload_too_large": False,
    "unsupported_media": False,
    "image_unreadable": False,
    "rate_limited": True,
    "ocr_unavailable": True,
    "model_unavailable": True,
    "invalid_model_output": False,
    "timeout": True,
    "internal": False,
}

INPUT_TYPES = {"text", "voice"}
ITEM_TYPES = {"expense", "income"}
MODES = {"llm", "degraded"}

EXTRACT_REQUEST_KEYS = ("text", "now", "timezone", "input_type", "context", "client")
EXTRACT_RESPONSE_KEYS = (
    "schema_version",
    "items",
    "pipeline_version",
    "mode",
    "latency_ms",
    "warnings",
    "diagnostics",
    "ocr_text",
)
ITEM_KEYS = (
    "type",
    "amount",
    "occurred_at",
    "merchant",
    "note",
    "category_id",
    "confidence",
    "flags",
    "evidence",
)
ERROR_KEYS = ("code", "message", "retryable", "request_id")


def _is_int(value: Any) -> bool:
    """True for ints only; ``bool`` is an int subclass in Python."""
    return isinstance(value, int) and not isinstance(value, bool)


def _is_number(value: Any) -> bool:
    return isinstance(value, (int, float)) and not isinstance(value, bool)


def _is_iso_datetime(value: Any) -> bool:
    if not isinstance(value, str):
        return False
    try:
        datetime.fromisoformat(value)
    except ValueError:
        return False
    return True


def _missing_keys(data: dict[str, Any], keys: tuple[str, ...], where: str) -> list[str]:
    return [f"{where}: missing key '{key}'" for key in keys if key not in data]


def _check_pipeline_version(data: dict[str, Any], where: str) -> list[str]:
    version = data.get("pipeline_version")
    if not isinstance(version, str) or not PIPELINE_VERSION_RE.match(version):
        return [
            f"{where}: pipeline_version must match "
            "'parser-<major>.<minor>+<model>+prompt-<8 hex>'"
        ]
    return []


def check_health(data: dict[str, Any], where: str) -> list[str]:
    errors = _missing_keys(
        data, ("schema_version", "status", "pipeline_version", "models", "capabilities"), where
    )
    if data.get("schema_version") != 1:
        errors.append(f"{where}: schema_version must be 1")
    if data.get("status") not in {"ok", "degraded"}:
        errors.append(f"{where}: status must be 'ok' or 'degraded'")
    errors.extend(_check_pipeline_version(data, where))

    models = data.get("models")
    if not isinstance(models, dict):
        errors.append(f"{where}: models must be an object")
    else:
        for key in ("llm", "ocr"):
            if key not in models:
                errors.append(f"{where}: models.{key} is required")
            elif models[key] is not None and not isinstance(models[key], str):
                errors.append(f"{where}: models.{key} must be a string or null")

    capabilities = data.get("capabilities")
    if not isinstance(capabilities, dict):
        errors.append(f"{where}: capabilities must be an object")
    else:
        for key in ("text", "image", "voice"):
            if not isinstance(capabilities.get(key), bool):
                errors.append(f"{where}: capabilities.{key} must be a boolean")
    return errors


def check_extract_request(
    data: dict[str, Any], where: str, expected_input_type: str
) -> list[str]:
    errors = _missing_keys(data, EXTRACT_REQUEST_KEYS, where)

    text = data.get("text")
    if not isinstance(text, str) or not text.strip():
        errors.append(f"{where}: text must be a non-empty string")

    if not _is_iso_datetime(data.get("now")):
        errors.append(f"{where}: now must be an ISO 8601 datetime with offset")

    timezone = data.get("timezone")
    if not isinstance(timezone, str) or not timezone.strip():
        errors.append(f"{where}: timezone must be a non-empty IANA name")

    input_type = data.get("input_type")
    if input_type not in INPUT_TYPES:
        errors.append(f"{where}: input_type must be one of {sorted(INPUT_TYPES)}")
    elif input_type != expected_input_type:
        errors.append(f"{where}: input_type must be '{expected_input_type}'")

    context = data.get("context")
    if not isinstance(context, dict):
        errors.append(f"{where}: context must be an object")
    else:
        categories = context.get("categories")
        if not isinstance(categories, list) or not categories:
            errors.append(f"{where}: context.categories must be a non-empty list")
        else:
            for index, category in enumerate(categories):
                if not isinstance(category, dict):
                    errors.append(f"{where}: context.categories[{index}] must be an object")
                    continue
                if not isinstance(category.get("id"), str) or not category["id"]:
                    errors.append(f"{where}: context.categories[{index}].id is required")
                if not isinstance(category.get("name"), str) or not category["name"]:
                    errors.append(f"{where}: context.categories[{index}].name is required")
        recent = context.get("recent_merchants", [])
        if not isinstance(recent, list) or not all(isinstance(item, str) for item in recent):
            errors.append(f"{where}: context.recent_merchants must be a list of strings")

    client = data.get("client")
    if not isinstance(client, dict):
        errors.append(f"{where}: client must be an object")
    else:
        for key in ("app_version", "platform", "locale"):
            value = client.get(key)
            if value is not None and not isinstance(value, str):
                errors.append(f"{where}: client.{key} must be a string when present")
    return errors


def _check_item(item: Any, where: str) -> list[str]:
    if not isinstance(item, dict):
        return [f"{where}: item must be an object"]
    errors = _missing_keys(item, ITEM_KEYS, where)

    if item.get("type") not in ITEM_TYPES:
        errors.append(f"{where}: type must be one of {sorted(ITEM_TYPES)}")

    amount = item.get("amount")
    if not _is_int(amount):
        errors.append(f"{where}: amount must be an int (money in VND, never float)")
    elif amount < 0:
        errors.append(f"{where}: amount must be >= 0")

    occurred_at = item.get("occurred_at")
    if occurred_at is not None and not _is_iso_datetime(occurred_at):
        errors.append(f"{where}: occurred_at must be ISO 8601 or null")

    for key in ("merchant", "note", "category_id"):
        value = item.get(key)
        if value is not None and not isinstance(value, str):
            errors.append(f"{where}: {key} must be a string or null")

    confidence = item.get("confidence")
    if not isinstance(confidence, dict) or not confidence:
        errors.append(f"{where}: confidence must be a non-empty object")
    else:
        for key, value in confidence.items():
            if not _is_number(value):
                errors.append(f"{where}: confidence.{key} must be a number")
            elif not 0.0 <= float(value) <= 1.0:
                errors.append(f"{where}: confidence.{key} must be within [0, 1]")

    flags = item.get("flags")
    if not isinstance(flags, list) or not all(isinstance(flag, str) for flag in flags):
        errors.append(f"{where}: flags must be a list of strings")

    evidence = item.get("evidence")
    if not isinstance(evidence, dict):
        errors.append(f"{where}: evidence must be an object")
    else:
        if not isinstance(evidence.get("source"), str) or not evidence["source"]:
            errors.append(f"{where}: evidence.source is required")
        for key in ("amount_text", "date_text"):
            value = evidence.get(key)
            if value is not None and not isinstance(value, str):
                errors.append(f"{where}: evidence.{key} must be a string or null")
    return errors


def check_extract_response(
    data: dict[str, Any], where: str, expect_ocr_text: bool
) -> list[str]:
    errors = _missing_keys(data, EXTRACT_RESPONSE_KEYS, where)

    if data.get("schema_version") != 1:
        errors.append(f"{where}: schema_version must be 1")
    errors.extend(_check_pipeline_version(data, where))

    if data.get("mode") not in MODES:
        errors.append(f"{where}: mode must be one of {sorted(MODES)}")

    latency_ms = data.get("latency_ms")
    if not _is_int(latency_ms) or latency_ms < 0:
        errors.append(f"{where}: latency_ms must be a non-negative int")

    warnings = data.get("warnings")
    if not isinstance(warnings, list) or not all(isinstance(w, str) for w in warnings):
        errors.append(f"{where}: warnings must be a list of strings")

    diagnostics = data.get("diagnostics")
    if not isinstance(diagnostics, dict):
        errors.append(f"{where}: diagnostics must be an object")
    else:
        attempts = diagnostics.get("llm_attempts")
        if not _is_int(attempts) or attempts < 0:
            errors.append(f"{where}: diagnostics.llm_attempts must be a non-negative int")
        if not isinstance(diagnostics.get("json_valid_first_try"), bool):
            errors.append(f"{where}: diagnostics.json_valid_first_try must be a boolean")
        ocr_engine = diagnostics.get("ocr_engine")
        if ocr_engine is not None and not isinstance(ocr_engine, str):
            errors.append(f"{where}: diagnostics.ocr_engine must be a string or null")

    ocr_text = data.get("ocr_text")
    if expect_ocr_text:
        if not isinstance(ocr_text, str) or not ocr_text.strip():
            errors.append(f"{where}: ocr_text must be a non-empty string for image responses")
    elif ocr_text is not None:
        errors.append(f"{where}: ocr_text must be null for text responses")

    items = data.get("items")
    if not isinstance(items, list) or not items:
        errors.append(f"{where}: items must be a non-empty list")
    else:
        for index, item in enumerate(items):
            errors.extend(_check_item(item, f"{where}: items[{index}]"))
    return errors


def check_error(data: dict[str, Any], where: str) -> list[str]:
    errors = _missing_keys(data, ERROR_KEYS, where)

    code = data.get("code")
    if code not in ERROR_CODES:
        errors.append(f"{where}: code must be one of {sorted(ERROR_CODES)}")
    elif data.get("retryable") is not ERROR_CODES[code]:
        errors.append(f"{where}: retryable must be {ERROR_CODES[code]} for code '{code}'")

    message = data.get("message")
    if not isinstance(message, str) or not message.strip():
        errors.append(f"{where}: message must be a non-empty string")
    request_id = data.get("request_id")
    if not isinstance(request_id, str) or not request_id.strip():
        errors.append(f"{where}: request_id must be a non-empty string")
    return errors


def _load_json(path: Path) -> tuple[dict[str, Any] | None, list[str]]:
    try:
        with path.open(encoding="utf-8") as handle:
            data = json.load(handle)
    except json.JSONDecodeError as exc:
        return None, [f"{path.name}: invalid JSON ({exc.msg} at line {exc.lineno})"]
    except OSError as exc:
        return None, [f"{path.name}: cannot read file ({exc.strerror})"]
    if not isinstance(data, dict):
        return None, [f"{path.name}: top-level JSON must be an object"]
    return data, []


def check_classify_request(data: dict[str, Any], where: str) -> list[str]:
    """FR-CAT-04 request: int amount (BR-02), type enum, non-empty category context."""
    errors: list[str] = []
    amount = data.get("amount")
    if amount is not None and (
        isinstance(amount, bool) or not isinstance(amount, int) or amount < 0
    ):
        errors.append(f"{where}: amount must be an int >= 0 or null")
    txn_type = data.get("type")
    if txn_type is not None and txn_type not in {"expense", "income"}:
        errors.append(f"{where}: type must be 'expense', 'income' or null")
    context = data.get("context")
    if not isinstance(context, dict):
        errors.append(f"{where}: context must be an object")
        return errors
    categories = context.get("categories")
    if not isinstance(categories, list) or not categories:
        errors.append(f"{where}: context.categories must be a non-empty array")
        return errors
    for index, category in enumerate(categories):
        if not isinstance(category, dict):
            errors.append(f"{where}: context.categories[{index}] must be an object")
            continue
        for key in ("id", "name"):
            value = category.get(key)
            if not isinstance(value, str) or not value.strip():
                errors.append(
                    f"{where}: context.categories[{index}].{key} must be a non-empty string"
                )
    return errors


def check_classify_response(
    data: dict[str, Any], where: str, allowed_ids: set[str]
) -> list[str]:
    """Contract §3.4: top-k <= 5, clamped ranges, margin rule, sort order, degrade."""
    errors = _missing_keys(
        data,
        (
            "schema_version",
            "suggestions",
            "pipeline_version",
            "mode",
            "latency_ms",
            "warnings",
            "diagnostics",
        ),
        where,
    )
    if data.get("schema_version") != 1:
        errors.append(f"{where}: schema_version must be 1")
    errors.extend(_check_pipeline_version(data, where))

    mode = data.get("mode")
    if mode not in {"llm", "degraded"}:
        errors.append(f"{where}: mode must be 'llm' or 'degraded'")

    latency = data.get("latency_ms")
    if isinstance(latency, bool) or not isinstance(latency, int) or latency < 0:
        errors.append(f"{where}: latency_ms must be an int >= 0")

    warnings = data.get("warnings")
    if not isinstance(warnings, list) or not all(isinstance(w, str) for w in warnings):
        errors.append(f"{where}: warnings must be an array of strings")

    diagnostics = data.get("diagnostics")
    if not isinstance(diagnostics, dict):
        errors.append(f"{where}: diagnostics must be an object")
    else:
        attempts = diagnostics.get("llm_attempts")
        if isinstance(attempts, bool) or not isinstance(attempts, int) or attempts < 0:
            errors.append(f"{where}: diagnostics.llm_attempts must be an int >= 0")
        if not isinstance(diagnostics.get("json_valid_first_try"), bool):
            errors.append(f"{where}: diagnostics.json_valid_first_try must be a boolean")

    suggestions = data.get("suggestions")
    if not isinstance(suggestions, list):
        errors.append(f"{where}: suggestions must be an array")
        return errors
    if len(suggestions) > 5:
        errors.append(f"{where}: suggestions must be top-k <= 5")
    if mode == "degraded" and suggestions:
        errors.append(f"{where}: degraded responses must have empty suggestions")

    confidences: list[float] = []
    previous: float | None = None
    for index, row in enumerate(suggestions):
        if not isinstance(row, dict):
            errors.append(f"{where}: suggestions[{index}] must be an object")
            continue
        category_id = row.get("category_id")
        if not isinstance(category_id, str) or (
            allowed_ids and category_id not in allowed_ids
        ):
            errors.append(
                f"{where}: suggestions[{index}].category_id must belong to context.categories"
            )
        confidence = row.get("confidence")
        if (
            isinstance(confidence, bool)
            or not isinstance(confidence, (int, float))
            or not 0 <= confidence <= 1
        ):
            errors.append(f"{where}: suggestions[{index}].confidence must be in [0,1]")
        else:
            if previous is not None and confidence > previous:
                errors.append(
                    f"{where}: suggestions must be sorted by confidence descending"
                )
            previous = float(confidence)
            confidences.append(float(confidence))
        margin = row.get("margin")
        if isinstance(margin, bool) or not isinstance(margin, (int, float)) or not 0 <= margin <= 1:
            errors.append(f"{where}: suggestions[{index}].margin must be in [0,1]")
        if not isinstance(row.get("reason"), str):
            errors.append(f"{where}: suggestions[{index}].reason must be a string")

    if confidences and suggestions:
        first_margin = suggestions[0].get("margin")
        if isinstance(first_margin, (int, float)) and not isinstance(first_margin, bool):
            if len(confidences) >= 2:
                expected = max(0.0, min(1.0, confidences[0] - confidences[1]))
                if abs(first_margin - expected) > 1e-9:
                    errors.append(
                        f"{where}: margin must equal confidence_top1 - confidence_top2"
                    )
            elif first_margin != 0.0:
                errors.append(
                    f"{where}: margin must be 0 when fewer than 2 suggestions"
                )
    return errors


def validate_fixtures(fixtures_dir: Path = FIXTURES_DIR) -> list[str]:
    errors: list[str] = []
    for name in REQUIRED_FILES:
        if not (fixtures_dir / name).is_file():
            errors.append(f"{name}: missing file")

    def load(name: str) -> dict[str, Any] | None:
        path = fixtures_dir / name
        if not path.is_file():
            return None
        data, load_errors = _load_json(path)
        errors.extend(load_errors)
        return data

    health = load("health_response.json")
    if health is not None:
        errors.extend(check_health(health, "health_response.json"))

    text_request = load("extract_text_request.json")
    if text_request is not None:
        errors.extend(check_extract_request(text_request, "extract_text_request.json", "text"))

    voice_request = load("extract_text_request_voice.json")
    if voice_request is not None:
        errors.extend(
            check_extract_request(voice_request, "extract_text_request_voice.json", "voice")
        )

    text_response = load("extract_text_response.json")
    if text_response is not None:
        errors.extend(
            check_extract_response(text_response, "extract_text_response.json", expect_ocr_text=False)
        )

    image_response = load("extract_image_response.json")
    if image_response is not None:
        errors.extend(
            check_extract_response(
                image_response, "extract_image_response.json", expect_ocr_text=True
            )
        )

    for name in (
        "error_model_unavailable.json",
        "error_invalid_request.json",
        "error_image_unreadable.json",
    ):
        error = load(name)
        if error is not None:
            errors.extend(check_error(error, name))

    classify_request = load("classify_request.json")
    allowed_ids: set[str] = set()
    if classify_request is not None:
        errors.extend(check_classify_request(classify_request, "classify_request.json"))
        context = classify_request.get("context")
        if isinstance(context, dict):
            allowed_ids = {
                category["id"]
                for category in context.get("categories", [])
                if isinstance(category, dict) and isinstance(category.get("id"), str)
            }

    classify_response = load("classify_response.json")
    if classify_response is not None:
        errors.extend(
            check_classify_response(
                classify_response, "classify_response.json", allowed_ids
            )
        )
    return errors


def main() -> int:
    errors = validate_fixtures()
    if errors:
        print("Contract fixtures FAILED:", file=sys.stderr)
        for error in errors:
            print(f"  - {error}", file=sys.stderr)
        return 1
    print(f"OK: {len(REQUIRED_FILES)} contract fixtures valid in {FIXTURES_DIR}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
