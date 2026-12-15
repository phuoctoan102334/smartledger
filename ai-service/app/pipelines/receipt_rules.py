"""Rule-based receipt extraction over OCR lines (mode A for images).

No LLM is involved: amounts, dates and the merchant come from the recognised
text, so ``/v1/extract/image`` can still answer when Ollama is down. Money stays
an ``int`` in đồng (BR-02) and a receipt without a total is never silently
trusted (``needs_review``).
"""

from __future__ import annotations

import re
import statistics
from dataclasses import dataclass, field
from datetime import date, datetime, timedelta
from zoneinfo import ZoneInfo

from app.pipelines.common import extract_amount_candidates, find_amount_text
from app.services.ocr import OcrLine

#: Words that mark the line holding the final amount, strongest signal first.
TOTAL_KEYWORDS: tuple[str, ...] = (
    "tổng cộng",
    "tổng thanh toán",
    "tổng tiền",
    "tổng",
    "thanh toán",
    "phải trả",
    "cộng tiền",
    "cộng",
    "total",
    # FR-CAP-07: ảnh chuyển khoản ngân hàng (generic, không template theo ngân hàng).
    "số tiền giao dịch",
    "số tiền chuyển",
    "số tiền",
    "so tien",
    "amount",
)

#: Labels that introduce the counterparty on a transfer screenshot (FR-CAP-07).
_TRANSFER_RECIPIENT_LABELS: tuple[str, ...] = (
    "tên người nhận",
    "ten nguoi nhan",
    "người nhận",
    "nguoi nhan",
    "người hưởng",
    "nguoi huong",
    "chủ tài khoản",
    "chu tai khoan",
    "tài khoản nhận",
    "tai khoan nhan",
    "receiver",
    "beneficiary",
    "to:",
)

#: Lines that are invoices headers/addresses, never the merchant name.
_NON_MERCHANT_MARKERS: tuple[str, ...] = (
    *TOTAL_KEYWORDS,
    "hóa đơn",
    "hoá đơn",
    "invoice",
    "receipt",
    "địa chỉ",
    "address",
    "điện thoại",
    "hotline",
    # FR-CAP-07 transfer screens
    "chuyển tiền",
    "chuyen tien",
    "chuyển khoản",
    "chuyen khoan",
    "giao dịch thành công",
    "giao dich thanh cong",
    "transfer successful",
    "transaction successful",
    "biên lai",
    "sao kê",
    "nội dung",
    "noi dung",
    "message",
    "thời gian",
    "thoi gian",
    "mã giao dịch",
    "ma giao dich",
    "transaction id",
)

_DATE_RE = re.compile(
    r"(?<!\d)(\d{1,2})[/.\-](\d{1,2})[/.\-](\d{4}|\d{2})(?!\d)"
)
_PHONE_RE = re.compile(r"(?:\+?84|0)\d{8,10}")
#: A bare "tổng"/"cộng"/"total" marks a total only on a line with money;
#: "Cộng Cà Phê" is a merchant name, not a total line.
_SHORT_TOTAL_WORD_RE = re.compile(r"(?<!\w)(?:tổng|cộng|total)(?!\w)", re.IGNORECASE)

#: BR-04: amounts at or above this need a second look.
LARGE_AMOUNT_THRESHOLD = 50_000_000
_MAX_MERCHANT_CHARS = 60
_MAX_NOTE_CHARS = 500
_MAX_DATE_AGE_DAYS = 365 * 10
_NOON = 12


@dataclass
class ReceiptExtraction:
    """Everything the image pipeline needs from the OCR rules."""

    amount: int
    amount_text: str | None
    amount_confidence: float
    occurred_at: datetime
    date_text: str | None
    date_confidence: float
    merchant: str | None
    merchant_confidence: float
    note: str | None
    flags: list[str] = field(default_factory=list)


def group_lines(lines: list[OcrLine]) -> list[OcrLine]:
    """Sort top-to-bottom and merge physical lines closer than 0.6 × median height.

    The merged line keeps a ``block_id`` so later stages can still tell how many
    visual blocks the receipt had.
    """
    ordered = [line for line in lines if line.text.strip()]
    if not ordered:
        return []
    ordered.sort(key=lambda line: (line.box[1], line.box[0]))
    median_height = statistics.median(
        max(1.0, line.box[3] - line.box[1]) for line in ordered
    )
    threshold = 0.6 * median_height

    blocks: list[list[OcrLine]] = [[ordered[0]]]
    for line in ordered[1:]:
        previous = blocks[-1][-1]
        if line.box[1] - previous.box[3] < threshold:
            blocks[-1].append(line)
        else:
            blocks.append([line])

    grouped: list[OcrLine] = []
    for block_id, block in enumerate(blocks):
        texts = [line.text.strip() for line in block if line.text.strip()]
        if not texts:
            continue
        grouped.append(
            OcrLine(
                text=" ".join(texts),
                box=(
                    min(line.box[0] for line in block),
                    min(line.box[1] for line in block),
                    max(line.box[2] for line in block),
                    max(line.box[3] for line in block),
                ),
                confidence=sum(line.confidence for line in block) / len(block),
                block_id=block_id,
            )
        )
    return grouped


def lines_to_text(lines: list[OcrLine]) -> str:
    """Joined OCR text; newline per visual block."""
    return "\n".join(line.text.strip() for line in lines if line.text.strip())


def _has_total_keyword(text: str) -> bool:
    folded = text.casefold()
    if any(len(keyword) > 4 and keyword in folded for keyword in TOTAL_KEYWORDS):
        return True
    return bool(_SHORT_TOTAL_WORD_RE.search(text)) and bool(
        extract_amount_candidates(text)
    )


def _is_merchant_candidate(text: str) -> bool:
    stripped = text.strip()
    folded = stripped.casefold()
    if not stripped or len(stripped) > _MAX_MERCHANT_CHARS:
        return False
    if any(len(marker) > 4 and marker in folded for marker in _NON_MERCHANT_MARKERS):
        return False
    # Transfer label lines ("Người nhận: ...") are handled separately.
    if any(label in folded for label in _TRANSFER_RECIPIENT_LABELS):
        return False
    if _SHORT_TOTAL_WORD_RE.search(stripped) and extract_amount_candidates(stripped):
        return False
    if _DATE_RE.search(stripped) or _PHONE_RE.search(stripped):
        return False
    if sum(character.isalpha() for character in stripped) < 2:
        return False
    # A bare amount line ("185.000") is not a merchant.
    return len(extract_amount_candidates(stripped)) == 0


def _parse_date(
    lines: list[OcrLine],
    now: datetime,
    timezone: ZoneInfo,
) -> tuple[datetime, str | None, float]:
    """Return ``(occurred_at, date_text, confidence)``.

    A date outside "not more than one day ahead, not older than ten years" is
    treated like no date at all: today at noon, confidence 0.4.
    """
    local_now = now.astimezone(timezone)
    today = local_now.date()
    fallback = datetime(
        today.year, today.month, today.day, _NOON, tzinfo=timezone
    )

    for line in lines:
        match = _DATE_RE.search(line.text)
        if match is None:
            continue
        day, month, raw_year = match.groups()
        year = int(raw_year)
        if len(raw_year) == 2:
            year += 2000
        try:
            parsed = date(year, int(month), int(day))
        except ValueError:
            continue
        if parsed > today + timedelta(days=1):
            continue
        if parsed < today - timedelta(days=_MAX_DATE_AGE_DAYS):
            continue
        occurred_at = datetime(
            parsed.year, parsed.month, parsed.day, _NOON, tzinfo=timezone
        )
        return occurred_at, match.group(0), 0.9

    # A rejected date (future, too old or impossible) is not evidence: the
    # app must not display a snippet it knows is wrong.
    return fallback, None, 0.4


def _amount_from_lines(
    lines: list[OcrLine],
) -> tuple[int, str | None, float, set[str]]:
    """Pick the total: keyword lines first, otherwise the largest number."""
    flags: set[str] = set()
    all_candidates: list[tuple[int, float]] = []
    total_candidates: list[tuple[int, float]] = []

    for line in lines:
        values = extract_amount_candidates(line.text)
        if not values:
            continue
        is_total = _has_total_keyword(line.text)
        for value in values:
            all_candidates.append((value, line.confidence))
            if is_total:
                total_candidates.append((value, line.confidence))

    pool = total_candidates or all_candidates
    if not pool:
        return 0, None, 0.0, {"no_amount", "needs_review"}

    distinct = {value for value, _ in pool}
    chosen, line_confidence = max(pool, key=lambda item: item[0])
    if len(distinct) > 1:
        flags.update({"multiple_amounts", "needs_review"})

    amount_text = line_text_for(chosen, lines)
    confidence = 0.95 if total_candidates and line_confidence >= 0.9 else 0.7
    return chosen, amount_text, confidence, flags


def line_text_for(amount: int, lines: list[OcrLine]) -> str | None:
    """The raw snippet on the line that carries ``amount``."""
    for line in lines:
        snippet = find_amount_text(amount, line.text)
        if snippet is not None:
            return snippet
    return None


def _merchant_confidence(merchant: str) -> float:
    """A plausible business name (two real words) is trustworthy enough."""
    words = [word for word in merchant.split() if any(char.isalpha() for char in word)]
    if len(words) >= 2 and all(len(word) >= 2 for word in words):
        return 0.9
    return 0.6


def _merchant_and_note(
    lines: list[OcrLine],
) -> tuple[str | None, str | None, float]:
    merchant: str | None = None
    used_index: int | None = None

    # FR-CAP-07: transfer screenshot — prefer the value next to a recipient label.
    for index, line in enumerate(lines):
        folded = line.text.casefold()
        if not any(label in folded for label in _TRANSFER_RECIPIENT_LABELS):
            continue
        # Same line after ':' (e.g. "Người nhận: NGUYEN VAN A")
        if ":" in line.text:
            after = line.text.split(":", 1)[1].strip()
            if after and _is_merchant_candidate(after):
                merchant = after[:_MAX_MERCHANT_CHARS]
                used_index = index
                break
        # Next non-empty line is the recipient name.
        for next_index in range(index + 1, min(index + 3, len(lines))):
            candidate = lines[next_index].text.strip()
            if not candidate:
                continue
            if _is_merchant_candidate(candidate):
                merchant = candidate[:_MAX_MERCHANT_CHARS]
                used_index = next_index
                break
        if merchant:
            break

    if merchant is None:
        for index, line in enumerate(lines[:3]):
            if _is_merchant_candidate(line.text):
                merchant = line.text.strip()[:_MAX_MERCHANT_CHARS]
                used_index = index
                break

    remaining = [
        line.text.strip()
        for index, line in enumerate(lines)
        if line.text.strip() and index != used_index
    ]
    joined = " | ".join(remaining)
    note = joined[:_MAX_NOTE_CHARS].strip() or None
    return merchant, note, _merchant_confidence(merchant) if merchant else 0.0


def extract_receipt(
    ocr_text: str,
    lines: list[OcrLine],
    now: datetime,
    timezone: ZoneInfo,
) -> ReceiptExtraction:
    """Turn OCR output into one receipt draft.

    ``ocr_text`` keeps the full recognised text for cross-checking; ``lines``
    is the grouped, ordered view used for keyword/merchant heuristics.
    """
    working = [line for line in lines if line.text.strip()]
    if not working:
        working = [
            OcrLine(text=text.strip(), box=(0.0, 0.0, 0.0, 0.0), confidence=0.5)
            for text in ocr_text.splitlines()
            if text.strip()
        ]

    amount, amount_text, amount_confidence, flags = _amount_from_lines(working)
    if amount <= 0:
        amount, amount_text, amount_confidence = 0, None, 0.0

    occurred_at, date_text, date_confidence = _parse_date(working, now, timezone)
    merchant, note, merchant_confidence = _merchant_and_note(working)

    if amount >= LARGE_AMOUNT_THRESHOLD:
        flags.add("large_amount")

    confidences = [line.confidence for line in working if line.text.strip()]
    if confidences and sum(confidences) / len(confidences) < 0.6:
        flags.add("low_ocr_quality")

    overall = min(amount_confidence, date_confidence, merchant_confidence)
    if overall < 0.9:
        flags.add("needs_review")
    if amount > 0:
        flags.discard("no_amount")

    return ReceiptExtraction(
        amount=amount,
        amount_text=amount_text,
        amount_confidence=amount_confidence,
        occurred_at=occurred_at,
        date_text=date_text,
        date_confidence=date_confidence,
        merchant=merchant,
        merchant_confidence=merchant_confidence,
        note=note,
        flags=sorted(flags),
    )


__all__ = [
    "LARGE_AMOUNT_THRESHOLD",
    "ReceiptExtraction",
    "TOTAL_KEYWORDS",
    "extract_receipt",
    "group_lines",
    "line_text_for",
    "lines_to_text",
]
