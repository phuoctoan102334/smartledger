"""Pydantic models shared by the API contract.

Health and error models arrived in M4.2; the extract request/response models
and the LLM payload follow ``docs/api/ai-service.md`` §3.2 and §4.
"""

from __future__ import annotations

import re
from typing import Any, Literal

from pydantic import AwareDatetime, BaseModel, ConfigDict, Field, field_validator

#: Upper bound for a draft amount (10^13 đồng) — keeps Dart's 64-bit JSON safe.
MAX_AMOUNT = 10_000_000_000_000

#: Flags the contract allows on an item (``docs/api/ai-service.md`` §4.2).
#: Unknown flags are dropped before responding so a model cannot smuggle new
#: vocabulary into the contract.
ALLOWED_FLAGS: frozenset[str] = frozenset(
    {
        "needs_review",
        "duplicate_suspect",
        "large_amount",
        "no_amount",
        "multiple_amounts",
        "low_ocr_quality",
        "amount_not_in_ocr",
        "amount_unverified",
        "ai_amount_conflict",
        "ai_structure_mismatch",
        "ai_fallback",
        "llm_unavailable",
    }
)


class ModelsInfo(BaseModel):
    """LLM/OCR tags actually loaded; ``null`` when unavailable."""

    model_config = ConfigDict(extra="forbid")

    llm: str | None
    ocr: str | None


class Capabilities(BaseModel):
    """Feature flags exposed to the app."""

    model_config = ConfigDict(extra="forbid")

    text: bool = True
    image: bool
    voice: Literal[False] = False


class HealthResponse(BaseModel):
    """``GET /v1/health`` response (docs/api/ai-service.md §3.1)."""

    model_config = ConfigDict(extra="forbid")

    schema_version: Literal[1] = 1
    status: Literal["ok", "degraded"]
    pipeline_version: str
    models: ModelsInfo
    capabilities: Capabilities


class ErrorEnvelope(BaseModel):
    """Single error envelope used by every failure response (§6)."""

    model_config = ConfigDict(extra="forbid")

    code: str
    message: str
    retryable: bool
    request_id: str


class CategoryRef(BaseModel):
    """One category the app knows about; the model may only pick from here."""

    model_config = ConfigDict(extra="ignore")

    id: str = Field(min_length=1)
    name: str = Field(min_length=1)


class ExtractContext(BaseModel):
    """User context sent with every extraction request."""

    model_config = ConfigDict(extra="ignore")

    categories: list[CategoryRef] = Field(min_length=1)
    recent_merchants: list[str] = Field(default_factory=list)

    @property
    def category_ids(self) -> frozenset[str]:
        """Ids allowed in ``category_id``; anything else is dropped."""
        return frozenset(category.id for category in self.categories)


class ClientInfo(BaseModel):
    """Client metadata; informational only and never used to decide results."""

    model_config = ConfigDict(extra="ignore")

    app_version: str | None = None
    platform: str | None = None
    locale: str | None = None


class ExtractTextRequest(BaseModel):
    """``POST /v1/extract/text`` body (``extract_text_request.json``)."""

    model_config = ConfigDict(extra="forbid")

    text: str = Field(min_length=1)
    now: AwareDatetime
    timezone: str = Field(min_length=1)
    input_type: Literal["text", "voice"]
    context: ExtractContext
    client: ClientInfo = Field(default_factory=ClientInfo)

    @field_validator("text")
    @classmethod
    def _strip_text(cls, value: str) -> str:
        stripped = value.strip()
        if not stripped:
            raise ValueError("text must not be blank")
        return stripped


class Confidence(BaseModel):
    """Per-field confidence; always within ``[0, 1]`` (§4.1)."""

    model_config = ConfigDict(extra="ignore")

    amount: float = Field(default=0.5, ge=0.0, le=1.0)
    date: float = Field(default=0.5, ge=0.0, le=1.0)
    type: float = Field(default=0.5, ge=0.0, le=1.0)
    category: float = Field(default=0.5, ge=0.0, le=1.0)


class Evidence(BaseModel):
    """Raw snippets the app can cross-check against the original text."""

    model_config = ConfigDict(extra="ignore")

    amount_text: str | None = None
    date_text: str | None = None
    source: Literal["llm", "ocr", "ocr+llm", "rule"] = "llm"


class ExtractItem(BaseModel):
    """One proposed transaction; always a draft, never a DB write (BR-01)."""

    model_config = ConfigDict(extra="forbid")

    type: Literal["expense", "income"]
    amount: int = Field(ge=0, le=MAX_AMOUNT)
    occurred_at: AwareDatetime | None = None
    merchant: str | None = None
    note: str | None = None
    category_id: str | None = None
    confidence: Confidence
    flags: list[str] = Field(default_factory=list)
    evidence: Evidence = Field(default_factory=Evidence)


class Diagnostics(BaseModel):
    """Technical counters; must never carry user content (NFR-14)."""

    model_config = ConfigDict(extra="forbid")

    llm_attempts: int = Field(ge=0)
    json_valid_first_try: bool
    ocr_engine: str | None = None


class ExtractResponse(BaseModel):
    """Shared response for text and image extraction (§4)."""

    model_config = ConfigDict(extra="forbid")

    schema_version: Literal[1] = 1
    items: list[ExtractItem] = Field(min_length=1)
    pipeline_version: str
    mode: Literal["llm", "degraded"]
    latency_ms: int = Field(ge=0)
    warnings: list[str] = Field(default_factory=list)
    diagnostics: Diagnostics
    ocr_text: str | None = None


class PayloadItem(BaseModel):
    """One item exactly as the LLM returns it (lenient on purpose).

    The pipeline normalises money/date/category/flags afterwards. Extra keys
    and unknown flags are ignored rather than trusted; the repair prompt only
    gets a second chance for structurally invalid payloads.
    """

    model_config = ConfigDict(extra="ignore")

    type: Literal["expense", "income"] = "expense"
    amount: int | None = None
    occurred_at: str | None = None
    merchant: str | None = None
    note: str | None = None
    category_id: str | None = None
    confidence: dict[str, float] = Field(default_factory=dict)
    flags: list[str] = Field(default_factory=list)
    evidence: Evidence = Field(default_factory=Evidence)

    @field_validator("amount", mode="before")
    @classmethod
    def _coerce_amount(cls, value: Any) -> Any:
        """Accept ``45000``, ``"45000"`` and ``"45.000"``; reject fractions."""
        if value is None:
            return None
        if isinstance(value, bool):
            raise ValueError("amount must be a whole number")
        if isinstance(value, int):
            return value
        if isinstance(value, float):
            if not value.is_integer():
                raise ValueError("amount must be a whole number")
            return int(value)
        if isinstance(value, str):
            cleaned = value.strip().replace(" ", "")
            if re.fullmatch(r"\d{1,3}(?:[.,]\d{3})+", cleaned):
                return int(cleaned.replace(".", "").replace(",", ""))
            if cleaned.isdigit():
                return int(cleaned)
        raise ValueError("amount must be a whole number")


class ExtractionPayload(BaseModel):
    """The JSON object the LLM is asked to produce."""

    model_config = ConfigDict(extra="ignore")

    items: list[PayloadItem] = Field(min_length=1)

class ClassifyRequest(BaseModel):
    """``POST /v1/classify`` body (FR-CAT-04, Mode B)."""

    model_config = ConfigDict(extra="forbid")

    merchant: str | None = None
    note: str | None = None
    amount: int | None = Field(default=None, ge=0, le=MAX_AMOUNT)
    type: Literal["expense", "income"] | None = None
    context: ExtractContext
    client: ClientInfo = Field(default_factory=ClientInfo)


class CategorySuggestion(BaseModel):
    """One suggested category."""

    model_config = ConfigDict(extra="forbid")

    category_id: str
    confidence: float = Field(ge=0.0, le=1.0)
    margin: float = Field(ge=0.0, le=1.0)
    reason: str = "llm"


class ClassifyDiagnostics(BaseModel):
    model_config = ConfigDict(extra="forbid")

    llm_attempts: int = Field(ge=0)
    json_valid_first_try: bool


class ClassifyResponse(BaseModel):
    """``POST /v1/classify`` response."""

    model_config = ConfigDict(extra="forbid")

    schema_version: Literal[1] = 1
    suggestions: list[CategorySuggestion] = Field(default_factory=list)
    pipeline_version: str
    mode: Literal["llm", "degraded"]
    latency_ms: int = Field(ge=0)
    warnings: list[str] = Field(default_factory=list)
    diagnostics: ClassifyDiagnostics


class ClassifyPayload(BaseModel):
    """Lenient LLM payload for classification."""

    model_config = ConfigDict(extra="ignore")

    suggestions: list[dict[str, Any]] = Field(default_factory=list)
