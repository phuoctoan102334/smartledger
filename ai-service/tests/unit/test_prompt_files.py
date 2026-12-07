"""Prompt files are versioned data: they exist, defend against injection and hash."""

from __future__ import annotations

from app.pipelines.common import (
    EXTRACT_TEXT_PROMPT,
    PROMPTS_DIR,
    REPAIR_JSON_PROMPT,
    compute_prompt_hash,
    load_prompt,
)


def test_prompt_files_exist() -> None:
    for name in (EXTRACT_TEXT_PROMPT, REPAIR_JSON_PROMPT):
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
