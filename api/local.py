"""Loopback-only advisor service independent of the optional PostgreSQL stack."""

import os
import time
from contextlib import asynccontextmanager

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel, ConfigDict, Field

from app.advising import CUTOFF, MARGIN, AdvisorService
from rag.index import JsonIndex, MiniLM, log
from rag.reader import reader


def _watch_launcher():
    """Request Uvicorn's normal shutdown on Stop or loss of the parent pipe."""
    import signal
    import sys

    if sys.stdin.readline().strip() in ("stop", ""):
        signal.raise_signal(signal.SIGINT)


@asynccontextmanager
async def lifespan(app):
    try:
        start = time.perf_counter()
        encoder = MiniLM()
        ready = time.perf_counter()
        store = JsonIndex(encoder)
        indexed = time.perf_counter()
        app.state.service = AdvisorService(store, reader())
        app.state.info = {
            **store.stats,
            "encoder": "MiniLM ONNX",
            "ranking": "hybrid + structured curriculum lookup",
            "encoder_version": str(encoder.version),
            "cutoff": CUTOFF,
            "margin": MARGIN,
            "startup_ms": {
                "encoder": round(1000 * (ready - start)),
                "index": round(1000 * (indexed - ready)),
                "reader": round(1000 * (time.perf_counter() - indexed)),
            },
            "reader": "qwen" if app.state.service.reader else "extractive",
        }
        log("ready", **app.state.info)
        if os.getenv("GIFT_LAUNCHER_PIPE") == "1":
            from threading import Thread

            Thread(target=_watch_launcher, daemon=True).start()
    except Exception as error:
        log("startup_failure", error=type(error).__name__)
        raise
    yield


app = FastAPI(title="Gift Genie local advisor", lifespan=lifespan)
app.add_middleware(
    CORSMiddleware,
    allow_origins=["http://localhost:7357", "http://127.0.0.1:7357"],
    allow_methods=["POST"],
    allow_headers=["Content-Type"],
)


class Query(BaseModel):
    model_config = ConfigDict(str_strip_whitespace=True, extra="forbid")
    program: str | None = Field(None, max_length=60)
    intake: str | None = Field(None, max_length=40)
    semester: int | None = Field(None, ge=1, le=16)
    question: str = Field(min_length=2, max_length=350)


@app.get("/health")
def health():
    return app.state.info


@app.post("/api/advisor/ask")
def ask(query: Query):
    return app.state.service.answer(**query.model_dump())
