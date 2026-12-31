import asyncio
import hashlib
import logging
import os
import secrets
import time
from contextlib import asynccontextmanager, suppress

from fastapi import FastAPI, Header, HTTPException
from pydantic import BaseModel, ConfigDict, Field

from api.guards import protect

from . import rag, store, student, university

log = logging.getLogger("uvicorn.error")


class Strict(BaseModel):
    model_config = ConfigDict(extra="forbid", strict=True, str_strip_whitespace=True)


class Question(Strict):
    context: str = Field(default="", max_length=500)
    document: str | None = Field(default=None, max_length=100)
    question: str = Field(min_length=2, max_length=500, pattern=r"^[^\x00]+$")


class Document(Strict):
    title: str = Field(min_length=1, max_length=120, pattern=r"^[^\x00]+$")
    text: str = Field(min_length=1, max_length=50000, pattern=r"^[^\x00]+$")


async def worker():
    tick = 0.0
    while True:
        try:
            if time.monotonic() >= tick:
                tick = time.monotonic() + 10
                await student.deliver()
                await store.backfill()
            if not await store.process():
                await asyncio.sleep(0.5)
        except Exception as exc:  # noqa: BLE001 - keep the ingestion worker alive
            log.error("ingest_failure type=%s", type(exc).__name__)
            await asyncio.sleep(2)


@asynccontextmanager
async def lifespan(app):
    await store.initialize()
    task = asyncio.create_task(worker())
    try:
        yield
    finally:
        task.cancel()
        with suppress(asyncio.CancelledError):
            await task


app = FastAPI(title="GIFT Genie", lifespan=lifespan)
protect(app, maximum=8_388_608, limit=180)
app.include_router(student.router)
app.include_router(university.router)


@app.middleware("http")
async def observe(request, call_next):
    start = time.monotonic()
    rid = secrets.token_hex(8)
    status = 500
    try:
        response = await call_next(request)
        status = response.status_code
        response.headers["X-Request-ID"] = rid
        return response
    finally:
        log.info(
            "id=%s route=%s status=%d ms=%.1f",
            rid,
            getattr(request.scope.get("route"), "path", "unknown"),
            status,
            (time.monotonic() - start) * 1000,
        )


@app.get("/health")
async def health():
    async with store.database() as c:
        await c.execute("SELECT state,count(*) FROM jobs GROUP BY state")
        return {"jobs": dict(await c.fetchall())}


@app.post("/documents", status_code=202)
async def ingest(document: Document, authorization: str = Header(default="")):
    key = os.environ.get("INGEST_TOKEN")
    if not key or not secrets.compare_digest(
        authorization.encode(), ("Bearer " + key).encode()
    ):
        raise HTTPException(403)
    uid = hashlib.sha256(document.model_dump_json().encode()).hexdigest()
    async with store.database() as c:
        await c.execute(
            "INSERT INTO jobs(id,title,body) VALUES (%s,%s,%s) ON CONFLICT DO NOTHING",
            (uid, document.title, document.text),
        )
    return {"id": uid}


@app.get("/documents")
async def catalog():
    async with store.database() as c:
        await c.execute(
            "SELECT id,title FROM jobs WHERE state='ready' ORDER BY title,id"
        )
        return [{"id": i, "title": t} for i, t in await c.fetchall()]


@app.get("/documents/{uid}")
async def read(uid: str):
    async with store.database() as c:
        await c.execute("SELECT title,state,body FROM jobs WHERE id=%s", (uid,))
        row = await c.fetchone()
        if not row:
            raise HTTPException(404)
        return {
            "title": row[0],
            "state": row[1],
            "text": row[2] if row[1] == "ready" else "",
        }


@app.post("/ask")
async def ask(query: Question):
    question = query.question
    if query.context and set(question.lower().split()) & {
        "it",
        "that",
        "they",
        "those",
        "there",
        "and",
        "its",
    }:
        question += " " + query.context
    rows = await store.retrieve(question, query.document)
    return {"success": True, "data": rag.answer(question, rows)}


@app.get("/search")
async def search(q: str):
    if not 1 <= len(q.strip()) <= 350 or "\x00" in q:
        raise HTTPException(422, "Invalid search")
    async with store.database() as c:
        await c.execute(
            """SELECT DISTINCT ON (p.doc) p.doc,j.title,p.body,p.pos FROM passages p
        JOIN jobs j ON j.id=p.doc WHERE j.state='ready' AND
        (position(lower(%s) in lower(j.title))>0 OR to_tsvector('english',p.body) @@ plainto_tsquery('english',%s))
        ORDER BY p.doc,ts_rank(to_tsvector('english',p.body),plainto_tsquery('english',%s)) DESC,p.pos LIMIT 50""",
            (q, q, q),
        )
        return [
            {"id": d, "title": t, "quote": b, "chunk": i}
            for d, t, b, i in await c.fetchall()
        ]
