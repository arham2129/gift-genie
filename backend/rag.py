"""Deterministic feature hashing and extractive answer generation."""
import hashlib
import re

STOP = set("is the for what to when where i do a how in can my are and of".split())


def tokens(text):
    return set(re.findall(r"\w+", text.lower())) - STOP


def embed(text):
    vector = [0] * 512
    for word in tokens(text):
        slot = int.from_bytes(hashlib.sha256(word.encode()).digest()[:2], 'big')
        vector[slot % 512] += 1
    return str(vector)


def chunks(text):
    for paragraph in text.splitlines():
        words = paragraph.split()
        for start in range(0, len(words), 85):
            chunk = ' '.join(words[start:start+100])
            if tokens(chunk):
                yield chunk


def answer(question, rows):
    for doc, title, pos, body, distance in rows:
        if distance <= 0.68 and tokens(question) & tokens(body):
            return dict(answer=body, citations=[dict(document=doc, title=title,
                        chunk=pos, quote=body)])
    return dict(answer="I couldn't find enough evidence. Try a document keyword.", citations=[])
