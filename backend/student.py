"""Owner-scoped offline snapshots. A revision covers the whole workspace."""

import asyncio
import hashlib
import secrets
import time
from datetime import datetime, timedelta, timezone
from typing import Literal

from argon2 import PasswordHasher
from argon2.exceptions import VerifyMismatchError
from fastapi import APIRouter, Depends, Header, HTTPException, Request
from psycopg.types.json import Jsonb
from pydantic import BaseModel, ConfigDict, Field

from . import store

router = APIRouter()
ph = PasswordHasher()
slots = asyncio.Semaphore(2)
attempts: dict[str, list[float]] = {}
dummy = ph.hash(secrets.token_hex(16))
PKT = timezone(timedelta(hours=5))


class Credentials(BaseModel):
    model_config = ConfigDict(extra="forbid", strict=True)
    handle: str = Field(pattern=r"^[a-z0-9_]{3,32}$")
    password: str = Field(min_length=10, max_length=128)


def digest(token):
    return hashlib.sha256(token.encode()).hexdigest()


@router.post("/account/{action}")
async def account(
    action: Literal["register", "login"], body: Credentials, request: Request
):
    ip = request.client.host if request.client else "local"
    now = time.monotonic()
    recent = [t for t in attempts.get(ip, []) if now - t < 60]
    if len(recent) >= 15:
        raise HTTPException(429, "Please wait a minute.")
    attempts[ip] = recent + [now]
    async with slots:
        async with store.database() as c:
            await c.execute(
                "SELECT password_hash FROM students WHERE handle=%s", (body.handle,)
            )
            row = await c.fetchone()
        if action == "login":
            try:
                await asyncio.to_thread(
                    ph.verify, row[0] if row else dummy, body.password
                )
            except VerifyMismatchError:
                raise HTTPException(401, "Check username and password.")
            if not row:
                raise HTTPException(401)
        else:
            hashed = await asyncio.to_thread(ph.hash, body.password)
        token = secrets.token_urlsafe(32)
        async with store.database() as c:
            if action == "register":
                await c.execute(
                    "INSERT INTO students(handle,password_hash) VALUES(%s,%s) ON CONFLICT DO NOTHING",
                    (body.handle, hashed),
                )
                if not c.rowcount:
                    raise HTTPException(409, "Choose another username.")
            await c.execute("DELETE FROM sessions WHERE expires<=now()")
            await c.execute(
                "INSERT INTO sessions VALUES(%s,%s,now()+interval '8 hours')",
                (digest(token), body.handle),
            )
        return {"token": token}


async def identity(authorization: str = Header(default="")):
    key = digest(authorization.removeprefix("Bearer "))
    async with store.database() as c:
        await c.execute(
            "SELECT owner FROM sessions WHERE digest=%s AND expires>now()", (key,)
        )
        row = await c.fetchone()
    if not row:
        raise HTTPException(401, "Sign in again.")
    return row[0]


owner = Depends(identity)


@router.post("/logout")
async def logout(user=owner, authorization: str = Header(default="")):
    async with store.database() as c:
        await c.execute(
            "DELETE FROM sessions WHERE owner=%s AND digest=%s",
            (user, digest(authorization.removeprefix("Bearer "))),
        )
    return {}


@router.get("/sessions")
async def active_sessions(user=owner):
    async with store.database() as c:
        await c.execute(
            "SELECT count(*) FROM sessions WHERE owner=%s AND expires>now()", (user,)
        )
        return {"active": (await c.fetchone())[0]}


@router.post("/sessions/revoke-others")
async def revoke_others(user=owner, authorization: str = Header(default="")):
    async with store.database() as c:
        await c.execute(
            "DELETE FROM sessions WHERE owner=%s AND digest<>%s",
            (user, digest(authorization.removeprefix("Bearer "))),
        )
    return {}


class Entry(BaseModel):
    model_config = ConfigDict(extra="forbid", strict=True)
    kind: Literal[
        "class",
        "task",
        "mark",
        "grade",
        "bookmark",
        "chat",
        "read",
        "profile",
        "feedback",
    ]
    id: str = Field(min_length=1, max_length=160)
    title: str = Field(min_length=1, max_length=500)
    detail: str = Field(default="", max_length=5000)
    day: int = Field(default=0, ge=0, le=6)
    start: int = Field(default=0, ge=0, lt=1440)
    end: int = Field(default=0, ge=0, le=1440)
    due: int = Field(default=0, ge=0, le=4102444800000)
    done: bool = False
    value: float = Field(default=0, ge=0, le=100)
    credits: int = Field(default=0, ge=0, le=500)


class Snapshot(BaseModel):
    model_config = ConfigDict(extra="forbid", strict=True)
    revision: int = Field(ge=0)
    operation: str = Field(min_length=8, max_length=100)
    entries: list[Entry] = Field(max_length=1000)


def derive(entries):
    ids = set()
    intervals: dict[int, list[tuple[int, int]]] = {}
    marks: dict[str, list[int]] = {}
    points = credits = 0.0
    for e in entries:
        if e.id in ids:
            raise HTTPException(422, "Duplicate entry.")
        ids.add(e.id)
        if e.kind == "class":
            if "value" in e.model_fields_set and not 1 <= e.value <= 99:
                raise HTTPException(422, "Invalid target")
            spans = intervals.setdefault(e.day, [])
            if e.end <= e.start or any(e.start < b and e.end > a for a, b in spans):
                raise HTTPException(409, "Overlapping classes.")
            spans.append((e.start, e.end))
        if e.kind == "task" and not e.due:
            raise HTTPException(422, "Missing due time")
        if e.kind == "grade":
            if e.value > 4 or not e.credits:
                raise HTTPException(422, "Invalid grade.")
            points += e.value * e.credits
            credits += e.credits
        if e.kind == "mark" and e.detail in ("Present", "Absent"):
            stat = marks.setdefault(e.title, [0, 0])
            stat[0] += int(e.detail == "Present")
            stat[1] += 1
    return {
        "cgpa": round(points / credits, 2) if credits else None,
        "attendance": marks,
    }


@router.get("/workspace")
async def read_workspace(user=owner):
    async with store.database() as c:
        await c.execute(
            "SELECT revision,snapshot FROM students WHERE handle=%s", (user,)
        )
        rev, data = await c.fetchone()
        await c.execute(
            "SELECT key,title FROM reminders WHERE owner=%s AND delivered IS NOT NULL ORDER BY delivered DESC LIMIT 80",
            (user,),
        )
        return {
            "revision": rev,
            "entries": data.get("entries", []),
            "alerts": [{"id": k, "title": t} for k, t in await c.fetchall()],
        }


@router.post("/workspace")
async def write_workspace(body: Snapshot, user=owner):
    stats = derive(body.entries)
    data = {
        "entries": [
            e.model_dump(exclude_unset=True)
            | (
                {"day": e.day, "start": e.start}
                if e.kind == "class"
                else {"value": e.value}
                if e.kind in ("grade", "profile")
                else {}
            )
            for e in body.entries
        ]
    }
    async with store.database() as c:
        await c.execute(
            "SELECT revision,last_write FROM students WHERE handle=%s FOR UPDATE",
            (user,),
        )
        rev, op = await c.fetchone()
        if op == body.operation:
            return {"revision": rev, **stats}
        if rev != body.revision:
            raise HTTPException(409, "Workspace changed on another device.")
        await c.execute(
            "UPDATE students SET revision=revision+1,last_write=%s,snapshot=%s WHERE handle=%s",
            (body.operation, Jsonb(data), user),
        )
        await c.execute(
            "DELETE FROM reminders WHERE owner=%s AND delivered IS NULL", (user,)
        )
        now = datetime.now(PKT)
        lead = next((int(e.value) for e in body.entries if e.kind == "profile"), 30)
        for e in body.entries:
            if e.done or lead == 0:
                continue
            if e.kind == "task" and e.due:
                times = [datetime.fromtimestamp(e.due / 1000, PKT)]
            elif e.kind == "class":
                start = now.replace(
                    hour=e.start // 60, minute=e.start % 60, second=0, microsecond=0
                ) + timedelta(days=(e.day - now.weekday()) % 7)
                times = [start + timedelta(weeks=i) for i in range(2)]
            else:
                continue
            for at in times:
                if at < now:
                    continue
                await c.execute(
                    "INSERT INTO reminders(owner,key,title,due) VALUES(%s,%s,%s,%s) ON CONFLICT DO NOTHING",
                    (
                        user,
                        digest(f"{e.id}/{at}"),
                        f"{e.title} · {at:%a %d %b, %H:%M}",
                        at - timedelta(minutes=lead),
                    ),
                )
    return {"revision": rev + 1, **stats}


async def deliver():
    async with store.database() as c:
        await c.execute("""UPDATE reminders SET delivered=now() WHERE (owner,key) IN
        (SELECT owner,key FROM reminders WHERE delivered IS NULL AND due<=now() ORDER BY due LIMIT 100 FOR UPDATE SKIP LOCKED)""")


@router.get("/places")
async def places(q: str = ""):
    async with store.database() as c:
        await c.execute(
            """SELECT name,location,detail FROM places WHERE position(lower(%s) in lower(name||' '||location||' '||detail))>0 ORDER BY name LIMIT 100""",
            (q,),
        )
        return [{"title": n, "detail": l, "info": d} for n, l, d in await c.fetchall()]
