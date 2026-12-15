"""Shared pipeline helpers: prompts, timezones, money/date normalisation.

Money stays an ``int`` in đồng (BR-02). The cross-check here is the service's
guard against a model inventing a number: an amount only counts as verified
when the same value can be found in the user's text in one of the forms users
actually type (``45k``, ``45.000``, ``45,000``, ``45000``). Dates, times,
phone numbers and identifier-like numbers are masked first so a year, phone or
order code can never pass as "verified money".
"""

from __future__ import annotations

import hashlib
import math
import re
from collections.abc import Callable
from datetime import datetime
from decimal import Decimal, InvalidOperation
from pathlib import Path
from re import Match
from zoneinfo import ZoneInfo, ZoneInfoNotFoundError

PROMPTS_DIR = Path(__file__).resolve().parents[2] / "prompts"

EXTRACT_TEXT_PROMPT = "extract_text.v1.md"
REPAIR_JSON_PROMPT = "repair_json.v1.md"
EXTRACT_RECEIPT_PROMPT = "extract_receipt.v1.md"
CLASSIFY_PROMPT = "classify.v1.md"

# ISO datetimes (with optional time/offset) before day-first dates. Lookarounds
# instead of ``\b`` because ``03T12`` has no word boundary after the day.
_DATE_MASK_RE = re.compile(
    r"(?<!\d)\d{4}-\d{2}-\d{2}"
    r"(?:[T ]\d{2}:\d{2}(?::\d{2})?(?:\.\d+)?(?:Z|[+-]\d{2}:?\d{2})?)?"
    r"(?!\d)"
    r"|(?<!\d)(?:0?[1-9]|[12]\d|3[01])[/.-](?:0?[1-9]|1[0-2])[/.-](?:\d{4}|\d{2})(?!\d)"
)
_TIME_MASK_RE = re.compile(r"(?<!\d)\d{1,2}:\d{2}(?::\d{2})?(?!\d)")
#: Vietnamese mobile/landline numbers and +84 forms.
_PHONE_MASK_RE = re.compile(r"(?<![\d+])(?:\+?84|0)\d{8,10}(?!\d)")

#: "mã đơn 123456", "STK 123", "CCCD ..." — identifier numbers, not money.
_ID_CONTEXT_RE = re.compile(
    r"(?:mã(?:\s+(?:đơn|vận đơn|giao dịch|số))?|mã số|stk|tài khoản|cccd|cmnd|otp|mst"
    r"|số đơn|số tài khoản|số thẻ|mã vận đơn)[^\d]{0,12}$",
    re.IGNORECASE,
)

#: ``45k``, ``45kđ``, ``45 nghìn``, ``45 ngàn``, ``5tr``, ``2 tỷ``, ``5 triệu``.
_SUFFIX_AMOUNT_RE = re.compile(
    r"(?<![\w.,])(\d{1,3}(?:[.,]\d{3})+|\d+(?:[.,]\d+)?)\s*"
    r"(nghìn|ngàn|triệu|tỷ|tỉ|tr|k)(?:\s*(?:đ|₫|vnd|vnđ))?(?!\w)",
    re.IGNORECASE,
)
#: ``45.000`` and ``45,000`` (thousands separators, repeated).
_GROUPED_AMOUNT_RE = re.compile(r"(?<![\d.,])(\d{1,3}(?:[.,]\d{3})+)(?![\d.,])")
#: ``45 000`` (space thousands separators), common when typing quickly.
_SPACED_AMOUNT_RE = re.compile(r"(?<![\d.,])(\d{1,3}(?: \d{3})+)(?![\d.,])")
#: ``45000`` and longer bare integers.
_PLAIN_AMOUNT_RE = re.compile(r"(?<![\d.,])(\d{4,})(?![\d.,])")

_SUFFIX_MULTIPLIERS: dict[str, int] = {
    "k": 1_000,
    "nghìn": 1_000,
    "ngàn": 1_000,
    "tr": 1_000_000,
    "triệu": 1_000_000,
    "tỷ": 1_000_000_000,
    "tỉ": 1_000_000_000,
}

#: Plausible calendar years are never money without a currency suffix.
_MIN_YEAR = 1900
_MAX_YEAR = 2100

_DATA_TAG_RE = re.compile(r"</?\s*data\s*>", re.IGNORECASE)


def _normalise_newlines(text: str) -> str:
    return text.replace("\r\n", "\n").replace("\r", "\n")


def load_prompt(name: str) -> str:
    """Read a prompt file by bare name (no paths, no traversal).

    Newlines are normalised so ``pipeline_version`` is identical on Windows
    (CRLF checkout) and Linux CI (LF) — R-09 traceability must not drift.
    """
    if Path(name).name != name:
        raise ValueError("prompt name must be a plain file name")
    return _normalise_newlines((PROMPTS_DIR / name).read_text(encoding="utf-8"))


def compute_prompt_hash(*texts: str) -> str:
    """8 hex chars identifying the exact prompt content (stable, portable)."""
    joined = "\x00".join(_normalise_newlines(text) for text in texts)
    digest = hashlib.sha256(joined.encode("utf-8")).hexdigest()
    return digest[:8]


def prompt_fingerprint() -> str:
    """Hash of every prompt the service uses (health, text and image share it)."""
    return compute_prompt_hash(
        load_prompt(EXTRACT_TEXT_PROMPT),
        load_prompt(REPAIR_JSON_PROMPT),
        load_prompt(EXTRACT_RECEIPT_PROMPT),
    )


def build_pipeline_version(parser_version: str, model: str, prompt_hash: str) -> str:
    """``parser-<major>.<minor>+<model>+prompt-<8 hex>`` (contract §4)."""
    return f"parser-{parser_version}+{model}+prompt-{prompt_hash}"


def escape_prompt_data(value: str) -> str:
    """Neutralise anything that could close the ``<data>`` boundary early."""
    return _DATA_TAG_RE.sub("[data]", value)


def load_timezone(name: str) -> ZoneInfo:
    """Resolve an IANA timezone; invalid names are a request error."""
    try:
        return ZoneInfo(name)
    except (ZoneInfoNotFoundError, ValueError) as exc:
        raise ValueError(f"Unknown timezone: {name}") from exc


def parse_model_datetime(raw: str | None, timezone: ZoneInfo) -> datetime | None:
    """Parse the model's ISO date and convert it to the request timezone."""
    if not raw:
        return None
    value = raw.strip()
    if not value:
        return None
    if value.endswith(("Z", "z")):
        value = f"{value[:-1]}+00:00"
    try:
        parsed = datetime.fromisoformat(value)
    except ValueError:
        return None
    if parsed.tzinfo is None:
        parsed = parsed.replace(tzinfo=timezone)
    return parsed.astimezone(timezone)


def clamp_unit(value: float) -> float:
    """Clamp a confidence to ``[0, 1]``; NaN collapses to 0."""
    if math.isnan(value):
        return 0.0
    return min(1.0, max(0.0, value))


def _as_number(raw: str) -> Decimal | None:
    """Turn ``45``, ``45.5`` or ``45.000`` into an exact decimal."""
    if re.fullmatch(r"\d{1,3}(?:[.,]\d{3})+", raw):
        return Decimal(raw.replace(".", "").replace(",", ""))
    if "." in raw or "," in raw:
        normalized = raw.replace(",", ".")
        if normalized.count(".") > 1:
            return None
        try:
            return Decimal(normalized)
        except InvalidOperation:
            return None
    try:
        return Decimal(raw)
    except InvalidOperation:
        return None


def _suffix_value(match: Match[str]) -> int | None:
    number = _as_number(match.group(1))
    multiplier = _SUFFIX_MULTIPLIERS.get(match.group(2).lower())
    if number is None or multiplier is None:
        return None
    value = number * multiplier
    if value != value.to_integral_value():
        return None
    return int(value)


def _grouped_value(match: Match[str]) -> int | None:
    try:
        return int(match.group(1).replace(".", "").replace(",", ""))
    except ValueError:
        return None


def _spaced_value(match: Match[str]) -> int | None:
    try:
        return int(match.group(1).replace(" ", ""))
    except ValueError:
        return None


def _plain_value(match: Match[str]) -> int | None:
    try:
        value = int(match.group(1))
    except ValueError:
        return None
    # A bare year (or order code) is not money; require a suffix/separator.
    if _MIN_YEAR <= value <= _MAX_YEAR:
        return None
    return value


def _is_identifier_prefix(text: str, start: int) -> bool:
    return _ID_CONTEXT_RE.search(text[max(0, start - 24) : start]) is not None


def _amount_matches(text: str) -> list[tuple[int, int, int]]:
    """Return ``(start, end, value)`` for money-like numbers, in text order."""
    working = list(_mask_dates_times_phones(text))
    found: list[tuple[int, int, int]] = []
    patterns: tuple[tuple[re.Pattern[str], Callable[[Match[str]], int | None]], ...] = (
        (_SUFFIX_AMOUNT_RE, _suffix_value),
        (_GROUPED_AMOUNT_RE, _grouped_value),
        (_SPACED_AMOUNT_RE, _spaced_value),
        (_PLAIN_AMOUNT_RE, _plain_value),
    )
    for pattern, transform in patterns:
        masked = "".join(working)
        for match in pattern.finditer(masked):
            if _is_identifier_prefix(text, match.start()):
                continue
            value = transform(match)
            if value is None or value <= 0:
                continue
            found.append((match.start(), match.end(), value))
            for index in range(match.start(), match.end()):
                working[index] = " "
    return found


def _mask_dates_times_phones(text: str) -> str:
    chars = list(text)
    for pattern in (_DATE_MASK_RE, _TIME_MASK_RE, _PHONE_MASK_RE):
        for match in pattern.finditer(text):
            for index in range(match.start(), match.end()):
                chars[index] = " "
    return "".join(chars)


def extract_amount_candidates(text: str) -> list[int]:
    """Every money value the text plausibly contains (deduplicated)."""
    values: list[int] = []
    seen: set[int] = set()
    for _, _, value in _amount_matches(text):
        if value not in seen:
            seen.add(value)
            values.append(value)
    return values


def find_amount_text(amount: int, text: str) -> str | None:
    """The raw snippet backing ``amount``, or ``None`` when not in the text."""
    for start, end, value in _amount_matches(text):
        if value == amount:
            return text[start:end].strip()
    return None
