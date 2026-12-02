from __future__ import annotations

import json

from prova_social_corpus.cli import main


def test_schema_export_cli(tmp_path, capsys) -> None:
    assert main(["--root", str(tmp_path), "schema", "export"]) == 0
    files = sorted(path.name for path in (tmp_path / "schemas").glob("*.json"))
    assert files == [
        "collection-summary.schema.json",
        "document-ref.schema.json",
        "exam-document.schema.json",
        "manifest-record.schema.json",
        "source-entry.schema.json",
    ]
    schema = json.loads((tmp_path / "schemas" / "exam-document.schema.json").read_text())
    assert schema["$schema"] == "https://json-schema.org/draft/2020-12/schema"
    assert "questions" in schema["properties"]


def test_synthetic_demo_cli(tmp_path) -> None:
    assert main(["--root", str(tmp_path), "demo", "synthetic"]) == 0
    report = json.loads((tmp_path / "reports" / "synthetic-benchmark.json").read_text())
    assert report["overall"] == 1.0
    assert (tmp_path / "datasets" / "normalized" / "auto" / "doc_synthetic_exam.json").exists()


def test_sources_audit_cli(project_settings, capsys) -> None:
    assert main(["--root", str(project_settings.root), "sources", "audit", "--json"]) == 0
    rows = json.loads(capsys.readouterr().out)
    assert len(rows) >= 10
    assert {row["id"] for row in rows} >= {"inep_enem", "fgv", "cebraspe", "quadrix", "fuvest"}
    assert all("collection" in row and "redistribution" in row for row in rows)
