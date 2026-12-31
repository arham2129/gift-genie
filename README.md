![GIFT Genie Advisor Preview with the BSCS roadmap and a prerequisite check](docs/cover.png)

# GIFT Genie

Open [Gift Genie.code-workspace](Gift%20Genie.code-workspace) in VS Code. Follow the [local Q&A setup](docs/local-rag.md) to index the dataset and launch Flutter with MiniLM and Qwen. The published APKs predate this development workflow.

GIFT Genie helps students check degree progress, choose courses and find the policy behind an answer. When the record is incomplete or a decision needs approval, students can prepare a request for their batch advisor.

## Where to find things

| Folder | Purpose |
| --- | --- |
| [Private Q&A](data/json_dataset/) | Place the privately shared zip here and extract it. |
| [Source documents](data/source_docs/) | Original reference material for review. |
| [Embeddings](data/embeddings/) and [models](data/models/) | Generated search index and downloaded AI files. |
| [Outputs](outputs/) and [logs](logs/) | Local validation reports and troubleshooting details. |
| `api/`, `app/` and `rag/` | Local advisor endpoint, answer decisions and search. |
| `backend/` | Campus service, Guides and the future university provider. |
| `lib/`, `assets/`, `android/` and `web/` | Flutter application and platform resources. Keep the registered campus.jpg at the root. |
| `test/` and `tests/` | Flutter tests and Python tests respectively. |
| `scripts/`, `tools/launcher/` and [requirements](requirements/) | Development tasks, Windows launcher and Python packages. |

For a first run open **Terminal → Run Task → Bootstrap** in VS Code. After replacing private files run **Index Q&A**, restart **Local RAG**, then check [service health](http://127.0.0.1:8765/health). A true `snapshot_match` means the file names and contents match [the shared fingerprint](data/manifest.json). Run `python -m scripts.validate_dataset` in the project environment to flag records for review.

For public testing install `requirements/semantic.txt` and run `python -m unittest tests.test_synthetic`. This uses invented records and a test encoder. No private files or model downloads are needed.

## Advisor Preview · Android prerelease

**[Download the Advisor Preview APK · 22.8 MiB](https://github.com/arham2129/gift-genie/releases/download/v2.1.0-preview.1/Gift-Genie-Advisor-Preview.apk)** · [Release notes](https://github.com/arham2129/gift-genie/releases/tag/v2.1.0-preview.1) · [SHA-256](https://github.com/arham2129/gift-genie/releases/download/v2.1.0-preview.1/Advisor-Preview.sha256)

The preview works offline with simulated BSCS records for **Fall 2026** and **Spring 2027**. It uses sample degree plans and dated policy references. It has no live university connection and cannot approve a transfer, submit an appeal or send a message. Use synthetic data and never enter university credentials.

**Already using Demo?** The preview shares the Demo package ID and may update it in place. Standard is separate. Android may display the original 2.0.0 version label. The GitHub prerelease tag identifies this build.

1. Download the APK and checksum. On Windows, run `Get-FileHash .\Gift-Genie-Advisor-Preview.apk -Algorithm SHA256` in Downloads and compare the result with the checksum file.
2. On Android 5.0 or newer, open **Files → Downloads** and tap the APK. Allow installation from that source only if prompted, then turn the permission off afterward. This demonstration build uses a debug certificate.
3. Launch **GIFT Genie Demo → Genie → Advisor**. Pick an intake and ask “How many credits remain?” Both examples start in semester five.

### Check the plan before registration

The sample student has earned 64 of 128 credits. Courses in progress stay out of that total. Ask “Prerequisites for CS302?” to see which course comes first and which one can be taken alongside it. Open the eight-semester plan to inspect other courses.

<p align="center">
  <img src="docs/iphone/advisor.png" width="244" alt="Batch advisor with intake selection and four academic topics">
  <img src="docs/iphone/credits.png" width="244" alt="64 remaining credits with a breakdown of core and elective hours">
  <img src="docs/iphone/prerequisites.png" width="244" alt="Sample CS302 prerequisite CS201 and co-requisite CS301">
</p>

### Know when to involve an advisor

In **Transfer**, load a sample transcript and check the source institution, grade, content match and hours. Each row gets a reason. The committee decides equivalence. For an F-grade appeal, expand the cited references and confirm the filing window immediately. **Draft advisor request** lets you review and copy a summary without sending it.

<p align="center">
  <img src="docs/iphone/transfer.png" width="310" alt="Transcript screening with a department change option and sample courses">
  <img src="docs/iphone/appeal.png" width="310" alt="Grade appeal guidance with HEC and GIFT references and a draft request action">
</p>

[Advising walkthrough and sources](docs/advising.md) · [Sample roadmap](assets/advisor/roadmap.v1.json) · [Proposed API](docs/university-api.openapi.yaml)

## Stable Android downloads

[Release v2.0.0](https://github.com/arham2129/gift-genie/releases/tag/v2.0.0) · [Stable checksums](https://github.com/arham2129/gift-genie/releases/download/v2.0.0/Gift-Genie-SHA256.txt) · [Build from source](docs/android-demo.md)

The stable builds predate Advisor and Transfer. Choose [Demo · 22.6 MiB](https://github.com/arham2129/gift-genie/releases/download/v2.0.0/Gift-Genie-Demo.apk) for an offline planner with sample data or [Standard · 23.1 MiB](https://github.com/arham2129/gift-genie/releases/download/v2.0.0/Gift-Genie-Standard.apk) for a personal workspace. Standard supports optional account sync through **More → Profile → Connect to a server**.

## A day on campus

### What’s next?

The dashboard puts the next class, room and deadlines together in Pakistan time. Open **Classes** to change the weekly timetable. In **Assignments**, filter overdue work, mark a task complete or undo a deletion.

<p align="center">
  <img src="docs/iphone/dashboard.png" width="244" alt="Dashboard with the next class and two deadlines">
  <img src="docs/iphone/timetable.png" width="244" alt="Weekly classes with rooms and start times">
  <img src="docs/iphone/assignments.png" width="244" alt="Pending assignments with completion and delete controls">
</p>

### Where did that answer come from?

Tap **Genie** in v2.0.0 or **Genie → Guides** in the pilot and ask “When does the library open on weekdays?” Open **Source · Library guide** to check the quoted passage. Ask a follow-up within one document or bookmark the guide for later. Try “Parking fees?” to see how the demo handles a question its guides cannot answer.

<p align="center">
  <img src="docs/iphone/questions.png" width="244" alt="Suggested questions available offline">
  <img src="docs/iphone/assistant.png" width="244" alt="Weekday opening time with a link to the library guide">
  <img src="docs/iphone/documents.png" width="244" alt="Four local guides and a bookmarks filter">
</p>

### Can I still reach my target?

Set an attendance target for a course to see how many sessions you can miss or how many you need to attend. The GPA planner uses earned and remaining credits to calculate the average you need. In the example, moving from 3.0 to 3.2 with 20 credits left requires a 3.80 average.

<p align="center">
  <img src="docs/iphone/attendance.png" width="310" alt="Data Structures attendance and a 75 percent target">
  <img src="docs/iphone/gpa.png" width="310" alt="Required average of 3.80 and credit-weighted semester history">
</p>

### Where do I go, and what changed?

Search by room or course, check example academic notices, and review class and assignment reminders in the in-app inbox. Tap a reminder to mark it read. Alerts are in-app only.

<p align="center">
  <img src="docs/iphone/campus.png" width="244" alt="Sample campus directory with teaching blocks and rooms">
  <img src="docs/iphone/announcements.png" width="244" alt="Registration, library and room notices">
  <img src="docs/iphone/notifications.png" width="244" alt="Class and assignment reminders in Pakistan time">
</p>

### Make the workspace yours

Open **More** for the full tool list. Edit your profile, switch between light, dark and system appearance, or pull down to refresh. The app remembers your theme and respects reduced-motion preferences.

<p align="center">
  <img src="docs/iphone/more.png" width="244" alt="Navigation sheet with secondary tools">
  <img src="docs/iphone/profile.png" width="244" alt="Sample student profile with demo reset control">
  <img src="docs/iphone/dark.png" width="244" alt="Dashboard in dark mode">
</p>

## How it works

The [advisor repository](lib/advisor_repository.dart) resolves private record questions on the device and sends general questions to the configured [local Q&A service](api/local.py). The service retrieves source pairs, checks confidence and uses a quantized model with verbatim answer verification. The offline client can use its bundled policy summaries and sample records. [The provider boundary](backend/university.py) reserves authenticated access for a future university integration. General document search in Guides uses a separate retrieval path.

```mermaid
flowchart TD
  App[Flutter · Android and web] <--> Local[Device preferences]
  App --> Advisor[Advisor · BSCS fixtures and policy references]
  App --> Guides[Four offline guides]
  App <-->|HTTPS · Standard and web| API[FastAPI]
  API --> Accounts[Sessions and workspace revisions]
  API --> Search[Hybrid passage retrieval]
  API --> Jobs[Document ingestion and reminders]
  Jobs --> Worker[Background worker]
  Accounts <--> DB[(PostgreSQL + pgvector)]
  Worker <--> DB
  Search <--> DB
```

**On the device.** [Workspace state](lib/workspace.dart) separates guest work from account data. [Offline search](lib/offline.dart) matches terms against bundled passages and returns a quote or declines to answer. The [API client](lib/api.dart) can fall back to local samples for public queries when the server is unreachable. Account operations require the server.

**On the server.** [FastAPI](backend/main.py) handles sessions, workspace updates and document jobs. A revision check prevents silent overwrites. Retrying the most recent accepted operation returns its revision. Conflicting edits require a user decision. A worker claims scheduled reminders with `SKIP LOCKED`.

**Inside search.** [PostgreSQL retrieval](backend/store.py) combines full-text results, hashed term vectors and optional local MiniLM embeddings using reciprocal rank fusion. Each branch contributes up to 20 candidates. The [answer selector](backend/rag.py) checks the top five and returns a verbatim passage with source identifiers when the evidence is strong enough.

## Develop and verify

- [Android toolchain, build commands and offline rehearsal](docs/android-demo.md)
- [Web client, FastAPI, PostgreSQL, model setup and API routes](docs/development.md)
- [Design tokens and interaction guidance](DESIGN.md) · [Flutter tests](test) · [Retrieval probes](backend/check_demo.py)

| Preview checks | Result |
| --- | --- |
| Android and web | The preview APK passed signature verification. The web demo built successfully. Preview installation on a phone remains unverified. |
| Flutter | 17 tests passed. Dart analysis reported no issues. |
| Backend | Four provider and scoring tests passed. Ruff, mypy and API workflow checks passed using a disposable serialized PGlite database for integration tests. |
| Retrieval | MiniLM-assisted search matched 10 of 10 expected citations or abstentions. The hashed baseline matched 5 of 10. |

The goal is to resolve at least 90% of routine advising inquiries correctly without human intervention. This remains unmeasured. Use the [advisor-reviewed scoring protocol](docs/advising.md#escalation-and-measurement) to evaluate real outcomes. The retrieval check covers four sample documents and two deliberately unsupported questions. It does not measure accuracy on university records. Stable v2.0.0 Android testing used an emulator with intermittent system UI failures. Physical phones, iOS, multi-worker PostgreSQL and institutional integrations remain unverified.

**Privacy.** Device preferences are unencrypted. Server sessions are kept in memory on the client, so sign in again after restarting. Document reads are public. Keep private records out of the sample library.

[Campus photograph · GIFT University](https://gift.edu.pk/images/facilities/banner-main-block.jpg) · [Inter license](fonts/Inter-OFL.txt) · [Roboto license](fonts/Roboto_LICENSE.txt)
