import os
import time
import unittest
from unittest.mock import patch

from fastapi.testclient import TestClient

from .main import app


class ApiTest(unittest.TestCase):
    @patch.dict(os.environ, INGEST_TOKEN="test-only")
    def test_flow(self):
        with TestClient(app) as client:
            doc = {
                "title": "Library guide",
                "text": "The library opens at 8 AM on weekdays.",
            }
            self.assertEqual(client.post("/documents", json=doc).status_code, 403)
            headers = {"Authorization": "Bearer test-only"}

            def submit():
                return client.post("/documents", headers=headers, json=doc).json()["id"]

            uid = submit()
            self.assertEqual(uid, submit())
            for _ in range(50):
                if client.get("/documents/" + uid).json()["state"] == "ready":
                    break
                time.sleep(0.1)
            self.assertEqual(
                sum(d["id"] == uid for d in client.get("/documents").json()), 1
            )
            for bad in [
                {"question": 1},
                {"question": "  "},
                {"question": "hi", "extra": True},
            ]:
                self.assertEqual(client.post("/ask", json=bad).status_code, 422)

            def ask(q):
                return client.post("/ask", json={"question": q}).json()["data"]

            match = ask("When does the library open on weekdays?")
            self.assertEqual(match["answer"], doc["text"])
            self.assertEqual(match["citations"][0]["document"], uid)
            self.assertFalse(ask("Parking fees?")["citations"])
            self.assertIn("x-request-id", client.get("/health").headers)
