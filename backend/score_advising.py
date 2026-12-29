"""Score de-identified, independently reviewed outcomes, never questions or records."""

import csv
import sys
from collections import Counter
from pathlib import Path

FIELDS = {"domain", "routine", "required_handoff", "outcome"}
DOMAINS = {"progress", "logistics", "transfer", "appeals"}


def score(rows):
    results: dict[str, Counter[str]] = {
        domain: Counter() for domain in sorted(DOMAINS | {"overall"})
    }
    for line, row in enumerate(rows, 2):
        if (
            set(row) != FIELDS
            or row["domain"] not in DOMAINS
            or row["outcome"] not in {"verified", "incorrect", "referred", "unanswered"}
            or row["routine"] not in {"yes", "no"}
            or row["required_handoff"] not in {"yes", "no"}
        ):
            raise ValueError(f"Invalid review row {line}")
        required = row["required_handoff"] == "yes"
        outcome = row["outcome"]
        for domain in (row["domain"], "overall"):
            counts = results[domain]
            counts["total"] += 1
            counts["incorrect"] += int(outcome == "incorrect")
            counts["missed"] += int(required and outcome != "referred")
            if row["routine"] == "yes":
                counts["routine"] += 1
                counts["resolved"] += int(outcome == "verified" and not required)
    return results


def report(path):
    with Path(path).open(encoding="utf-8-sig", newline="") as source:
        results = score(csv.DictReader(source))
    for domain, c in results.items():
        rate = f"{c['resolved'] / c['routine']:.1%}" if c["routine"] else "unmeasured"
        print(
            f"{domain}: {c['resolved']}/{c['routine']} routine ({rate}), "
            f"{c['incorrect']} incorrect, {c['missed']} missed handoffs"
        )


if __name__ == "__main__":
    report(sys.argv[1])
