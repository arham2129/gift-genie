"""Application boundary. No database or transport dependencies."""

import re
import time
from dataclasses import asdict
from threading import Lock
from typing import Protocol

from rag.context import programs
from rag.index import Hit, log, norm

CUTOFF = 0.74
MARGIN = 0.045


def equivalent(a, b):
    if a.note is not None or b.note is not None:
        return (
            a.note is b.note
            and a.program == b.program
            and norm(a.question) == norm(b.question)
        )
    if norm(a.answer) == norm(b.answer):
        return True
    if a.structured and b.structured and a.program == b.program:
        totals = [re.search(r"\b(\d+) credit", h.answer.lower()) for h in (a, b)]
        left, right = totals
        return left is not None and right is not None and left[1] == right[1]
    return False


class Repository(Protocol):
    stats: dict

    def search(
        self, question: str, program=None, intake=None, semester=None, stages=None
    ) -> list[Hit]: ...


class Reader(Protocol):
    def read(self, question: str, hit: Hit) -> str | None: ...


def can_quote(question: str, top: Hit, other: Hit | None) -> bool:
    """Only bypass generation for decisive matches with the same wording."""
    if top.score < 0.95 or (other and top.score - other.score < 0.10):
        return False

    def wording(text):
        # Preserve punctuation, numbers, negation and course identifiers.
        return (
            re.sub(r"\s+", " ", re.sub(r"\bthe\s+", "", text.casefold()))
            .strip()
            .removesuffix("?")
        )

    return wording(question) == wording(top.question)


class AdvisorService:
    def __init__(self, store: Repository, reader: Reader | None):
        self.store = store
        self.reader = reader
        self.lock = Lock()

    def answer(
        self, question, trace=False, *, program=None, intake=None, semester=None
    ):
        started = time.perf_counter()
        stages: dict[str, float] = {"queue_ms": 0, "reader_ms": 0}
        hits = self.store.search(
            question, program=program, intake=intake, semester=semester, stages=stages
        )
        retrieval_ms = round(1000 * (time.perf_counter() - started), 1)
        top = hits[0] if hits else None
        mode = "abstain"
        reason = "low_confidence"
        text = ""
        if top and top.score >= CUTOFF and norm(question):
            other = next((h for h in hits[1:] if not equivalent(h, top)), None)
            codes = set(re.findall(r"\b[a-z]{2,6}\s?\d{3,4}\b", question.lower()))
            if top.program and not (program or programs(question)):
                reason = "program_required"
            elif other and top.score - other.score < MARGIN:
                reason = "conflicting_matches"
            elif any(
                code not in (top.question + " " + top.answer).lower() for code in codes
            ):
                reason = "course_mismatch"
            elif re.search(
                r"\b(my|mine|i owe|i enrolled|myself)\b", question, re.IGNORECASE
            ) and re.search(
                r"\b(balance|cgpa|gpa|credits remaining|grades|transcript|penalty|fees due)\b",
                question,
                re.IGNORECASE,
            ):
                reason = "record_required"
            else:
                text = top.answer
                mode = "extractive"
                reason = ""
                if top.note:
                    mode = "review_" + top.note.action
                    text = top.note.text
                    if top.note.action == "reminder":
                        text = top.answer + "\n\n" + text
                elif top.structured or can_quote(question, top, other):
                    mode = "source_quote"
                elif self.reader:
                    try:
                        waiting = time.perf_counter()
                        with self.lock:
                            reading = time.perf_counter()
                            stages["queue_ms"] = round(1000 * (reading - waiting), 3)
                            try:
                                output = self.reader.read(question, top)
                            finally:
                                stages["reader_ms"] = round(
                                    1000 * (time.perf_counter() - reading), 3
                                )
                        if output is None:
                            reason = "insufficient_evidence"
                            text = ""
                            mode = "abstain"
                        elif output == top.answer:
                            text = output
                            mode = "llm_quote"
                    except (RuntimeError, ValueError, OSError) as error:
                        log("reader_error", error=type(error).__name__)
        stages["decision_ms"] = round(
            max(
                0,
                1000 * (time.perf_counter() - started)
                - retrieval_ms
                - stages["queue_ms"]
                - stages["reader_ms"],
            ),
            3,
        )
        elapsed = round(1000 * (time.perf_counter() - started), 1)
        meta = {
            "mode": mode,
            "reason": reason,
            "retrieval_ms": retrieval_ms,
            "ms": elapsed,
            "stages": stages,
            "cutoff": CUTOFF,
            "margin": MARGIN,
            "candidates": [
                {
                    "source": h.source,
                    "score": h.score,
                    "raw": h.raw,
                    "structured": h.structured,
                }
                for h in hits[:5]
            ],
        }
        log("query", **meta)
        result = dict(
            answer=(
                "Which degree program are you asking about?"
                if reason == "program_required"
                else text
            )
            or "I could not verify this from the available sources. Please clarify your program or ask your batch advisor.",
            citations=[top.source] if text and top else [],
            **meta,
        )
        # Presentation hints only. Keep the original citation and ranking for audits.
        if text and top:
            degree = (
                top.program
                if getattr(self.store, "stats", {}).get("snapshot_match") is True
                else ""
            )
            result["source_label"] = (
                f"{degree} Q&A" if degree in ("BSCS", "BSSE") else "Advisor Q&A"
            )
        elif reason == "low_confidence":
            named = programs(question)
            if len(named) > 1 or (named and program and program.upper() not in named):
                result["display_reason"] = "program_required"
            elif top and top.score < 0.30:
                # Weak evidence of any coverage. Never claim the topic is impossible.
                result["display_reason"] = "outside_records"
        if trace:
            result["chunks"] = [
                {k: v for k, v in asdict(h).items() if k != "note"} for h in hits
            ]
        return result
