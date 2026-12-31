"""Run with python -m unittest tests.test_synthetic. No private inputs or weights."""

import unittest
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import patch

from app.advising import AdvisorService
from rag.context import credit_mismatch
from rag.index import JsonIndex
from tests.test_local import Encoder


class Synthetic(unittest.TestCase):
    service: AdvisorService

    @classmethod
    def setUpClass(cls):
        with (
            TemporaryDirectory() as temp,
            patch("rag.index.source_path", side_effect=AssertionError),
            patch("rag.index.log"),
        ):
            index = JsonIndex(
                Encoder(), Path(__file__).parent / "fixtures", Path(temp) / "test.db"
            )
        cls.service = AdvisorService(index, None)

    def ask(self, q, program="BSCS", **kw):
        with patch("app.advising.log"):
            return self.service.answer(q, program=program, **kw)

    def test_cross_term(self):
        for word in ("second smeemster", "semester 2", "2nd semester", "semester II"):
            q = f"How many credit horus in {word}???"
            self.assertTrue(self.ask(q, semester=5)["candidates"][0]["structured"])
            self.assertTrue(self.ask(q, semester=5)["answer"].startswith("22 credits"))
            self.assertTrue(self.ask(q, "BSSE")["answer"].startswith("27 credits"))
            self.assertEqual(self.ask(q, None)["reason"], "program_required")
        self.assertTrue(
            self.ask("How many credits this semester?", semester=3)[
                "answer"
            ].startswith("23 credits")
        )

    def test_presentation(self):
        q = "Where does the moon rover club meet?"
        with patch.dict(self.service.store.stats, {"snapshot_match": True}):
            reply = self.ask(q)
            self.assertEqual(reply["source_label"], "BSCS Q&A")
            self.assertEqual(reply["citations"], ["imaginary.json#4"])
        self.assertEqual(self.ask(q)["source_label"], "Advisor Q&A")
        self.assertEqual(self.ask(q, None)["reason"], "program_required")
        self.assertEqual(
            self.ask("BSSE or BSCS?")["display_reason"], "program_required"
        )

    def test_scope(self):
        q = "Where does the moon rover club meet?"
        self.assertEqual(self.ask(q)["answer"], "Cobalt tower.")
        self.assertEqual(self.ask(q, "BSSE")["answer"], "Juniper tower.")
        self.assertEqual(self.ask(q, None)["mode"], "abstain")
        self.assertEqual(
            self.ask("Where is the comet studio?", intake="Spring 2042")["answer"],
            "Cobalt",
        )
        self.assertFalse(
            self.ask("Where is the comet studio?", intake="Fall 2042")["answer"]
            == "Cobalt"
        )

    def test_safety(self):
        for q in (
            "Is XR813 offered at night?",
            "Is XR812 not offered at night?",
            "How many credits in semester 2 of BSSE?",
        ):
            self.assertEqual(self.ask(q)["mode"], "abstain")
        self.assertEqual(
            credit_mismatch("Contains 8 credits. Moss (2 credits), Fern (3 credits)")[
                "computed"
            ],
            5,
        )
