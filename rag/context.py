"""Small, deterministic curriculum constraints for the local index."""

import re
from dataclasses import dataclass
from difflib import get_close_matches

ORDINALS = ["first", "second", "third", "fourth", "fifth", "sixth", "seventh", "eighth"]
ROMAN = ["i", "ii", "iii", "iv", "v", "vi", "vii", "viii"]
ALIASES = {
    word: i
    for i, pair in enumerate(zip(ORDINALS, ROMAN), 1)
    for word in (
        *pair,
        str(i),
        str(i) + ("st", "nd", "rd", "th", "th", "th", "th", "th")[i - 1],
    )
}
PROGRAM = re.compile(r"\bbs\s*(cs|se|computer science|software engineering)\b")
NEG = re.compile(
    r"\b(no|not|never|without|except|excluding|cannot|don t|doesn t|isn t|can t)\b"
)
CODE = re.compile(r"\b[a-z]{2,6}\s?\d{3,4}\b")
VOCAB = ("credit", "credits", "hours", "semester", *ORDINALS)


def programs(text):
    return {
        "BSCS" if x in ("cs", "computer science") else "BSSE"
        for x in PROGRAM.findall(text.lower())
    }


def correct(word):
    if len(word) < 5 or not word.isalpha() or word in VOCAB:
        return word
    if len(word) > 10:
        return word
    for i in range(len(word) - 1):
        swapped = word[:i] + word[i + 1] + word[i] + word[i + 2 :]
        if swapped in VOCAB:
            return swapped
    return next(iter(get_close_matches(word, VOCAB, 1, 0.82)), word)


@dataclass(frozen=True)
class Intent:
    program: str
    term: int
    load: bool
    negative: bool
    codes: frozenset
    intake: str = ""


def intent(text, program="", intake=""):
    degrees = programs(text)
    if len(degrees) == 1:
        program = next(iter(degrees))
    words = [correct(w) for w in PROGRAM.sub("", text).split()]
    terms = set()
    for i, w in enumerate(words):
        if w != "semester":
            continue
        after = words[i + 1] if i + 1 < len(words) else ""
        before = words[i - 1] if i else ""
        if before in ALIASES and before not in ROMAN:
            terms.add(ALIASES[before])
        elif after in ALIASES:
            terms.add(ALIASES[after])
    term = next(iter(terms)) if len(terms) == 1 else 0
    allowed = {
        "how",
        "many",
        "much",
        "what",
        "s",
        "is",
        "are",
        "the",
        "a",
        "in",
        "for",
        "to",
        "be",
        "studied",
        "study",
        "take",
        "taking",
        "i",
        "do",
        "does",
        "have",
        "has",
        "of",
        "my",
        "total",
        "number",
        "required",
        "during",
        "there",
        "credit",
        "credits",
        "hour",
        "hours",
        "load",
        "breakdown",
        "semester",
    } | ALIASES.keys()
    load = bool(
        term
        and {"credits", "credit"}.intersection(words)
        and set(words) <= allowed
        and words.count("semester") == 1
        and sum(w in ALIASES and w != "i" for w in words) <= 1
    )
    return Intent(
        program,
        term,
        load,
        bool(NEG.search(text)),
        frozenset(c.replace(" ", "") for c in CODE.findall(text)),
        intake,
    )


def source_program(pairs):
    # Only inherit a degree from a consistent introductory block of a curriculum.
    anchors = [programs(p["question"] + " " + p["answer"]) for p in pairs[:3]]
    if (
        len(anchors) == 3
        and anchors[0]
        and anchors[0] == anchors[1] == anchors[2]
        and len(anchors[0]) == 1
    ):
        return next(iter(anchors[0]))
    return ""


def credit_mismatch(answer):
    answer = answer.lower()
    parts = [int(v) for v in re.findall(r"\((\d+)\s+credits?\)", answer)]
    total = re.search(
        r"\b(?:totaling|total of|contains|has|totalling|load of|totals?)\s+(\d+)\s+credit",
        answer,
    )
    if total and len(parts) > 1 and sum(parts) != int(total[1]):
        return {
            "check": "listed credit sum",
            "stated": int(total[1]),
            "computed": sum(parts),
            "parts": parts,
        }
