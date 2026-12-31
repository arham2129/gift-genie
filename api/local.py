"""Loopback-only advisor service independent of the optional PostgreSQL stack."""

import os
from contextlib import asynccontextmanager

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel, ConfigDict, Field

from app.advising import AdvisorService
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
        store = JsonIndex(MiniLM())
        app.state.service = AdvisorService(store, reader())
        app.state.info = {
            **store.stats,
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
    question: str = Field(min_length=2, max_length=350)


@app.get("/health")
def health():
    return app.state.info


@app.post("/api/advisor/ask")
def ask(query: Query):
    return app.state.service.answer(query.question)
