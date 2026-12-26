# GIFT Genie

A Flutter student dashboard with a citation-grounded campus assistant, weekly timetable, notices, searchable documents and credit-weighted GPA tools.

This development branch is a separate implementation of the student experience. It uses the original project's library photograph. The semester, announcements and seed documents are illustrative. The library and question interface read from a working FastAPI service. No student records or university credentials are required.

## Dashboard

The next class leads directly to the schedule. Five actions reflow by available width. Above 960 logical pixels, a persistent sidebar replaces the drawer. Use Alt+1 through Alt+6 in sidebar order, or Tab and Enter. The page transition honors reduced motion.

![Dashboard showing the next class, tool shortcuts and campus notices](docs/dashboard.png)

[Phone layout](docs/mobile.png) · [Design decisions](DESIGN.md) · [Product scope](PRODUCT.md)

## AI assistant

Ask “When does the library open on weekdays?” after loading the demo documents. The answer is an exact passage with its source title. The API includes the document ID, chunk index and quote so callers can verify the evidence.

![Question answered from the library guide](docs/assistant.png)

## Timetable and announcements

Select a weekday to see its classes. Friday illustrates an empty schedule. Expand notices for room changes and academic updates. These views use local examples, independent of the document service.

![Timetable with weekday selection](docs/timetable.png)
![Campus announcements with the issuing offices](docs/announcements.png)

## Documents and GPA

Search the titles of indexed documents, then open one to read the text. The GPA planner calculates a required average or a credit-weighted semester result. Calculations run on the device and do not submit grades.

![Searchable document list](docs/documents.png)
![Target GPA example with earned and remaining credits](docs/gpa.png)

## Architecture

```mermaid
flowchart LR
  Student --> UI[Flutter]
  UI --> Local[Semester examples and GPA math]
  UI -->|GET documents| API[FastAPI]
  UI -->|POST ask| API
  Editor -->|Bearer token + POST documents| API
  API --> Jobs[(PostgreSQL jobs)]
  Jobs -->|SKIP LOCKED| Worker[Async worker]
  Worker -->|Chunks and features| Index[(pgvector)]
  API -->|Cosine search| Index
  Index --> Evidence[Extractive answer and citation]
  Evidence --> UI
```

## Run locally

Tested with Flutter 3.29.3, Dart 3.7.2, Python 3.12 and PostgreSQL 16 with the vector extension. Install Docker Compose or provide a disposable PostgreSQL database. Run these commands in Bash from the repository root.

```bash
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
export POSTGRES_PASSWORD=$(python -c 'import secrets; print(secrets.token_hex(18))')
export INGEST_TOKEN=$(python -c 'import secrets; print(secrets.token_hex(32))')
export DATABASE_URL="postgresql://postgres:${POSTGRES_PASSWORD}@127.0.0.1:55433/postgres"
docker compose up -d --wait
flutter pub get
flutter build web --no-web-resources-cdn --no-tree-shake-icons
python -m uvicorn backend.site:app --host 127.0.0.1 --port 8000 &
SERVER_PID=$!
# Wait for “Application startup complete” before running the seed.
python -m backend.seed
```

Visit [the dashboard](http://127.0.0.1:8000) and [API explorer](http://127.0.0.1:8000/api/docs). Keep the generated credentials in a secure local store for subsequent sessions with the same database volume. Stop with `kill "$SERVER_PID"` and `docker compose down`. To run the API alone use `python -m uvicorn backend.main:app` with no /api prefix. For Android supply a reachable HTTPS endpoint via `flutter run --dart-define=GIFT_API_URL=https://your-host.example/api`. Android requires a configured Flutter Android toolchain.

## API and retrieval

| Route under /api | Behavior |
| --- | --- |
| POST /documents | Bearer INGEST_TOKEN required. JSON title (1–120 chars), text (1–50,000). Returns 202 and a content-derived job ID. |
| GET /documents/{id} | Poll state. Only ready jobs include their body. |
| GET /documents | Ready document IDs and titles. |
| POST /ask | JSON question (2–500 chars). Returns success and data with answer and citations. |
| GET /health | Database round trip and job counts by state. |

Unknown request fields fail validation. Identical normalized title and text produce the same SHA-256 key. A changed document creates a separate edition. The worker locks one queue row per transaction, splits lines into windows of up to 100 words with an 85-word stride, inserts passages and marks the job ready atomically. Empty vocabulary yields a failed job. A database exception rolls back the claim for retry. Logs include route, status, elapsed milliseconds and a request ID returned as X-Request-ID.

Retrieval uses a deterministic 512-bin feature hash of lowercase terms. PostgreSQL ranks candidates by cosine distance. The answer generator selects the first of five with actual word overlap and distance at most 0.68, or abstains. This extractive baseline needs no model API key. It can miss synonyms or choose a weak match. Evaluate thresholds on approved source material before relying on answers.

## Verification and boundaries

```bash
dart analyze
flutter test
# Use a disposable DATABASE_URL with vector available. This inserts a sample guide.
python -m unittest backend.test_api
```

The browser captures use the compiled Flutter web client with sample documents served by the API. The app is a review build. Document reads are public. Use public material only. Before a campus deployment add institutional authentication, document permissions, retention controls, rate limits, monitoring and a real timetable feed. No hosted LLM, private PDFs, Firebase configuration or legacy admin login is bundled.
