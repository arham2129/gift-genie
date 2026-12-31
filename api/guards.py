"""Process-local controls for the two loopback ASGI services."""

import os
from collections import deque
from time import monotonic

from fastapi import FastAPI, Request
from fastapi.exceptions import RequestValidationError
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse


def protect(app: FastAPI, *, maximum: int, limit: int = 60):
    origins = os.getenv(
        "GIFT_ORIGINS", "http://localhost:7357,http://127.0.0.1:7357"
    ).split(",")
    if any("*" in origin for origin in origins):
        raise ValueError("Specify exact browser origins")
    buckets: dict[str, deque[float]] = {}

    @app.exception_handler(RequestValidationError)
    async def invalid(request, exc):
        return JSONResponse({"detail": "Invalid input"}, 422)

    @app.middleware("http")
    async def guard(request: Request, call_next):
        host = request.client.host if request.client else "local"
        now = monotonic()
        if host not in buckets and len(buckets) >= 4096:
            for key in list(buckets):
                if now - buckets[key][-1] >= 60:
                    del buckets[key]
            if len(buckets) >= 4096:
                return JSONResponse(
                    {"detail": "Busy"}, 429, headers={"Retry-After": "60"}
                )
        recent = buckets.setdefault(host, deque())
        while recent and now - recent[0] >= 60:
            recent.popleft()
        if len(recent) >= limit:
            return JSONResponse(
                {"detail": "Try again shortly"}, 429, headers={"Retry-After": "60"}
            )
        recent.append(now)
        if request.method in {"POST", "PUT", "PATCH"}:
            length = request.headers.get("content-length", "")
            if (
                not length.isdecimal()
                or len(length) > 10
                or "transfer-encoding" in request.headers
            ):
                return JSONResponse({"detail": "Fixed length required"}, 411)
            if int(length) > maximum:
                return JSONResponse({"detail": "Request too large"}, 413)
        try:
            response = await call_next(request)
            response.headers["Cache-Control"] = "no-store"
            return response
        except Exception:  # noqa: BLE001 - redact all unhandled service errors at the HTTP boundary
            return JSONResponse({"detail": "Service unavailable"}, 500)

    app.add_middleware(
        CORSMiddleware,
        allow_origins=[o.strip() for o in origins if o.strip()],
        allow_methods=["GET", "POST", "PUT", "DELETE"],
        allow_headers=["Content-Type", "Authorization"],
    )
