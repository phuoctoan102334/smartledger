from __future__ import annotations

import json
import logging
import time
from typing import Any

from app.config import Settings
from app.pipelines.common import (
    CLASSIFY_PROMPT,
    build_pipeline_version,
    compute_prompt_hash,
    escape_prompt_data,
    load_prompt,
)
from app.schemas import (
    CategorySuggestion,
    ClassifyDiagnostics,
    ClassifyPayload,
    ClassifyRequest,
    ClassifyResponse,
)
from app.services.ollama import OllamaClient, OllamaResponseError, OllamaTimeout, OllamaUnavailable

logger = logging.getLogger("ai_service.classify")

CLASSIFY_JSON_SCHEMA: dict[str, Any] = {
    'type': 'object',
    'properties': {
        'suggestions': {
            'type': 'array',
            'items': {
                'type': 'object',
                'properties': {
                    'category_id': {'type': 'string'},
                    'confidence': {'type': 'number', 'minimum': 0, 'maximum': 1},
                    'reason': {'type': 'string'},
                },
                'required': ['category_id', 'confidence'],
            },
        }
    },
    'required': ['suggestions'],
}


def _clamp(value: Any) -> float:
    try:
        number = float(value)
    except (TypeError, ValueError):
        return 0.0
    if number != number:  # NaN
        return 0.0
    return max(0.0, min(1.0, number))


class ClassifyPipeline:
    def __init__(self, *, client: OllamaClient, settings: Settings) -> None:
        self._client = client
        self._settings = settings
        self._prompt = load_prompt(CLASSIFY_PROMPT)
        self.pipeline_version = build_pipeline_version(
            settings.pipeline_parser_version,
            settings.llm_model,
            compute_prompt_hash(self._prompt),
        )

    def _messages(self, request: ClassifyRequest) -> list[dict[str, str]]:
        categories = [
            {'id': c.id, 'name': c.name} for c in request.context.categories
        ]
        payload = {
            'merchant': request.merchant,
            'note': request.note,
            'amount': request.amount,
            'type': request.type,
            'categories': categories,
            'recent_merchants': request.context.recent_merchants,
        }
        user = '<data>' + escape_prompt_data(
            json.dumps(payload, ensure_ascii=False)
        ) + '</data>'
        return [
            {'role': 'system', 'content': self._prompt},
            {'role': 'user', 'content': user},
        ]

    def _normalize(
        self, request: ClassifyRequest, raw: str
    ) -> tuple[list[CategorySuggestion], bool]:
        """Return (suggestions, parsed_ok); parsed_ok=False means broken model output."""
        try:
            data = json.loads(raw)
        except ValueError:
            return [], False
        try:
            payload = ClassifyPayload.model_validate(data)
        except Exception:
            return [], False
        allowed = {c.id for c in request.context.categories}
        seen: set[str] = set()
        items: list[CategorySuggestion] = []
        for row in payload.suggestions:
            if not isinstance(row, dict):
                continue
            cid = row.get('category_id')
            if not isinstance(cid, str) or cid not in allowed or cid in seen:
                continue
            seen.add(cid)
            reason = row.get('reason')
            if not isinstance(reason, str) or not reason.strip():
                reason = 'llm'
            items.append(
                CategorySuggestion(
                    category_id=cid,
                    confidence=_clamp(row.get('confidence')),
                    margin=0.0,
                    reason=reason.strip()[:40],
                )
            )
        items.sort(key=lambda x: x.confidence, reverse=True)
        if len(items) >= 2:
            margin = max(0.0, min(1.0, items[0].confidence - items[1].confidence))
        else:
            # contract §3.4: margin = top1 - top2, 0 when fewer than 2 suggestions
            margin = 0.0
        for item in items:
            item.margin = margin
        return items[:5], True

    async def run(self, request: ClassifyRequest, *, request_id: str = '-') -> ClassifyResponse:
        started = time.perf_counter()
        warnings: list[str] = []
        attempts = 0
        first_valid = False
        suggestions: list[CategorySuggestion] = []
        mode: str = 'degraded'
        try:
            attempts = 1
            content = await self._client.chat_json(
                messages=self._messages(request),
                schema=CLASSIFY_JSON_SCHEMA,
            )
            suggestions, first_valid = self._normalize(request, content)
            mode = 'llm'
            if not first_valid:
                warnings.append('invalid_model_output')
        except (OllamaUnavailable, OllamaTimeout, OllamaResponseError):
            warnings.append('llm_unavailable')
            suggestions = []
            mode = 'degraded'
        latency_ms = int((time.perf_counter() - started) * 1000)
        logger.info(
            "classify request_id=%s mode=%s attempts=%d first_valid=%s "
            "items=%d warnings=%d latency_ms=%d",
            request_id,
            mode,
            attempts,
            first_valid,
            len(suggestions),
            len(warnings),
            latency_ms,
        )
        return ClassifyResponse(
            suggestions=suggestions,
            pipeline_version=self.pipeline_version,
            mode=mode,  # type: ignore[arg-type]
            latency_ms=latency_ms,
            warnings=warnings,
            diagnostics=ClassifyDiagnostics(
                llm_attempts=attempts,
                json_valid_first_try=first_valid,
            ),
        )
