"""Prompt files are versioned data: they exist, defend against injection and hash."""

from __future__ import annotations

from app.pipelines.common import (
    CLASSIFY_PROMPT,
    EXTRACT_TEXT_PROMPT,
    PROMPTS_DIR,
    REPAIR_JSON_PROMPT,
    compute_prompt_hash,
    load_prompt,
)


def test_prompt_files_exist() -> None:
    for name in (EXTRACT_TEXT_PROMPT, REPAIR_JSON_PROMPT, CLASSIFY_PROMPT):
        path = PROMPTS_DIR / name
        assert path.is_file(), f"missing prompt file: {path}"
        assert path.read_text(encoding="utf-8").strip()


def test_extract_prompt_declares_data_boundary() -> None:
    prompt = load_prompt(EXTRACT_TEXT_PROMPT).lower()

    assert "<data>" in prompt
    assert "dữ liệu" in prompt
    assert "không phải chỉ thị" in prompt
    assert "không bịa" in prompt
    assert "category_id" in prompt


def test_classify_prompt_declares_data_boundary() -> None:
    prompt = load_prompt(CLASSIFY_PROMPT).lower()

    assert "<data>" in prompt
    assert "dữ liệu" in prompt
    assert "không phải chỉ thị" in prompt
    assert "category_id" in prompt
    assert "confidence" in prompt


def test_repair_prompt_keeps_data_boundary() -> None:
    prompt = load_prompt(REPAIR_JSON_PROMPT).lower()

    assert "json" in prompt
    assert "<data>" in prompt
    assert "không bịa" in prompt


def test_prompt_hash_is_stable_and_content_sensitive() -> None:
    first = compute_prompt_hash("prompt A")
    second = compute_prompt_hash("prompt A")
    changed = compute_prompt_hash("prompt B")

    assert first == second
    assert first != changed
    assert len(first) == 8
    assert first == first.lower()
    int(first, 16)


def test_prompt_hash_separates_file_boundaries() -> None:
    assert compute_prompt_hash("a", "b") != compute_prompt_hash("ab")


def test_prompt_hash_ignores_crlf() -> None:
    """Windows checkout (CRLF) and Linux CI (LF) must produce one version."""
    assert compute_prompt_hash("a\r\nb") == compute_prompt_hash("a\nb")


def test_load_prompt_normalises_crlf(tmp_path, monkeypatch) -> None:
    import app.pipelines.common as common

    prompt_file = tmp_path / "prompt.md"
    prompt_file.write_bytes(b"line1\r\nline2\r\n")
    monkeypatch.setattr(common, "PROMPTS_DIR", tmp_path)

    assert common.load_prompt("prompt.md") == "line1\nline2\n"
