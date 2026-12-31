"""Application boundary. No database or transport dependencies."""

import re
import time
from dataclasses import asdict
from threading import Lock
from typing import Protocol

from rag.index import Hit, log, norm


class Repository(Protocol):
    def search(self, question: str) -> list[Hit]: ...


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

    def answer(self, question, trace=False):
        started = time.perf_counter()
        with self.lock:
            hits = self.store.search(question)
            retrieval_ms = round(1000 * (time.perf_counter() - started), 1)
            top = hits[0] if hits else None
            mode = "abstain"
            reason = "low_confidence"
            text = ""
            if top and top.score >= 0.74 and norm(question):
                other = next(
                    (h for h in hits[1:] if norm(h.answer) != norm(top.answer)), None
                )
                codes = set(re.findall(r"\b[a-z]{2,6}\s?\d{3,4}\b", question.lower()))
                if other and top.score - other.score < 0.045:
                    reason = "conflicting_matches"
                elif any(
                    code not in (top.question + " " + top.answer).lower()
                    for code in codes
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
                    if can_quote(question, top, other):
                        mode = "source_quote"
                    elif self.reader:
                        try:
                            output = self.reader.read(question, top)
                            if output is None:
                                reason = "insufficient_evidence"
                                text = ""
                                mode = "abstain"
                            elif output == top.answer:
                                text = output
                                mode = "llm_quote"
                        except (RuntimeError, ValueError, OSError) as error:
                            log("reader_error", error=type(error).__name__)
            elapsed = round(1000 * (time.perf_counter() - started), 1)
            meta = {
                "mode": mode,
                "reason": reason,
                "retrieval_ms": retrieval_ms,
                "ms": elapsed,
                "candidates": [{"source": h.source, "score": h.score} for h in hits],
            }
            log("query", **meta)
            result = dict(
                answer=text
                or "I could not verify this from the available sources. Please clarify your program or ask your batch advisor.",
                citations=[top.source] if text else [],
                **meta,
            )
            if trace:
                result["chunks"] = [asdict(h) for h in hits]
            return result
