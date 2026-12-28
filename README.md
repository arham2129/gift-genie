![GIFT Genie for Android — a student dashboard and a cited answer from the library guide](docs/cover.png)

# GIFT Genie

A Flutter planner for GIFT University students. See your next class, work out the grades you need this semester, and check a campus answer against the passage it came from.

**Independent student project.** The rooms, notices, academic records and guide content are examples. Use a test account and synthetic data. Never enter university credentials.

## Get the Android app

[Release v2.0.0](https://github.com/arham2129/gift-genie/releases/tag/v2.0.0) · [SHA-256 checksums](https://github.com/arham2129/gift-genie/releases/download/v2.0.0/Gift-Genie-SHA256.txt) · [Build from source](docs/android-demo.md)

| Download | Choose this edition if you want to… |
| --- | --- |
| **[Demo APK · 22.6 MiB](https://github.com/arham2129/gift-genie/releases/download/v2.0.0/Gift-Genie-Demo.apk)** | Explore a populated semester in airplane mode. Reset the schedule and deadlines whenever you want a fresh walkthrough. |
| **[Standard APK · 23.1 MiB](https://github.com/arham2129/gift-genie/releases/download/v2.0.0/Gift-Genie-Standard.apk)** | Build your own local plan. Connect a compatible HTTPS server for accounts, sync and indexed documents. |

Both editions run on Android 5.0 or later and can be installed together. They have separate storage and use a debug signing certificate for demonstration.

1. Download an APK to your phone or transfer it by USB. Compare its hash with the checksum file. On Windows, run `Get-FileHash .\Gift-Genie-Demo.apk -Algorithm SHA256` in Downloads, substituting the Standard filename if needed.
2. Open **Files → Downloads**, tap the APK and choose **Install**. If Android requests permission to install from this source, enable it temporarily and turn it off afterward.
3. In **Demo**, use **More → Profile → Reset demo data** to refresh the dates. Confirming replaces your demo edits. In **Standard**, start as a guest or open **More → Profile → Connect to a server** and enter a trusted API base such as `https://your-host.example/api`.

## A day on campus

### What’s next?

The dashboard puts the next class, room and deadlines together in Pakistan time. Open **Classes** to change the weekly timetable. In **Assignments**, filter overdue work, mark a task complete or undo a deletion.

<p align="center">
  <img src="docs/iphone/dashboard.png" width="244" alt="Dashboard with the next workshop and two deadlines">
  <img src="docs/iphone/timetable.png" width="244" alt="Monday classes with rooms and start times">
  <img src="docs/iphone/assignments.png" width="244" alt="Pending assignments with completion and delete controls">
</p>

### Where did that answer come from?

Tap **Genie** and ask “When does the library open on weekdays?” Open **Source · Library guide** to check the quoted passage. Ask a follow-up within one document or bookmark the guide for later. Try “Parking fees?” to see how the demo handles a question its guides cannot answer.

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

```mermaid
flowchart TD
  App[Flutter · Android and web] <--> Local[Device preferences]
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

| v2.0.0 checks | Result |
| --- | --- |
| Android and web | Both APKs built, passed signature checks and opened on the same emulator in airplane mode. The release web build passed. |
| Flutter | 13 tests passed. Dart analysis reported no issues. |
| Backend | Ruff, mypy and API workflow checks passed using a disposable serialized PGlite database for integration tests. |
| Retrieval | MiniLM-assisted search matched 10 of 10 expected citations or abstentions. The hashed baseline matched 5 of 10. |

The retrieval check covers four sample documents and two deliberately unsupported questions. It does not measure accuracy on university records. Android testing used an emulator with intermittent system UI failures. Physical phones, iOS, multi-worker PostgreSQL and institutional integrations remain unverified.

**Privacy.** Device preferences are unencrypted. Server sessions are kept in memory on the client, so sign in again after restarting. Document reads are public. Keep private records out of the sample library.

[Campus photograph · GIFT University](https://gift.edu.pk/images/facilities/banner-main-block.jpg) · [Inter license](fonts/Inter-OFL.txt) · [Roboto license](fonts/Roboto_LICENSE.txt)
