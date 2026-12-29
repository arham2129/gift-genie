import unittest

from fastapi import FastAPI, HTTPException
from fastapi.testclient import TestClient

from .university import FixtureProvider, identity, provider, router


class ScoringTests(unittest.TestCase):
    def test_denominator_and_handoff_override(self):
        from .score_advising import score

        row = {
            "domain": "progress",
            "routine": "yes",
            "required_handoff": "no",
            "outcome": "verified",
        }
        counts = score(
            [
                row,
                {**row, "outcome": "referred"},
                {**row, "outcome": "unanswered"},
                {**row, "routine": "no", "required_handoff": "yes"},
                {**row, "required_handoff": "yes"},
            ]
        )["overall"]
        self.assertEqual(
            (counts["resolved"], counts["routine"], counts["missed"]), (1, 4, 2)
        )
        with self.assertRaises(ValueError):
            score([{**row, "question": "not allowed"}])


class BoundaryTests(unittest.TestCase):
    def setUp(self):
        app = FastAPI()
        app.include_router(router)
        self.client = TestClient(app)
        self.override = app.dependency_overrides

    def test_disabled(self):
        self.override[identity] = lambda: "owner"
        self.assertEqual(self.client.get("/advisor/me").status_code, 503)

    def test_fixture(self):
        def deny():
            raise HTTPException(401)

        self.override[identity] = deny
        self.override[provider] = FixtureProvider
        self.assertEqual(self.client.get("/advisor/me").status_code, 401)
        self.override[identity] = lambda: "owner"
        response = self.client.get("/advisor/me?student_id=another")
        self.assertEqual(response.status_code, 200)
        self.assertIn("no-store", response.headers["Cache-Control"])
        self.assertEqual(response.json()["mode"], "demo")
        self.assertEqual(len(response.json()["transcript"]), 20)

    def test_subject(self):
        class Fake:
            async def snapshot(self, principal):
                self.subject = principal
                raise TimeoutError()

        fake = Fake()
        self.override[identity] = lambda: "owner"
        self.override[provider] = lambda: fake
        response = self.client.get("/advisor/me?owner=attacker")
        self.assertEqual(fake.subject, "owner")
        self.assertEqual(response.status_code, 503)
