"""OCR engine factory reuse (M4.4 review I4)."""

from __future__ import annotations

from app.config import Settings
from app.services import ocr, ocr_paddle


def _settings(**overrides: object) -> Settings:
    return Settings(_env_file=None, service_token="", **overrides)


def test_engine_is_reused_for_the_same_configuration() -> None:
    ocr._build_ocr_engine.cache_clear()
    try:
        first = ocr.get_ocr_engine(_settings(fake_ocr_text="PHỞ 24"))
        second = ocr.get_ocr_engine(_settings(fake_ocr_text="PHỞ 24"))

        assert first is second
    finally:
        ocr._build_ocr_engine.cache_clear()


def test_engine_is_rebuilt_when_configuration_changes() -> None:
    ocr._build_ocr_engine.cache_clear()
    try:
        first = ocr.get_ocr_engine(_settings(fake_ocr_text="dòng một"))
        second = ocr.get_ocr_engine(_settings(fake_ocr_text="dòng hai"))

        assert first is not second
    finally:
        ocr._build_ocr_engine.cache_clear()


def test_paddle_is_constructed_once_not_per_request(monkeypatch) -> None:
    built: list[str] = []

    class StubPaddle:
        name = "stub"

        def __init__(self, *, lang: str) -> None:
            built.append(lang)

        def recognize(self, jpeg: bytes) -> list:
            return []

    monkeypatch.setattr(ocr_paddle, "PaddleOcrEngine", StubPaddle)
    ocr._build_ocr_engine.cache_clear()
    try:
        settings = _settings(ocr_engine="paddle", ocr_lang="vi")
        ocr.get_ocr_engine(settings)
        ocr.get_ocr_engine(settings)

        assert built == ["vi"]
    finally:
        ocr._build_ocr_engine.cache_clear()
