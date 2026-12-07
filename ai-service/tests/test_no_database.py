"""The AI service is stateless: no database imports anywhere in ``app``."""

from __future__ import annotations

import ast
from pathlib import Path

FORBIDDEN_MODULES = {"sqlite3", "sqlalchemy", "psycopg", "psycopg2", "asyncpg"}


def _imported_roots(tree: ast.AST) -> set[str]:
    names: set[str] = set()
    for node in ast.walk(tree):
        if isinstance(node, ast.Import):
            names.update(alias.name.split(".")[0] for alias in node.names)
        elif isinstance(node, ast.ImportFrom) and node.module:
            names.add(node.module.split(".")[0])
    return names


def test_app_source_has_no_database_imports() -> None:
    app_dir = Path(__file__).resolve().parents[1] / "app"
    violations: list[str] = []
    for path in sorted(app_dir.rglob("*.py")):
        tree = ast.parse(path.read_text(encoding="utf-8"), filename=str(path))
        forbidden = _imported_roots(tree) & FORBIDDEN_MODULES
        if forbidden:
            violations.append(f"{path.relative_to(app_dir)}: {sorted(forbidden)}")

    assert not violations, violations
