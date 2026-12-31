# Development guide

[Android setup](android-demo.md) · [Project overview](../README.md)

## Run locally

Use Flutter 3.29.3, Dart 3.7.2, Python 3.12 and PostgreSQL 16 with the vector extension. Install Docker Compose or provide a disposable PostgreSQL database. Run these commands in Bash from the repository root.

```bash
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements/base.txt
export POSTGRES_PASSWORD=$(python -c 'import secrets; print(secrets.token_hex(18))')
export INGEST_TOKEN=$(python -c 'import secrets; print(secrets.token_hex(32))')
export DATABASE_URL="postgresql://postgres:${POSTGRES_PASSWORD}@127.0.0.1:55433/postgres"
docker compose up -d --wait
flutter pub get
flutter build web --no-web-resources-cdn --no-tree-shake-icons
python -m uvicorn backend.site:app --no-access-log --host 127.0.0.1 --port 8000 &
SERVER_PID=$!
# Wait for “Application startup complete” before running the seed.
python -m backend.seed
```

Visit [the dashboard](http://127.0.0.1:8000) and [API explorer](http://127.0.0.1:8000/api/docs). Keep the generated credentials in a secure local store for subsequent sessions with the same database volume. Stop with `kill "$SERVER_PID"` and `docker compose down`. To run the API alone use `python -m uvicorn backend.main:app --no-access-log` with no /api prefix. For Android supply a reachable HTTPS endpoint via `flutter run --flavor standard --dart-define=GIFT_API_URL=https://your-host.example/api`. Android requires a configured Flutter Android toolchain.

### Optional local semantic search

Before starting the server, install `pip install -r requirements/semantic.txt`. Put [tokenizer.json](https://huggingface.co/Xenova/all-MiniLM-L6-v2/blob/main/tokenizer.json) and [model_quantized.onnx](https://huggingface.co/Xenova/all-MiniLM-L6-v2/blob/main/onnx/model_quantized.onnx) in a directory outside the repository. Rename the latter to `model.onnx` and export `GIFT_MODEL` with that directory’s absolute path. The worker backfills missing 384-dimensional embeddings. Leave the variable unset for lexical and hashed retrieval.

## API guide

| Route under /api | Behavior |
| --- | --- |
| POST /account/register or /account/login | Username and password in exchange for an eight-hour bearer session |
| GET /sessions, POST /sessions/revoke-others, POST /logout | Count active sessions, revoke other devices or sign out |
| GET or POST /workspace | Authenticated snapshot, pending reminders and revision checks |
| GET /places?q= | Search the sample directory |
| GET /search?q= | Search indexed passages and titles |
| POST /documents | Requires bearer INGEST_TOKEN. Accepts title and text, returns a content-derived job ID |
| GET /documents or /documents/{id} | List ready documents or check an ingestion job |
| POST /ask | Question with optional previous context and document ID |
| GET /health | Database job counts |

## Reproduce the checks

```bash
dart analyze
flutter test
pip install ruff mypy
ruff check backend
mypy --check-untyped-defs --ignore-missing-imports backend
# Only use disposable databases. The checks insert documents and test accounts.
python -m unittest backend.test_api
# Run against the four seeded guides after indexing completes.
TEST_API=http://127.0.0.1:8000/api/ python -m backend.check_demo
```

On the ten [demo questions](../backend/check_demo.py) with MiniLM enabled, the first citation or abstention matched the expected outcome **10/10** times. The hashed baseline matched **5/10**. Two probes asked about absent information. This small fixture checks regressions and cannot predict campus-wide accuracy.
