"""End-to-end smoke test. Use only with a disposable, seeded demo instance."""

import os
import secrets
import time

import httpx

from . import rag, seed


def run():
    with httpx.Client(
        base_url=os.getenv("TEST_API", "http://127.0.0.1:8019/api/"),
        timeout=20,
        trust_env=False,
    ) as c:
        assert c.get("workspace").status_code == 401

        def register():
            data = {
                "handle": secrets.token_hex(6),
                "password": secrets.token_urlsafe(20),
            }
            result = c.post("account/register", json=data)
            result.raise_for_status()
            headers = {"Authorization": "Bearer " + result.json()["token"]}
            assert c.post("account/login", json=data).is_success
            return headers

        a, b = register(), register()
        assert c.get("sessions", headers=a).json()["active"] == 2
        assert c.post("sessions/revoke-others", headers=a).is_success
        assert c.get("sessions", headers=a).json()["active"] == 1
        entries: list[dict] = [
            {
                "id": "1",
                "title": "Report",
                "kind": "task",
                "due": int(time.time() * 1000) + 600000,
            },
            {"id": "2", "title": "Fall", "kind": "grade", "credits": 15, "value": 3.5},
            {"id": "3", "title": "Algorithms", "kind": "mark", "detail": "Present"},
            {
                "id": "4",
                "title": "Algorithms",
                "kind": "class",
                "start": 540,
                "end": 600,
                "day": 1,
            },
        ]
        payload = {"operation": "operation1", "revision": 0, "entries": entries}

        def write():
            return c.post("workspace", headers=a, json=payload)

        saved = write()
        saved.raise_for_status()
        assert saved.json()["cgpa"] == 3.5 and saved.json()["attendance"] == {
            "Algorithms": [1, 1]
        }
        assert write().json()["revision"] == 1
        assert not c.get("workspace", headers=b).json()["entries"]
        payload["operation"] = "operation2"
        assert write().status_code == 409
        payload["revision"] = 1
        entries.append({**entries[-1], "id": "5"})
        assert write().status_code == 409
        assert c.get("places?q=lab").json()
        assert c.get("search?q=weekdays").json()[0]["title"] == "Library guide"
        for _ in range(15):
            if c.get("workspace", headers=a).json()["alerts"]:
                break
            time.sleep(1)
        else:
            raise AssertionError("No reminders")
        assert c.post("logout", headers=a).is_success
        assert c.get("workspace", headers=a).status_code == 401
        print(
            "Account isolation, retry, conflict, attendance, GPA, reminders, directory, search and logout OK"
        )
        probes = [
            ("When does the library open on weekdays?", "Library guide"),
            ("When does registration open?", "Academic calendar"),
            ("What do students need to borrow books?", "Student handbook"),
            ("What is the grading scale?", "GPA guide"),
            ("What time can I visit the library?", "Library guide"),
            (
                "What identification is necessary for book borrowing?",
                "Student handbook",
            ),
            ("What is the maximum grade?", "GPA guide"),
            ("When can I register for classes?", "Academic calendar"),
            ("Parking fees?", None),
            ("Where is the cafeteria?", None),
        ]
        import json
        import math

        old = new = 0
        for q, expected in probes:

            def similarity(text, q=q):
                x, y = [json.loads(rag.embed(t)) for t in (q, text)]
                return sum(i * j for i, j in zip(x, y, strict=True)) / math.sqrt(
                    sum(i * i for i in x) * sum(i * i for i in y)
                )

            ranked = sorted(
                seed.samples, key=lambda k: similarity(seed.samples[k]), reverse=True
            )
            prior = next(
                (
                    k
                    for k in ranked
                    if similarity(seed.samples[k]) >= 0.32
                    and rag.tokens(seed.samples[k]) & rag.tokens(q)
                ),
                None,
            )
            data = c.post("ask", json={"question": q}).json()["data"]
            refs = data["citations"]
            actual = refs[0]["title"] if refs else None
            assert all(ref["quote"] == data["answer"] for ref in refs)
            if actual:
                assert data["answer"] == seed.samples[actual]
            if expected is None:
                assert not refs
            print(q, prior, actual)
            old += int(prior == expected)
            new += int(actual == expected)
        print("Top result or abstention:", old, new, "of", len(probes))
        assert new >= old


if __name__ == "__main__":
    run()
