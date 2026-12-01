from __future__ import annotations

import importlib.util
import tempfile
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
SCRIPT = ROOT / "qa" / "validate_corpus_answer_links.py"
SPEC = importlib.util.spec_from_file_location("corpus_answer_links", SCRIPT)
assert SPEC is not None and SPEC.loader is not None
corpus_answer_links = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(corpus_answer_links)


class CorpusAnswerLinksTest(unittest.TestCase):
    def test_invalid_normalized_json_is_reported(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            normalized = root / "datasets" / "normalized" / "auto"
            normalized.mkdir(parents=True)
            (normalized / "broken.json").write_text("{", encoding="utf-8")

            errors = corpus_answer_links.validate(root)

        self.assertEqual(len(errors), 1)
        self.assertIn("broken.json: JSON inválido", errors[0])


if __name__ == "__main__":
    unittest.main()
