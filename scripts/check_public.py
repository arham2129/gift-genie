"""Validate only the bundled guide. No external requests or private inputs."""

import json
import re
from collections import Counter
from pathlib import Path


def key(text):
    return " ".join(re.findall("[a-z0-9]+", text.lower()))


def check(data):
    errors: list[str] = []
    questions: dict[str, str] = {}
    answers: set[str] = set()
    ids: set[str] = set()
    for row in data["records"]:
        try:
            uid = row["id"]
            source = data["sources"][row["source"]]
            q, a = key(row["question"]), key(row["answer"])
            if not all(
                [
                    uid,
                    q,
                    a,
                    row["intent"],
                    row["confidence_basis"],
                    row["last_verified"],
                    source["license"],
                    source["label"],
                ]
            ):
                raise ValueError
            if any(
                row[k] != source[k] for k in ("scope", "university", "last_verified")
            ):
                raise ValueError
            if row["scope"] != "synthetic" and not source["source_url"].startswith(
                "https://"
            ):
                raise ValueError
            if (
                "effective_date" not in source
                or not isinstance(row["ambiguity_slots"], list)
                or not {"school_or_department", "semester", "intake", "program"}
                <= row.keys()
            ):
                raise ValueError
            if uid in ids or a in answers:
                errors.append(f"duplicate id or answer {uid}")
            if q in questions:
                errors.append(
                    ("conflict " if questions[q] != a else "duplicate question ") + uid
                )
            questions[q] = a
            answers.add(a)
            ids.add(uid)
        except (KeyError, ValueError, AttributeError, TypeError):
            errors.append(f"malformed row {len(ids) + 1}")
    if not ids:
        errors.append("empty guide")
    return errors


def guide():
    return json.loads(
        (Path(__file__).resolve().parents[1] / "assets/advising/public.json").read_text(
            "utf8"
        )
    )


if __name__ == "__main__":
    data = guide()
    problems = check(data)
    for field in ["source", "intent"]:
        print(Counter(row[field] for row in data["records"]))
    print("Findings", len(problems), *problems)
    raise SystemExit(bool(problems))
