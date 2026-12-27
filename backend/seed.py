"""Load explicitly illustrative material into a local demo database."""

import os

import httpx

samples = {
    "Library guide": "The library opens at 8 AM on weekdays.",
    "Academic calendar": "Registration opens on Monday at 9 AM.",
    "Student handbook": "Students need their identification card to borrow books.",
    "GPA guide": "The grading scale ranges from zero to four.",
}

if __name__ == "__main__":
    with httpx.Client(base_url="http://127.0.0.1:8000/api/", trust_env=False) as client:
        for title, text in samples.items():
            result = client.post(
                "documents",
                json={"title": title, "text": text},
                headers={"Authorization": "Bearer " + os.environ["INGEST_TOKEN"]},
            )
            result.raise_for_status()
            print(title, result.json()["id"])
