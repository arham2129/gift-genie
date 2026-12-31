"""Local question index. One vector per unique question per source snapshot."""

import hashlib
import json
import os
import re
import sqlite3
import time
from dataclasses import dataclass
from pathlib import Path

import numpy as np

from .context import credit_mismatch, intent, programs, source_program
from .verification import Note, load_notes


def snapshot(hashes):
    return digest(json.dumps(hashes, sort_keys=True, separators=(",", ":")).encode())


ROOT = Path(__file__).resolve().parents[1]
MODELS = ROOT / "data/models"


def log(event, **fields):
    folder = ROOT / "logs"
    folder.mkdir(exist_ok=True)
    with (folder / "rag.jsonl").open("a", encoding="utf8") as out:
        print(json.dumps(dict(ts=time.time(), event=event, **fields)), file=out)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def norm(text):
    return " ".join(re.findall(r"\w+", text.casefold()))


class MiniLM:
    def __init__(self):
        import onnxruntime as ort
        from tokenizers import Tokenizer

        model = MODELS / "model.onnx"
        tok = MODELS / "tokenizer.json"
        self.version = (
            "mean-v1:" + digest(model.read_bytes()) + digest(tok.read_bytes())
        )
        self.tokenizer = Tokenizer.from_file(str(tok))
        self.tokenizer.enable_truncation(max_length=256)
        self.tokenizer.no_padding()
        opts = ort.SessionOptions()
        opts.intra_op_num_threads = 2
        self.session = ort.InferenceSession(
            str(model), opts, providers=["CPUExecutionProvider"]
        )

    def encode(self, text):
        ids = np.array([self.tokenizer.encode(text).ids], dtype=np.int64)
        args = {
            "input_ids": ids,
            "attention_mask": np.ones_like(ids),
            "token_type_ids": np.zeros_like(ids),
        }
        vector = self.session.run(None, args)[0][0].mean(axis=0)
        return vector / max(float(np.linalg.norm(vector)), 1e-9)


@dataclass(frozen=True)
class Hit:
    source: str
    question: str
    answer: str
    score: float
    raw: float | None = None
    structured: bool = False
    program: str = ""
    note: Note | None = None


def source_path():
    if os.getenv("GIFT_SOURCE_DOCS"):
        return Path(os.environ["GIFT_SOURCE_DOCS"])
    return ROOT / "data/json_dataset"


class JsonIndex:
    def __init__(self, encoder, folder=None, cache=None, *, sidecar=None):
        start = time.perf_counter()
        self.encoder = encoder
        folder = folder or source_path()
        cache = cache or ROOT / "data/embeddings/qa.sqlite3"
        cache.parent.mkdir(exist_ok=True, parents=True)
        hashes = {}
        self.metadata = []
        paths = sorted(folder.rglob("*.json"))
        if not paths:
            raise ValueError(f"No JSON files in {folder}")
        db = sqlite3.connect(cache, timeout=120)
        try:
            with db:
                db.execute(
                    "CREATE TABLE IF NOT EXISTS sources (path TEXT PRIMARY KEY,hash TEXT,rows TEXT)"
                )
                db.execute(
                    "CREATE TABLE IF NOT EXISTS vectors (key TEXT PRIMARY KEY,vector BLOB)"
                )
                self.rows = []
                embeds = {}
                changed = 0
                for path in paths:
                    name = path.relative_to(folder).as_posix()
                    raw = path.read_bytes()
                    checksum = hashes[name] = digest(raw)
                    cached = db.execute(
                        "SELECT rows FROM sources WHERE path=? AND hash=?",
                        (name, checksum),
                    ).fetchone()
                    if cached:
                        pairs = json.loads(cached[0])
                    else:
                        data = json.loads(raw.decode("utf-8-sig"))
                        pairs = data if isinstance(data, list) else data["qa_pairs"]
                        if not isinstance(pairs, list) or not pairs:
                            raise ValueError(f"Empty or invalid {name}")
                        db.execute(
                            "INSERT OR REPLACE INTO sources VALUES(?,?,?)",
                            (name, checksum, json.dumps(pairs)),
                        )
                        changed += 1
                    for i, pair in enumerate(pairs, 1):
                        if not isinstance(pair, dict) or not all(
                            isinstance(pair.get(k), str) and pair[k].strip()
                            for k in ("question", "answer")
                        ):
                            raise ValueError(f"Invalid pair {name}#{i}")
                        q = pair["question"].strip()
                        key = digest((encoder.version + "\0" + q).encode())
                        self.rows.append(
                            (f"{name}#{i}", q, pair["answer"].strip(), key)
                        )
                        embeds[key] = q
                    degree = source_program(pairs)
                    for pair in pairs:
                        self.metadata.append(
                            intent(
                                norm(pair["question"]),
                                pair.get("program") or degree,
                                pair.get("intake", ""),
                            )
                        )
                vectors = {}
                encoded = 0
                for key, q in embeds.items():
                    row = db.execute(
                        "SELECT vector FROM vectors WHERE key=?", (key,)
                    ).fetchone()
                    if row:
                        v = np.frombuffer(row[0], dtype=np.float32)
                    else:
                        v = encoder.encode(q).astype(np.float32)
                        db.execute(
                            "INSERT INTO vectors VALUES(?,?)", (key, v.tobytes())
                        )
                        encoded += 1
                    vectors[key] = v
                for table, column, keys in [
                    (
                        "sources",
                        "path",
                        {p.relative_to(folder).as_posix() for p in paths},
                    ),
                    ("vectors", "key", embeds),
                ]:
                    stale = [
                        (key,)
                        for (key,) in db.execute(f"SELECT {column} FROM {table}")
                        if key not in keys
                    ]
                    db.executemany(f"DELETE FROM {table} WHERE {column}=?", stale)
                self.matrix = np.stack([vectors[row[-1]] for row in self.rows])
        finally:
            db.close()
        # Immutable per-index features. Never retain student queries.
        fingerprint = snapshot(hashes)
        if (
            sidecar is None
            and folder.resolve() == (ROOT / "data/json_dataset").resolve()
        ):
            sidecar = ROOT / "data/verification.json"
        scope = {
            row[0]: (m.program, m.intake) for row, m in zip(self.rows, self.metadata)
        }
        self.notes, verification = load_notes(sidecar, fingerprint, scope)
        self.unverified = {
            (m.program, m.term)
            for m, (src, _, answer, _) in zip(self.metadata, self.rows)
            if m.load
            and credit_mismatch(answer)
            and not (src in self.notes and self.notes[src].action == "caution")
        }

        self.features = []
        for _, question, _, _ in self.rows:
            text = norm(question)
            self.features.append((text, frozenset(text.split())))
        manifest = json.loads((ROOT / "data/manifest.json").read_text())
        self.stats = {
            "verification": verification,
            "dataset": folder.relative_to(ROOT).as_posix()
            if folder.is_relative_to(ROOT)
            else "external",
            "sha256": fingerprint,
            "snapshot_match": fingerprint == manifest["sha256"]
            and len(paths) == manifest["files"],
            "version": manifest["version"]
            if fingerprint == manifest["sha256"]
            else "custom",
            "programs": sorted({m.program for m in self.metadata if m.program}),
            "files": len(paths),
            "pairs": len(self.rows),
            "changed": changed,
            "encoded": encoded,
            "reused": len(embeds) - encoded,
            "ms": round((time.perf_counter() - start) * 1000),
        }
        log("ingest", **self.stats)

    def search(self, question, program=None, intake=None, semester=None, stages=None):
        start = time.perf_counter()
        query = norm(question)
        terms = set(query.split())
        named = programs(query)
        degree = (program or "").upper()
        if len(named) > 1 or (named and degree and degree not in named):
            return []
        target = intent(query, degree)
        if semester and "this semester" in query:
            target = intent(
                query.replace("this semester", f"semester {semester}"), degree
            )
        if target.load and (target.program, target.term) in self.unverified:
            return []
        encoded = time.perf_counter()
        vector = self.encoder.encode(question)
        ranked = time.perf_counter()
        sims = self.matrix @ vector
        hits = []
        for (src, q, a, _), sim, (text, words), meta in zip(
            self.rows, sims, self.features, self.metadata
        ):
            if meta.program and target.program and meta.program != target.program:
                continue
            if meta.intake and meta.intake != intake:
                continue
            if target.term and meta.term and target.term != meta.term:
                continue
            if target.negative != meta.negative or target.codes != meta.codes:
                continue
            if target.load and not (
                meta.load and meta.term == target.term and meta.program
            ):
                continue
            common = len(terms & words)
            overlap = common / max(len(terms) + len(words) - common, 1)
            raw = round(0.78 * float(sim) + 0.22 * overlap, 5)
            exact = query == text
            hits.append(
                Hit(
                    src,
                    q,
                    a,
                    # A constrained (degree, term, total load) lookup is a key match.
                    # Preserve the unmodified hybrid score separately for diagnostics.
                    1.0 if exact or target.load else raw,
                    raw,
                    target.load,
                    meta.program,
                    self.notes.get(src),
                )
            )
        hits.sort(key=lambda h: (h.score, h.raw), reverse=True)
        if stages is not None:
            end = time.perf_counter()
            stages.update(
                normalize_ms=round((encoded - start) * 1000, 3),
                embedding_ms=round((ranked - encoded) * 1000, 3),
                rank_ms=round((end - ranked) * 1000, 3),
            )
        # Check every matching curriculum row before truncating the trace.
        return hits if target.load else hits[:5]
