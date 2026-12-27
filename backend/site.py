"""Serve the web build on the same origin as the API."""

from fastapi import FastAPI
from fastapi.staticfiles import StaticFiles

from .main import app as api
from .main import lifespan

app = FastAPI(lifespan=lifespan, docs_url=None, redoc_url=None, openapi_url=None)
app.mount("/api", api)
app.mount("/", StaticFiles(directory="build/web", html=True))
