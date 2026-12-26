# GIFT Genie

A Flutter workspace for GIFT University students. Check the next class, find a passage in a campus guide or work out what grades you need this semester.

This independent demo uses example classes, notices and documents. It requires no university login or student records. FastAPI handles document search and questions. Grades stay on your device.

## Dashboard

Monday’s next class opens the timetable. Ask Genie searches campus documents, and the schedule below shows the rest of the day. Expand a notice to see what changed.

![Dashboard with the main campus building, next class, Genie and notices](docs/dashboard.png)

## Ask Genie

Choose a suggested question or enter your own. With the sample library loaded, asking “When does the library open on weekdays?” returns the passage below. The API also returns the document ID, chunk index and quote for verification.

![Suggested questions and line drawing of the main block](docs/questions.png)

![Library opening time and its source](docs/assistant.png)

## Weekly timetable

Choose a weekday to see class times and rooms. Friday shows the empty schedule.

![Monday classes with times and locations](docs/timetable.png)

## Announcements

Review the issuing office and expand or collapse each notice. These examples remain available when the document service is offline.

![Academic office, library and department notices](docs/announcements.png)

## Documents

Filter the indexed titles and open a result to read the full source.

![Searchable list of the four seeded guides](docs/documents.png)

## GPA planner

A student with a 3.00 GPA over 60 credits needs a 3.80 average over the remaining 20 credits to reach 3.20. Switch to Semester GPA to calculate a weighted average from individual courses.

![Target GPA calculation and position on the four-point scale](docs/gpa.png)

## Navigation and appearance

Use **Alt+1** through **Alt+6** in sidebar order. Collapse the sidebar for more room. On phones, **More** opens notices, documents and GPA planning. The appearance menu follows the system by default and offers light and dark overrides for the current session.

<img src="docs/mobile.png" alt="Mobile dashboard and bottom navigation" width="300">

![Dashboard in dark mode](docs/dark.png)

[Design decisions](DESIGN.md) · [Product scope](PRODUCT.md) · [Main block photograph from GIFT University](https://gift.edu.pk/images/facilities/banner-main-block.jpg) · [Inter font license](fonts/Inter-OFL.txt)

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

Use Flutter 3.29.3, Dart 3.7.2, Python 3.12 and PostgreSQL 16 with the vector extension. Install Docker Compose or provide a disposable PostgreSQL database. Run these commands in Bash from the repository root.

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

The screenshots show the compiled Flutter web client in Chrome with sample documents served by FastAPI. The local verification run used PGlite with pgvector and serialized database access. It did not exercise concurrent PostgreSQL workers. The app is a review build. Document reads are public. Use public material only. Before a campus deployment add institutional authentication, document permissions, retention controls, rate limits, monitoring and a real timetable feed. No hosted LLM, private PDFs, Firebase configuration or legacy admin login is bundled.
