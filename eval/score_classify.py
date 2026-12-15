"""Score POST /v1/classify against eval/classify/dev.jsonl (§7.7 category_top1).

Stdlib only — no pip install. Requires a running ai-service with Ollama up.

Metrics (§7.7):
  category_top1     - share of cases whose top-1 suggestion is the expected category
  coverage          - share of cases with at least one suggestion
  json_valid_rate   - share of responses with diagnostics.json_valid_first_try
  mean_conf_correct / mean_conf_wrong - confidence calibration hints

Exit codes: 0 pass · 2 category_top1 below gate · 3 transport/HTTP/protocol error.

Usage:
  py -3 eval/score_classify.py [--url http://127.0.0.1:8000] [--min-top1 0.80]
"""

from __future__ import annotations

import argparse
import json
import sys
import urllib.error
import urllib.request
from pathlib import Path
from typing import Any

REPO_ROOT = Path(__file__).resolve().parent.parent
DEFAULT_DATASET = REPO_ROOT / "eval" / "classify" / "dev.jsonl"
DEFAULT_URL = "http://127.0.0.1:8000"
DEFAULT_MIN_TOP1 = 0.80

# Same 11 defaults as app/lib/core/default_categories.dart (FR-CAT-01) — ids are
# fixed UUIDv7 seeds, so a mismatch here would silently score against wrong ids.
CATEGORIES: list[dict[str, str]] = [
    {"id": "018f0000-0000-7000-8000-000000000001", "name": "Ăn uống"},
    {"id": "018f0000-0000-7000-8000-000000000002", "name": "Đi lại"},
    {"id": "018f0000-0000-7000-8000-000000000003", "name": "Mua sắm"},
    {"id": "018f0000-0000-7000-8000-000000000004", "name": "Nhà ở"},
    {"id": "018f0000-0000-7000-8000-000000000005", "name": "Hóa đơn & Tiện ích"},
    {"id": "018f0000-0000-7000-8000-000000000006", "name": "Giải trí"},
    {"id": "018f0000-0000-7000-8000-000000000007", "name": "Sức khỏe"},
    {"id": "018f0000-0000-7000-8000-000000000008", "name": "Giáo dục"},
    {"id": "018f0000-0000-7000-8000-000000000009", "name": "Cá nhân"},
    {"id": "018f0000-0000-7000-8000-00000000000a", "name": "Quà tặng"},
    {"id": "018f0000-0000-7000-8000-00000000000b", "name": "Thu nhập"},
]

NAME_TO_ID = {category["name"]: category["id"] for category in CATEGORIES}


def load_dataset(path: Path) -> list[dict[str, Any]]:
    rows: list[dict[str, Any]] = []
    for line_no, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        line = line.strip()
        if not line:
            continue
        row = json.loads(line)
        expected = row.get("expected")
        if expected not in NAME_TO_ID:
            raise ValueError(f"{path.name}:{line_no}: unknown expected category {expected!r}")
        rows.append(row)
    if not rows:
        raise ValueError(f"{path.name}: dataset is empty")
    return rows


def classify(url: str, row: dict[str, Any], timeout: float) -> dict[str, Any]:
    payload = {
        "merchant": row.get("merchant"),
        "note": row.get("note"),
        "amount": row.get("amount"),
        "type": row.get("type"),
        "context": {
            "categories": CATEGORIES,
            "recent_merchants": [],
        },
        "client": {"app_version": "eval", "platform": "eval", "locale": "vi"},
    }
    request = urllib.request.Request(
        url.rstrip("/") + "/v1/classify",
        data=json.dumps(payload, ensure_ascii=False).encode("utf-8"),
        headers={"Content-Type": "application/json"},
        method="POST",
    )
    with urllib.request.urlopen(request, timeout=timeout) as response:
        body = json.loads(response.read().decode("utf-8"))
    if not isinstance(body, dict) or "suggestions" not in body:
        raise ValueError(f"unexpected response shape: {body!r}")
    return body


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--url", default=DEFAULT_URL)
    parser.add_argument("--dataset", type=Path, default=DEFAULT_DATASET)
    parser.add_argument("--min-top1", type=float, default=DEFAULT_MIN_TOP1)
    parser.add_argument("--timeout", type=float, default=30.0)
    args = parser.parse_args()

    try:
        rows = load_dataset(args.dataset)
    except (OSError, ValueError, json.JSONDecodeError) as exc:
        print(f"dataset error: {exc}", file=sys.stderr)
        return 3

    top1_hits = 0
    covered = 0
    json_valid = 0
    degraded = 0
    conf_correct: list[float] = []
    conf_wrong: list[float] = []
    misses: list[str] = []

    for row in rows:
        try:
            body = classify(args.url, row, args.timeout)
        except (urllib.error.URLError, OSError, ValueError, json.JSONDecodeError) as exc:
            print(f"request failed on {row['id']}: {exc}", file=sys.stderr)
            return 3
        if body.get("mode") == "degraded":
            degraded += 1
        if body.get("diagnostics", {}).get("json_valid_first_try"):
            json_valid += 1
        suggestions = body.get("suggestions") or []
        expected_id = NAME_TO_ID[row["expected"]]
        if suggestions:
            covered += 1
            top = suggestions[0]
            confidence = top.get("confidence", 0.0)
            if top.get("category_id") == expected_id:
                top1_hits += 1
                conf_correct.append(float(confidence))
            else:
                conf_wrong.append(float(confidence))
                misses.append(f"{row['id']}: got {top.get('category_id')} want {expected_id}")
        else:
            misses.append(f"{row['id']}: empty suggestions want {expected_id}")

    total = len(rows)
    top1 = top1_hits / total
    coverage = covered / total
    json_rate = json_valid / total
    mean_correct = sum(conf_correct) / len(conf_correct) if conf_correct else 0.0
    mean_wrong = sum(conf_wrong) / len(conf_wrong) if conf_wrong else 0.0

    print(f"dataset            {args.dataset.name} (n={total})")
    print(f"category_top1      {top1:.1%}  (gate >= {args.min_top1:.0%})")
    print(f"coverage           {coverage:.1%}")
    print(f"json_valid_rate    {json_rate:.1%}")
    print(f"degraded           {degraded}")
    print(f"mean_conf_correct  {mean_correct:.2f}")
    print(f"mean_conf_wrong    {mean_wrong:.2f}")
    for miss in misses:
        print(f"  miss {miss}")

    if top1 < args.min_top1:
        print(f"FAIL: category_top1 {top1:.1%} < gate {args.min_top1:.0%}", file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
