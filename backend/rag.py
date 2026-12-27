"""Deterministic feature hashing and extractive answer generation."""

import hashlib
import os
import re
from functools import lru_cache
from pathlib import Path

STOP = {
    "is",
    "the",
    "for",
    "what",
    "to",
    "when",
    "where",
    "i",
    "do",
    "a",
    "how",
    "in",
    "can",
    "my",
    "are",
    "and",
    "of",
}


def tokens(text):
    return set(re.findall(r"\w+", text.lower())) - STOP


def embed(text):
    vector = [0] * 512
    for word in tokens(text):
        slot = int.from_bytes(hashlib.sha256(word.encode()).digest()[:2], "big")
        vector[slot % 512] += 1
    return str(vector)


def chunks(text):
    for paragraph in text.splitlines():
        words = paragraph.split()
        for start in range(0, len(words), 85):
            chunk = " ".join(words[start : start + 100])
            if tokens(chunk):
                yield chunk


@lru_cache(maxsize=1)
def encoder():
    from onnxruntime import InferenceSession, SessionOptions
    from tokenizers import Tokenizer

    root = Path(os.environ["GIFT_MODEL"])
    tok = Tokenizer.from_file(str(root / "tokenizer.json"))
    tok.no_padding()
    tok.enable_truncation(max_length=256)
    opts = SessionOptions()
    opts.intra_op_num_threads = 2
    return tok, InferenceSession(
        str(root / "model.onnx"), opts, providers=["CPUExecutionProvider"]
    )


@lru_cache(maxsize=256)
def semantic(text):
    if not os.getenv("GIFT_MODEL"):
        return None
    import numpy as np

    tok, session = encoder()
    ids = np.array([tok.encode(text).ids], dtype=np.int64)
    out = session.run(
        None,
        {
            "input_ids": ids,
            "attention_mask": np.ones_like(ids),
            "token_type_ids": np.zeros_like(ids),
        },
    )[0]
    return str(out[0].mean(axis=0).tolist())


def answer(question, rows):
    refs: list[dict] = []
    for doc, title, pos, body, distance, similarity in rows:
        if refs and body != refs[0]["quote"]:
            continue
        if (distance <= 0.68 and tokens(question) & tokens(body)) or similarity >= 0.54:
            refs.append({"document": doc, "title": title, "chunk": pos, "quote": body})
        if len(refs) == 3:
            break
    return {
        "answer": refs[0]["quote"]
        if refs
        else "I couldn't find enough evidence. Try a document keyword.",
        "citations": refs,
    }
