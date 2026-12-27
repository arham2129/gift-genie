import asyncio
import os
from contextlib import asynccontextmanager
from pathlib import Path

import psycopg

from . import rag


@asynccontextmanager
async def database():
    async with (
        await psycopg.AsyncConnection.connect(
            os.environ["DATABASE_URL"], connect_timeout=5
        ) as conn,
        conn.cursor() as cur,
    ):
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
        data = [
            (
                doc,
                i,
                chunk,
                rag.embed(chunk),
                await asyncio.to_thread(rag.semantic, chunk),
            )
            for i, chunk in enumerate(rag.chunks(text))
        ]
        await c.executemany(
            "INSERT INTO passages VALUES (%s,%s,%s,%s::vector,%s::vector)", data
        )
        await c.execute(
            "UPDATE jobs SET state=%s WHERE id=%s", ("ready" if data else "failed", doc)
        )
        return True


async def retrieve(question, document=None):
    if not rag.tokens(question):
        return []
    vector = await asyncio.to_thread(rag.semantic, question)
    async with database() as c:
        await c.execute(
            """WITH dense AS (
          SELECT doc,pos,semantic <=> %s::vector dist FROM passages
          WHERE semantic IS NOT NULL AND %s::vector IS NOT NULL AND (%s::text IS NULL OR doc=%s)
          ORDER BY semantic <=> %s::vector LIMIT 20),
        lexical AS (
          SELECT doc,pos,ts_rank_cd(to_tsvector('english',body),q) score
          FROM passages, websearch_to_tsquery('english',%s) q
          WHERE to_tsvector('english',body) @@ q AND (%s::text IS NULL OR doc=%s)
          ORDER BY score DESC,doc,pos LIMIT 20),
        baseline AS (
          SELECT doc,pos,embedding <=> %s::vector dist FROM passages
          WHERE (%s::text IS NULL OR doc=%s) ORDER BY dist,doc,pos LIMIT 20),
        ranks AS (
          SELECT doc,pos,1.0/(60+row_number() OVER(ORDER BY dist,doc,pos)) r FROM dense UNION ALL
          SELECT doc,pos,1.0/(60+row_number() OVER(ORDER BY score DESC,doc,pos)) FROM lexical UNION ALL
          SELECT doc,pos,1.0/(60+row_number() OVER(ORDER BY dist,doc,pos)) FROM baseline WHERE dist<1)
        SELECT p.doc,j.title,p.pos,p.body,p.embedding <=> %s::vector,coalesce(1-d.dist,0)
        FROM (SELECT doc,pos,sum(r) total FROM ranks GROUP BY doc,pos) f
        JOIN passages p USING(doc,pos) JOIN jobs j ON j.id=p.doc LEFT JOIN dense d ON d.doc=p.doc AND d.pos=p.pos
        WHERE j.state='ready' ORDER BY total DESC,6 DESC,p.doc,p.pos LIMIT 5""",
            (
                vector,
                vector,
                document,
                document,
                vector,
                " OR ".join(sorted(rag.tokens(question))),
                document,
                document,
                rag.embed(question),
                document,
                document,
                rag.embed(question),
            ),
        )
        return await c.fetchall()


async def backfill():
    if not os.getenv("GIFT_MODEL"):
        return
    async with database() as c:
        await c.execute(
            "SELECT doc,pos,body FROM passages WHERE semantic IS NULL LIMIT 4 FOR UPDATE SKIP LOCKED"
        )
        for doc, pos, body in await c.fetchall():
            await c.execute(
                "UPDATE passages SET semantic=%s::vector WHERE doc=%s AND pos=%s",
                (await asyncio.to_thread(rag.semantic, body), doc, pos),
            )
