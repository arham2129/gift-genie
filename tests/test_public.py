from fastapi import FastAPI
from fastapi.testclient import TestClient

from api.guards import protect
from api.local import Query
from scripts.check_public import check, guide


def test_public():
    data = guide()
    assert check(data) == []
    data["records"].extend([{}, dict(data["records"][0], answer="Conflicting answer")])
    assert len(check(data)) == 3


def test_guard():
    app = FastAPI()
    protect(app, maximum=4096, limit=3)

    @app.post("/")
    def fail(body: Query):
        raise RuntimeError(body.question)

    with TestClient(app) as client:
        response = client.post("/", json={"question": "private", "semester": True})
        assert response.status_code == 422 and "private" not in response.text
        assert client.post("/", json={"question": "x" * 5000}).status_code == 413
        response = client.post("/", json={"question": "private"})
        assert response.status_code == 500 and "private" not in response.text
        assert client.post("/", json={}).status_code == 429
