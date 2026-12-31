import json
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import patch

from app.advising import AdvisorService
from rag.index import JsonIndex
from rag.verification import checksum, load_notes
from tests.test_local import Encoder


class VerificationTests(unittest.TestCase):
    def setUp(self):
        temp = TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        root = Path(temp.name)
        self.folder = root / "input"
        self.folder.mkdir()
        self.path = root / "review.json"
        self.records = [
            {"question": "Who may borrow a lunar rover?", "answer": "All students."},
            {
                "question": "Who may borrow a lunar rover?",
                "answer": "Only rover pilots.",
            },
            {"question": "Where is the library dome?", "answer": "Dock nine."},
            {"question": "When does the observatory open?", "answer": "At dusk."},
        ]
        (self.folder / "moon.json").write_text(json.dumps(self.records))
        self.idx = self.load()
        self.payload = {
            "schema_version": 1,
            "version": 3,
            "dataset_sha256": self.idx.stats["sha256"],
            "notes": [
                {
                    "sources": ["moon.json#1", "moon.json#2"],
                    "action": "summary",
                    "text": "Eligible students must hold a rover permit.",
                },
                {
                    "sources": ["moon.json#3"],
                    "action": "caution",
                    "text": "Check the dock assignment.",
                },
                {
                    "sources": ["moon.json#4"],
                    "action": "reminder",
                    "text": "Confirm the opening time.",
                },
            ],
        }

    def load(self):
        with patch("rag.index.log"):
            return JsonIndex(
                Encoder(), self.folder, self.folder.parent / "cache", sidecar=self.path
            )

    def save(self):
        self.path.write_text(
            json.dumps({"payload": self.payload, "sha256": checksum(self.payload)})
        )

    def ask(self, idx, i):
        with patch("app.advising.log"):
            return AdvisorService(idx, None).answer(self.records[i]["question"])

    def test_optional_and_consolidated(self):
        self.assertFalse(self.idx.stats["verification"]["active"])
        self.assertEqual(self.ask(self.idx, 0)["reason"], "conflicting_matches")
        self.save()
        idx = self.load()
        info = idx.stats["verification"]
        self.assertEqual(
            info,
            {
                "active": True,
                "version": 3,
                "sha256": checksum(self.payload),
                "records": 4,
            },
        )
        response = self.ask(idx, 0)
        self.assertIn("Eligible students", response["answer"])
        self.assertNotIn("All students", response["answer"])
        self.assertEqual(len(response["candidates"][:2]), 2)
        self.assertEqual(self.ask(idx, 2)["answer"], "Check the dock assignment.")
        self.assertEqual(
            self.ask(idx, 3)["answer"], "At dusk.\n\nConfirm the opening time."
        )
        self.assertEqual(idx.stats["encoded"], 0)

    def test_reject_corruption(self):
        self.save()
        self.path.write_text(self.path.read_text().replace("permit", "license"))
        with self.assertRaisesRegex(ValueError, "checksum"):
            self.load()
        self.payload["extra"] = 1
        self.save()
        with self.assertRaisesRegex(ValueError, "schema"):
            self.load()

    def test_reject_wrong_snapshot_or_scope(self):
        self.save()
        with self.assertRaisesRegex(ValueError, "different programs"):
            load_notes(
                self.path,
                self.payload["dataset_sha256"],
                {"moon.json#1": ("Arts", ""), "moon.json#2": ("Design", "")},
            )
        self.payload["dataset_sha256"] = "0" * 64
        self.save()
        with self.assertRaisesRegex(ValueError, "different dataset"):
            self.load()

    def test_reject_bad_refs(self):
        for ref in ("moon.json#1", "moon.json#99"):
            self.payload["notes"][1]["sources"] = [ref]
            self.save()
            with self.assertRaisesRegex(ValueError, "reference"):
                self.load()
