import asyncio
import hashlib
import logging
import os
import secrets
import time
from contextlib import asynccontextmanager, suppress
from fastapi import FastAPI, Header, HTTPException
from pydantic import BaseModel, ConfigDict, Field
from . import rag, store

log = logging.getLogger("uvicorn.error")


class Strict(BaseModel):
    model_config = ConfigDict(extra='forbid', strict=True, str_strip_whitespace=True)


class Question(Strict):
    question: str = Field(min_length=2, max_length=500, pattern=r'^[^\x00]+$')


class Document(Strict):
    title: str = Field(min_length=1, max_length=120, pattern=r'^[^\x00]+$')
    text: str = Field(min_length=1, max_length=50000, pattern=r'^[^\x00]+$')


async def worker():
    while True:
        try:
            if not await store.process():
                await asyncio.sleep(.5)
        except Exception as exc:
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


app = FastAPI(title='GIFT Genie', lifespan=lifespan)


@app.middleware("http")
async def observe(request, call_next):
    start = time.monotonic()
    rid = secrets.token_hex(8)
    status = 500
    try:
        response = await call_next(request)
        status = response.status_code
        response.headers['X-Request-ID'] = rid
        return response
    finally:
        log.info("id=%s route=%s status=%d ms=%.1f", rid,
                 getattr(request.scope.get('route'), 'path', 'unknown'),
                 status, (time.monotonic()-start)*1000)


@app.get('/health')
async def health():
    async with store.database() as c:
        await c.execute("SELECT state,count(*) FROM jobs GROUP BY state")
        return {'jobs': dict(await c.fetchall())}


@app.post('/documents', status_code=202)
async def ingest(document: Document, authorization: str = Header(default='')):
    key = os.environ.get('INGEST_TOKEN')
    if not key or not secrets.compare_digest(authorization.encode(), ('Bearer '+key).encode()):
        raise HTTPException(403)
    uid = hashlib.sha256(document.model_dump_json().encode()).hexdigest()
    async with store.database() as c:
        await c.execute('INSERT INTO jobs(id,title,body) VALUES (%s,%s,%s) ON CONFLICT DO NOTHING',
                        (uid, document.title, document.text))
    return {'id': uid}


@app.get('/documents')
async def catalog():
    async with store.database() as c:
        await c.execute("SELECT id,title FROM jobs WHERE state='ready' ORDER BY title,id")
        return [{'id': i, 'title': t} for i,t in await c.fetchall()]


@app.get('/documents/{uid}')
async def read(uid: str):
    async with store.database() as c:
        await c.execute('SELECT title,state,body FROM jobs WHERE id=%s', (uid,))
        row = await c.fetchone()
        if not row:
            raise HTTPException(404)
        return {'title':row[0], 'state':row[1], 'text':row[2] if row[1]=='ready' else ''}


@app.post('/ask')
async def ask(query: Question):
    rows = await store.retrieve(query.question)
    return {'success':True, 'data':rag.answer(query.question, rows)}
