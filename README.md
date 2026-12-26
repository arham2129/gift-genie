# GIFT Genie

A Flutter workspace for GIFT University students. Check the next class, find a passage in a campus guide or work out what grades you need this semester.

This independent demo uses example classes, notices and documents. It requires no university login or student records. FastAPI handles document search and questions. Grades stay on your device.

## Dashboard

Check Monday’s next class and the rest of the day’s schedule. Open **View timetable** for the week or **Ask Genie** to search campus documents. The appearance menu follows the system by default and offers light and dark modes.

<p align="center">
  <img src="docs/iphone/dashboard.png" width="300" alt="Mobile dashboard in light mode with the next class and Monday schedule">
  <img src="docs/iphone/dark.png" width="300" alt="The same dashboard in dark mode">
</p>

## Ask Genie

Choose a suggested question or type your own. Asking “When does the library open on weekdays?” returns a passage from the sample Library guide. The API also returns the document ID, chunk index and quote for verification.

<p align="center">
  <img src="docs/iphone/questions.png" width="300" alt="Genie with suggested questions about the library and registration">
  <img src="docs/iphone/assistant.png" width="300" alt="Genie answers that the library opens at 8 AM on weekdays and cites the Library guide">
</p>

## Weekly timetable and announcements

Open **Classes** to check times and rooms by weekday. Friday shows an empty schedule. Under **More → Announcements**, expand notices from individual offices. These examples remain available when the document service is offline.

<p align="center">
  <img src="docs/iphone/timetable.png" width="300" alt="Monday timetable with three classes and their rooms">
  <img src="docs/iphone/announcements.png" width="300" alt="Registration, library and room change announcements">
</p>

## Documents and GPA planner

Under **More → Documents**, filter the indexed titles and open a result to read the full source.

In **GPA planner**, a student with a 3.00 GPA over 60 credits needs a 3.80 average over the remaining 20 credits to reach 3.20. Switch to **Semester GPA** to calculate a weighted average from individual courses.

<p align="center">
  <img src="docs/iphone/documents.png" width="300" alt="Mobile library search and four sample documents">
  <img src="docs/iphone/gpa.png" width="300" alt="Target GPA planner with a required average of 3.80">
</p>

<details>
<summary>Navigation and screenshot details</summary>

On phones, **More** opens announcements, documents and GPA planning. On desktop, collapse the sidebar for more room or use **Alt+1** through **Alt+6** in sidebar order.

<p align="center">
  <img src="docs/iphone/more.png" width="300" alt="Mobile More menu with announcements, documents and GPA planner">
</p>

These are mobile web captures displayed in iPhone mockups. The device frame and status bar are illustrative.

</details>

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
