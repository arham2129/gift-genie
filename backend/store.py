import os
from pathlib import Path
from contextlib import asynccontextmanager
import psycopg
from . import rag


@asynccontextmanager
async def database():
    async with await psycopg.AsyncConnection.connect(os.environ['DATABASE_URL'], connect_timeout=5) as conn:
        async with conn.cursor() as cur:
            yield cur


async def initialize():
    async with database() as c:
        await c.execute(Path(__file__).with_name("schema.sql").read_text())


async def process():
    async with database() as c:
        await c.execute("""SELECT id,body FROM jobs WHERE state='queued'
                         ORDER BY created LIMIT 1 FOR UPDATE SKIP LOCKED""")
        row = await c.fetchone()
        if not row:
            return False
        doc, text = row
        data = [(doc, i, chunk, rag.embed(chunk)) for i, chunk in enumerate(rag.chunks(text))]
        await c.executemany("INSERT INTO passages VALUES (%s,%s,%s,%s::vector)", data)
        await c.execute("UPDATE jobs SET state=%s WHERE id=%s", ('ready' if data else 'failed', doc))
        return True


async def retrieve(question):
    if not rag.tokens(question):
        return []
    async with database() as c:
        await c.execute("""SELECT doc,title,pos,p.body,embedding <=> %s::vector AS distance
          FROM passages p JOIN jobs j ON p.doc=j.id WHERE state='ready'
          ORDER BY distance,doc,pos LIMIT 5""", (rag.embed(question),))
        return await c.fetchall()
