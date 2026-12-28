# GIFT Genie

A Flutter planner for GIFT University students. Check where to go next, keep track of coursework and verify an answer against the campus guide it came from.

**Independent demo.** The timetable, rooms, notices, grades and documents shown here are examples. Use guest mode to explore without creating an account. Never enter university credentials.

## Install on Android

Choose one APK from the [Android v2.0.0 release](https://github.com/arham2129/gift-genie/releases/tag/v2.0.0). Both editions can be installed side by side on Android 5.0 or newer.

| Edition | Best for |
| --- | --- |
| [Demo APK](https://github.com/arham2129/gift-genie/releases/download/v2.0.0/Gift-Genie-Demo.apk) | Presentations without Wi-Fi. Includes a populated student workspace and four searchable guides with source citations. |
| [Standard APK](https://github.com/arham2129/gift-genie/releases/download/v2.0.0/Gift-Genie-Standard.apk) | Your own local planner. Connect a compatible HTTPS backend to sign in and sync. |

1. Download the APK on your phone or transfer it by USB. These demonstration builds use a debug signing certificate. Verify the file against the [SHA-256 checksums](https://github.com/arham2129/gift-genie/releases/download/v2.0.0/Gift-Genie-SHA256.txt) before installing. On Windows, run `Get-FileHash .\Gift-Genie-Demo.apk -Algorithm SHA256` in the download folder, substituting the Standard filename if needed.
2. Open the APK in **Files → Downloads**. If Android asks for permission, allow this source to install apps, tap **Install**, then turn that permission off again.
3. Open **GIFT Genie Demo** or **GIFT Genie**. Neither edition requires an account to start.

**For a presentation**, open **More → Profile → Reset demo data** to regenerate dates and deadlines. This replaces your demo edits. Tap **Genie** and try the library-hours question in airplane mode. Offline answers use local term matching.

**For account sync**, open **More → Profile → Connect to a server** in Standard. Enter a trusted HTTPS base URL including the API prefix, such as `https://your-host.example/api`. Leave it blank to use local guides.

See the [Android build and rehearsal guide](docs/android-demo.md) for developer setup and a walkthrough.

## The next class and the next deadline

Add a weekly class to replace the example week. The dashboard orders upcoming classes by Pakistan time and shows the first two unfinished assignments. Switch between system, light and dark appearance from the top bar.

<p align="center">
  <img src="docs/iphone/dashboard.png" width="300" alt="Next class, Ask Genie and upcoming deadlines">
  <img src="docs/iphone/dark.png" width="300" alt="Dark dashboard showing the same class and tasks">
</p>

## Plan the week

**Classes** supports all seven days and checks for overlapping sessions. Tap a class to edit it. In **More → Assignments**, add a course and due time, filter overdue items and check off finished work.

<p align="center">
  <img src="docs/iphone/timetable.png" width="300" alt="Weekly classes with start times and rooms">
  <img src="docs/iphone/assignments.png" width="300" alt="Pending assignments sorted by deadline">
</p>

## Ask Genie and check its sources

Try “When does the library open on weekdays?” with the seeded guides. Open the cited document, narrow the next question to that source or revisit a recent question. Genie extracts a passage and declines when no candidate meets its evidence threshold.

<p align="center">
  <img src="docs/iphone/questions.png" width="300" alt="Suggested questions for the document library">
  <img src="docs/iphone/assistant.png" width="300" alt="Opening time with a link to the Library guide">
</p>

## Attendance and GPA

Record one attendance status per course and date. Cancelled and excused sessions do not count. Adjust the personal target to see how many absences you can afford or how many consecutive sessions you need to attend.

The GPA planner estimates the average needed to reach a target and calculates a semester GPA from course credits. Save semester results to track a credit-weighted CGPA. Signed-in users sync saved results to their account.

<p align="center">
  <img src="docs/iphone/attendance.png" width="300" alt="Self-reported attendance and personal target">
  <img src="docs/iphone/gpa.png" width="300" alt="Required average and saved semester history">
</p>

## Find a guide or a room

Search document titles and passage text, bookmark a guide and reopen the cached text after a successful download. Campus finder filters the example directory by room, course, building or facility. Confirm actual locations with the university.

<p align="center">
  <img src="docs/iphone/documents.png" width="300" alt="Document search with bookmark controls">
  <img src="docs/iphone/campus.png" width="300" alt="Example rooms and facilities in the campus directory">
</p>

## Reminders and notices

The bell opens in-app reminders. Set the lead time in **Profile** or enter zero to disable new reminders. Tap an item to mark it read. Campus announcements are separate local examples.

<p align="center">
  <img src="docs/iphone/notifications.png" width="300" alt="Upcoming assignment reminder">
  <img src="docs/iphone/announcements.png" width="300" alt="Expandable announcements from campus offices">
</p>

## Guest mode and account sync

Guest work stays on this device. **More → Profile** opens a separate account workspace. Use a unique username and a new password. Signed-in edits are cached locally and retried every minute while the app is open. Use **Sync now** to retry immediately. A stale revision pauses uploads. Review local changes before discarding them in favor of the server copy.

<p align="center">
  <img src="docs/iphone/more.png" width="300" alt="Mobile menu for planning, campus tools and profile">
  <img src="docs/iphone/profile.png" width="300" alt="Guest profile and optional account sign-in">
</p>

Desktop shortcuts follow sidebar order with **Alt+1–9**, **Alt+0** for notifications and **Alt+P** for profile.

[Design decisions](DESIGN.md) · [Product scope](PRODUCT.md) · [Main block photograph from GIFT University](https://gift.edu.pk/images/facilities/banner-main-block.jpg) · [Inter font license](fonts/Inter-OFL.txt)

## Architecture

```mermaid
flowchart LR
  UI[Flutter] <--> Cache[Local preferences]
  UI <--> API[FastAPI]
  API --> Auth[Argon2id and expiring sessions]
  Auth --> Workspace[Revisioned workspace]
  Workspace --> DB[(PostgreSQL)]
  Workspace --> Queue[Scheduled reminders]
  Queue --> Worker[Background worker]
  Worker --> DB
  Editor[Authorized ingestion] --> API
  API --> Jobs[Document jobs]
  Jobs --> Worker
  API --> Search[Full text and pgvector]
  Search --> DB
  Search --> Evidence[Passage and citations]
  Evidence --> UI
```

- **Sync** uses an owner-scoped JSONB snapshot with a 1,000-entry limit, a row lock, a revision check and a last-operation identifier. Replaying the last upload returns the accepted revision. Concurrent edits require a decision rather than an automatic merge.
- **Reminders** are scheduled in the same transaction as the snapshot. A worker claims due rows with `SKIP LOCKED`. Class reminders cover the next two weekly occurrences per write. The client also computes reminders locally.
- **Retrieval** combines PostgreSQL full-text ranks, hashed term vectors and optional MiniLM embeddings using reciprocal rank fusion. Each branch contributes up to 20 candidates. The API checks the top five and returns an exact quote plus source identifiers. No hosted generation service is required.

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

Visit [the dashboard](http://127.0.0.1:8000) and [API explorer](http://127.0.0.1:8000/api/docs). Keep the generated credentials in a secure local store for subsequent sessions with the same database volume. Stop with `kill "$SERVER_PID"` and `docker compose down`. To run the API alone use `python -m uvicorn backend.main:app` with no /api prefix. For Android supply a reachable HTTPS endpoint via `flutter run --flavor standard --dart-define=GIFT_API_URL=https://your-host.example/api`. Android requires a configured Flutter Android toolchain.

### Optional local semantic search

Before starting the server, install `pip install -r requirements-semantic.txt`. Put [tokenizer.json](https://huggingface.co/Xenova/all-MiniLM-L6-v2/blob/main/tokenizer.json) and [model_quantized.onnx](https://huggingface.co/Xenova/all-MiniLM-L6-v2/blob/main/onnx/model_quantized.onnx) in a directory outside the repository. Rename the latter to `model.onnx` and export `GIFT_MODEL` with that directory’s absolute path. The worker backfills missing 384-dimensional embeddings. Leave the variable unset for lexical and hashed retrieval.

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

On the ten [demo questions](backend/check_demo.py) with MiniLM enabled, the first citation or abstention matched the expected outcome **10/10** times. The hashed baseline matched **5/10**. Two probes asked about absent information. This small fixture checks regressions and cannot predict campus-wide accuracy.

## Limits

The local API run used PGlite with pgvector and serialized connections. Both APKs were tested on an Android emulator. Physical Android devices, iOS, multi-worker PostgreSQL and institutional integrations remain unverified. The app provides in-app alerts only. Authentication uses an in-memory client token and requires a fresh sign-in after restart. There is no email recovery or SSO. Cached entries use unencrypted device preferences, so use a private device and synthetic data. Document reads are public. Do not upload private records.
