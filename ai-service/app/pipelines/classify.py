from __future__ import annotations

import json
import time
from typing import Any

from app.config import Settings
from app.pipelines.common import (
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

CLASSIFY_PROMPT = 'classify.v1.md'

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

    def _normalize(self, request: ClassifyRequest, raw: str) -> list[CategorySuggestion]:
        try:
            data = json.loads(raw)
        except ValueError:
            return []
        try:
            payload = ClassifyPayload.model_validate(data)
        except Exception:
            return []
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
        elif len(items) == 1:
            margin = max(0.0, min(1.0, items[0].confidence))
        else:
            margin = 0.0
        for item in items:
            item.margin = margin
        return items[:5]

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
            suggestions = self._normalize(request, content)
            # valid JSON parse?
            try:
                json.loads(content)
                first_valid = True
            except ValueError:
                first_valid = False
            mode = 'llm'
        except (OllamaUnavailable, OllamaTimeout, OllamaResponseError):
            warnings.append('model_unavailable')
            suggestions = []
            mode = 'degraded'
        latency_ms = int((time.perf_counter() - started) * 1000)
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
