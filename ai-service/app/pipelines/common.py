"""Shared pipeline helpers: prompts, timezones, money/date normalisation.

Money stays an ``int`` in đồng (BR-02). The cross-check here is the service's
guard against a model inventing a number: an amount only counts as verified
when the same value can be found in the user's text in one of the forms users
actually type (``45k``, ``45.000``, ``45,000``, ``45000``).
"""

from __future__ import annotations

import hashlib
import math
import re
from collections.abc import Callable
from datetime import datetime
from pathlib import Path
from re import Match
from zoneinfo import ZoneInfo, ZoneInfoNotFoundError

PROMPTS_DIR = Path(__file__).resolve().parents[2] / "prompts"

EXTRACT_TEXT_PROMPT = "extract_text.v1.md"
REPAIR_JSON_PROMPT = "repair_json.v1.md"

_DATE_MASK_RE = re.compile(
    r"\b(?:0?[1-9]|[12]\d|3[01])[/.-](?:0?[1-9]|1[0-2])[/.-](?:\d{4}|\d{2})\b"
    r"|\b\d{4}-\d{2}-\d{2}\b"
)
_TIME_MASK_RE = re.compile(r"\b\d{1,2}:\d{2}(?::\d{2})?\b")

#: ``45k``, ``45 nghìn``, ``45 ngàn``, ``5tr``, ``5 triệu``.
_SUFFIX_AMOUNT_RE = re.compile(
    r"(?<![\w.,])(\d+(?:[.,]\d+)?)\s*(nghìn|ngàn|triệu|tr|k)\b",
    re.IGNORECASE,
)
#: ``45.000`` and ``45,000`` (thousands separators, repeated).
_GROUPED_AMOUNT_RE = re.compile(r"(?<![\d.,])(\d{1,3}(?:[.,]\d{3})+)(?![\d.,])")
#: ``45000`` and longer bare integers.
_PLAIN_AMOUNT_RE = re.compile(r"(?<![\d.,])(\d{4,})(?![\d.,])")

_SUFFIX_MULTIPLIERS: dict[str, int] = {
    "k": 1_000,
    "nghìn": 1_000,
    "ngàn": 1_000,
    "tr": 1_000_000,
    "triệu": 1_000_000,
}


def load_prompt(name: str) -> str:
    """Read a prompt file by bare name (no paths, no traversal)."""
    if Path(name).name != name:
        raise ValueError("prompt name must be a plain file name")
    return (PROMPTS_DIR / name).read_text(encoding="utf-8")


def compute_prompt_hash(*texts: str) -> str:
    """8 hex chars identifying the exact prompt content (stable, portable)."""
    digest = hashlib.sha256("\x00".join(texts).encode("utf-8")).hexdigest()
    return digest[:8]


def prompt_fingerprint() -> str:
    """Hash of every prompt the text pipeline uses."""
    return compute_prompt_hash(
        load_prompt(EXTRACT_TEXT_PROMPT),
        load_prompt(REPAIR_JSON_PROMPT),
    )


def build_pipeline_version(parser_version: str, model: str, prompt_hash: str) -> str:
    """``parser-<major>.<minor>+<model>+prompt-<8 hex>`` (contract §4)."""
    return f"parser-{parser_version}+{model}+prompt-{prompt_hash}"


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


def _as_number(raw: str) -> float | None:
    """Turn ``45``, ``45.5`` or ``45.000`` into a float for suffix matching."""
    if re.fullmatch(r"\d{1,3}(?:[.,]\d{3})+", raw):
        return float(raw.replace(".", "").replace(",", ""))
    if "." in raw or "," in raw:
        normalized = raw.replace(",", ".")
        if normalized.count(".") > 1:
            return None
        try:
            return float(normalized)
        except ValueError:
            return None
    try:
        return float(raw)
    except ValueError:
        return None


def _suffix_value(match: Match[str]) -> int | None:
    number = _as_number(match.group(1))
    multiplier = _SUFFIX_MULTIPLIERS.get(match.group(2).lower())
    if number is None or multiplier is None:
        return None
    return int(round(number * multiplier))


def _grouped_value(match: Match[str]) -> int | None:
    try:
        return int(match.group(1).replace(".", "").replace(",", ""))
    except ValueError:
        return None


def _plain_value(match: Match[str]) -> int | None:
    try:
        return int(match.group(1))
    except ValueError:
        return None


def _amount_matches(text: str) -> list[tuple[int, int, int]]:
    """Return ``(start, end, value)`` for money-like numbers, in text order."""
    working = list(_mask_dates_and_times(text))
    found: list[tuple[int, int, int]] = []
    patterns: tuple[tuple[re.Pattern[str], Callable[[Match[str]], int | None]], ...] = (
        (_SUFFIX_AMOUNT_RE, _suffix_value),
        (_GROUPED_AMOUNT_RE, _grouped_value),
        (_PLAIN_AMOUNT_RE, _plain_value),
    )
    for pattern, transform in patterns:
        masked = "".join(working)
        for match in pattern.finditer(masked):
            value = transform(match)
            if value is None or value <= 0:
                continue
            found.append((match.start(), match.end(), value))
            for index in range(match.start(), match.end()):
                working[index] = " "
    return found


def _mask_dates_and_times(text: str) -> str:
    chars = list(text)
    for pattern in (_DATE_MASK_RE, _TIME_MASK_RE):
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
