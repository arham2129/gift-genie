import json
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import Mock, patch

import numpy as np
from fastapi.testclient import TestClient

from api.local import app
from app.advising import AdvisorService
from rag.index import Hit, JsonIndex


class Encoder:
    version = "test"

    def encode(self, text):
        return np.array([1.0, 0.0] if "library" in text else [0.0, 1.0])


class LocalTests(unittest.TestCase):
    def test_cache(self):
        with TemporaryDirectory() as d:
            root = Path(d)

            def put(name, q, a):
                (root / name).write_text(
                    json.dumps({"qa_pairs": [{"question": q, "answer": a}]})
                )

            def index():
                return JsonIndex(Encoder(), root, root / "cache")

            put("a.json", "library hours", "8")
            put("b.json", "office hours", "9")
            self.assertEqual(index().stats["encoded"], 2)
            self.assertEqual(index().stats["encoded"], 0)
            put("a.json", "library hours", "10")
            db = index()
            self.assertEqual(db.stats["encoded"], 0)
            self.assertEqual(db.search("library hours")[0].answer, "10")
            put("b.json", "admission deadline", "May")
            self.assertEqual(index().stats["encoded"], 1)
            (root / "a.json").unlink()
            self.assertEqual(len(index().rows), 1)
            (root / "b.json").write_text("[{}]")
            with self.assertRaises(ValueError):
                index()

    def test_confidence_and_grounding(self):
        store = Mock()
        model = Mock()
        service = AdvisorService(store, model)
        for score, reason in [(0.41, "low_confidence"), (0.99, "course_mismatch")]:
            store.search.return_value = [Hit("x", "CS303", "answer", score)]
            self.assertEqual(service.answer("CS302")["reason"], reason)
        store.search.return_value = [Hit("x", "q", "one", 1), Hit("y", "q", "two", 1)]
        self.assertEqual(service.answer("q")["reason"], "conflicting_matches")
        model.read.assert_not_called()
        store.search.return_value = [Hit("x", "q", "one", 0.82)]
        model.read.return_value = "invented"
        self.assertEqual(service.answer("q")["answer"], "one")
        model.read.return_value = "one"
        self.assertEqual(service.answer("q")["mode"], "llm_quote")

    def test_source_quote_keeps_guards(self):
        store, reader = Mock(), Mock()
        service = AdvisorService(store, reader)
        top = Hit("x", "What are the fees?", "See schedule", 0.99)
        store.search.return_value = [top]
        for q in [top.question, "What are fees?"]:
            result = service.answer(q)
            self.assertEqual(result["mode"], "source_quote")
            self.assertEqual(result["answer"], top.answer)
            self.assertEqual(result["citations"], ["x"])
        store.search.return_value = [Hit("y", "My GPA?", "private", 1)]
        self.assertEqual(service.answer("My GPA?")["reason"], "record_required")
        reader.read.assert_not_called()
        reader.read.return_value = None
        store.search.return_value = [top]
        self.assertEqual(service.answer("What are unpaid fees?")["mode"], "abstain")
        store.search.return_value = [top, Hit("z", "Fees?", "Other", 0.93)]
        self.assertEqual(
            service.answer(top.question)["reason"], "insufficient_evidence"
        )
        self.assertEqual(reader.read.call_count, 2)

    def test_api(self):
        store = Mock(stats={})
        store.search.return_value = [Hit("x#1", "hours", "8 AM", 1)]
        with (
            patch("api.local.JsonIndex", return_value=store),
            patch("api.local.MiniLM"),
            patch("api.local.reader", return_value=None),
            TestClient(app) as c,
        ):
            path = "/api/advisor/ask"
            self.assertEqual(c.post(path, json={"question": " "}).status_code, 422)
            result = c.post(path, json={"question": "hours"}).json()
            self.assertEqual(result["citations"], ["x#1"])
            self.assertNotIn("chunks", result)
