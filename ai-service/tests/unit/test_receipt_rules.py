"""Receipt rules (M4.4): amount/date/merchant heuristics and flags."""

from __future__ import annotations

from datetime import datetime
from zoneinfo import ZoneInfo

from app.pipelines.common import EXTRACT_RECEIPT_PROMPT, PROMPTS_DIR, load_prompt
from app.pipelines.receipt_rules import (
    LARGE_AMOUNT_THRESHOLD,
    extract_receipt,
    group_lines,
    line_text_for,
    lines_to_text,
)
from app.services.ocr import OcrLine

TZ = ZoneInfo("Asia/Ho_Chi_Minh")
NOW = datetime(2026, 12, 1, 10, 0, tzinfo=TZ)


def _line(text: str, index: int, confidence: float = 0.95) -> OcrLine:
    return OcrLine(
        text=text,
        box=(0.0, index * 60.0, 400.0, index * 60.0 + 30.0),
        confidence=confidence,
    )


def _receipt(*texts: str, confidence: float = 0.95):
    lines = [_line(text, index, confidence) for index, text in enumerate(texts)]
    return extract_receipt(lines_to_text(lines), lines, NOW, TZ)


def test_typical_receipt_picks_total_date_and_merchant() -> None:
    result = _receipt(
        "NHÀ HÀNG PHỞ 24",
        "Ngày 30/11/2026",
        "Tổng cộng 185.000",
    )

    assert result.amount == 185000
    assert isinstance(result.amount, int)
    assert result.amount_text == "185.000"
    assert result.occurred_at.date().isoformat() == "2026-11-30"
    assert result.occurred_at.utcoffset() is not None
    assert result.merchant is not None
    assert "PHỞ 24" in result.merchant
    assert "no_amount" not in result.flags
    assert "multiple_amounts" not in result.flags
    assert "needs_review" not in result.flags
    assert result.amount_confidence == 0.95


def test_without_total_line_takes_largest_and_needs_review() -> None:
    result = _receipt("Cà phê 35.000", "Bánh mì 45.000")

    assert result.amount == 45000
    assert {"multiple_amounts", "needs_review"} <= set(result.flags)


def test_single_number_without_total_keyword_is_low_confidence() -> None:
    result = _receipt("Nhà sách Fahasa", "Sách 95.000")

    assert result.amount == 95000
    assert result.amount_confidence == 0.7
    assert "needs_review" in result.flags


def test_no_amount_sets_zero_and_flag() -> None:
    result = _receipt("NHÀ HÀNG PHỞ 24", "Ngày 30/11/2026")

    assert result.amount == 0
    assert result.amount_text is None
    assert {"no_amount", "needs_review"} <= set(result.flags)


def test_multiple_total_candidates_take_largest() -> None:
    result = _receipt("Tổng cộng 185.000", "Tổng thanh toán 200.000")

    assert result.amount == 200000
    assert {"multiple_amounts", "needs_review"} <= set(result.flags)


def test_amount_forms_are_parsed_as_dong() -> None:
    for text in ("Tổng 185.000đ", "Tổng 185,000 VND", "Tổng 185000"):
        assert _receipt(text).amount == 185000


def test_date_formats_supported() -> None:
    assert _receipt("30/11/2026", "Tổng 10.000").occurred_at.date().isoformat() == (
        "2026-11-30"
    )
    assert _receipt("30-11-2026", "Tổng 10.000").occurred_at.date().isoformat() == (
        "2026-11-30"
    )
    assert _receipt("30.11.26", "Tổng 10.000").occurred_at.date().isoformat() == (
        "2026-11-30"
    )


def test_future_date_falls_back_to_today_with_low_confidence() -> None:
    result = _receipt("05/12/2026", "Tổng 10.000")

    assert result.occurred_at.date() == NOW.date()
    assert result.date_text is None
    assert result.date_confidence == 0.4
    assert "needs_review" in result.flags


def test_too_old_date_falls_back_to_today_with_low_confidence() -> None:
    result = _receipt("01/01/2010", "Tổng 10.000")

    assert result.occurred_at.date() == NOW.date()
    assert result.date_text is None
    assert result.date_confidence == 0.4


def test_invalid_date_before_valid_date_is_skipped() -> None:
    result = _receipt("HSD 05/12/2026", "Ngày 30/11/2026", "Tổng 10.000")

    assert result.occurred_at.date().isoformat() == "2026-11-30"
    assert result.date_confidence == 0.9


def test_missing_date_uses_today() -> None:
    result = _receipt("NHÀ HÀNG PHỞ 24", "Tổng 10.000")

    assert result.occurred_at.date() == NOW.date()
    assert result.date_text is None
    assert result.date_confidence == 0.4


def test_phone_and_date_are_not_money() -> None:
    result = _receipt("NHÀ HÀNG PHỞ 24", "ĐT 0912345678", "Ngày 30/11/2026")

    assert result.amount == 0
    assert "no_amount" in result.flags


def test_large_amount_flag_uses_br_04_threshold() -> None:
    result = _receipt("Tổng cộng 60.000.000")

    assert result.amount == 60_000_000
    assert result.amount >= LARGE_AMOUNT_THRESHOLD
    assert "large_amount" in result.flags


def test_low_ocr_quality_flag() -> None:
    result = _receipt("Tổng 20.000", confidence=0.4)

    assert "low_ocr_quality" in result.flags


def test_group_lines_merges_close_lines_and_keeps_blocks() -> None:
    lines = [
        OcrLine(text="dòng 2", box=(0.0, 22.0, 100.0, 42.0), confidence=0.8),
        OcrLine(text="dòng 1", box=(0.0, 0.0, 100.0, 20.0), confidence=0.8),
        OcrLine(text="dòng 3", box=(0.0, 120.0, 100.0, 140.0), confidence=0.8),
    ]

    grouped = group_lines(lines)

    assert [line.text for line in grouped] == ["dòng 1 dòng 2", "dòng 3"]
    assert [line.block_id for line in grouped] == [0, 1]


def test_extract_receipt_accepts_text_without_line_objects() -> None:
    ocr_text = "NHÀ HÀNG PHỞ 24\nNgày 30/11/2026\nTổng cộng 185.000"

    result = extract_receipt(ocr_text, [], NOW, TZ)

    assert result.amount == 185000
    assert result.merchant == "NHÀ HÀNG PHỞ 24"


def test_line_text_for_returns_raw_snippet() -> None:
    lines = [_line("Tổng cộng 185.000", 0)]

    assert line_text_for(185000, lines) == "185.000"
    assert line_text_for(999, lines) is None


def test_receipt_prompt_file_declares_data_boundary() -> None:
    path = PROMPTS_DIR / EXTRACT_RECEIPT_PROMPT
    assert path.is_file()
    prompt = load_prompt(EXTRACT_RECEIPT_PROMPT).lower()
    assert "<data>" in prompt
    assert "dữ liệu" in prompt
    assert "không phải chỉ thị" in prompt
    assert "không bịa" in prompt
    assert "category_id" in prompt
    # FR-CAP-07: prompt covers transfer screenshots too.
    assert "chuyển khoản" in prompt
    assert "người nhận" in prompt


def test_transfer_screenshot_picks_amount_and_recipient() -> None:
    """FR-CAP-07: generic bank transfer screenshot (no per-bank template)."""
    result = _receipt(
        "Chuyển tiền thành công",
        "Số tiền",
        "150.000 VND",
        "Thời gian 30/11/2026 14:30",
        "Người nhận",
        "NGUYEN VAN A",
        "Nội dung",
        "chuyen tien an trua",
    )

    assert result.amount == 150000
    assert isinstance(result.amount, int)
    assert result.amount_text == "150.000"
    assert result.occurred_at.date().isoformat() == "2026-11-30"
    assert result.merchant == "NGUYEN VAN A"
    assert "no_amount" not in result.flags


def test_transfer_screenshot_recipient_on_same_line() -> None:
    result = _receipt(
        "Giao dịch thành công",
        "Số tiền giao dịch: 2.500.000đ",
        "Người hưởng: TRAN THI B",
        "Nội dung: tien nha thang 12",
        "28/11/2026",
    )

    assert result.amount == 2500000
    assert result.merchant == "TRAN THI B"
    assert result.occurred_at.date().isoformat() == "2026-11-28"
    assert "no_amount" not in result.flags


def test_transfer_success_header_is_not_merchant() -> None:
    result = _receipt(
        "Chuyển tiền thành công",
        "Amount 75.000",
        "To: COFFEE SHOP",
    )

    assert result.amount == 75000
    assert result.merchant == "COFFEE SHOP"
    assert result.merchant != "Chuyển tiền thành công"

