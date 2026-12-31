<p align="center">
  <img src="docs/assets/campus.png" width="100%" alt="GIFT-genie — Plan your semester at GIFT University. The main block overlooks the campus lawn.">
</p>

<p align="center"><strong>GIFT-genie helps students choose courses and prepare for a conversation with their batch advisor.</strong><br>Check a semester plan, see the source behind an answer and draft a request when a decision needs approval.</p>

<p align="center">
  <a href="https://github.com/arham2129/gift-genie/actions/workflows/ci.yml"><img alt="GIFT-genie CI on main" src="https://github.com/arham2129/gift-genie/actions/workflows/ci.yml/badge.svg?branch=main"></a>
  <img alt="Flutter 3.29.3" src="https://img.shields.io/badge/Flutter-3.29.3-1769AA">
  <a href="https://github.com/arham2129/gift-genie/releases/tag/v2.1.0-preview.1"><img alt="Android preview" src="https://img.shields.io/badge/Android-preview-19705D"></a>
</p>

## Why GIFT-genie matters

During registration week, two students in the same semester can need different answers. A BSCS roadmap may put a prerequisite earlier than a BSSE roadmap. A summer repeat may affect the next course, the fee voucher and the deadline for an appeal.

Before joining the advisor queue, a student can check the relevant plan, identify the missing rule and bring a specific question to the department.

## See it in action

### How many credits do I need next semester?

<p align="center">
  <img src="docs/assets/ask.png" width="39%" alt="GIFT-genie asks which guide to use and offers the BSCS demo plan, HEC guidelines or Other.">
  &nbsp;&nbsp;
  <img src="docs/assets/plan.png" width="39%" alt="GIFT-genie lists five Semester 6 courses totaling 16 credits, with a citation to the illustrative BSCS plan.">
</p>
<p align="center"><em>Choose the BSCS demo plan once. The same conversation shows the courses behind the total.</em></p>

### Make the plan fit your week

<p align="center">
  <img src="docs/assets/week.png" width="39%" alt="GIFT-genie weekly timetable with class times and rooms.">
  &nbsp;&nbsp;
  <img src="docs/assets/gpa.png" width="39%" alt="GIFT-genie GPA planner with credit and grade inputs.">
</p>
<p align="center"><em>Check your class schedule, then explore what it would take to reach your GPA target.</em></p>

These are Flutter demo screens presented in iPhone 17 Pro Max frames. The downloadable preview runs on Android.

## What students can do

| Student question | Where to start |
| --- | --- |
| Which rule applies to me? | Reply to an inline question by tapping a choice or typing a short answer. |
| What can I register for? | Check degree progress, remaining credits, prerequisites and co-requisites. |
| Can I reach my target? | Explore GPA scenarios and track attendance by course. |
| Will my previous courses count? | Screen a sample transcript for potential transfer matches and limits. |
| Where can I find the rule? | Search the campus library and open a cited passage. |
| What should I ask my advisor? | Review and copy a draft request with the question and supporting references. |

## How answers earn trust

- **Asks before guessing.** A summer request can prompt for the course and whether it is a repeat.
- **Names the source.** See whether guidance comes from a sample plan, a university publication or HEC.
- **Leaves decisions with advisors.** Conflicting evidence and approval requests go to a draft you control.
- **Keeps the demo private.** Fictional records let you explore without a portal login or student credentials.

## Try it on Android

With Flutter 3.29.3, the Android SDK and one USB-connected Android phone in developer mode, run the following from the repository root. Allow USB debugging when prompted.

```sh
flutter pub get
flutter run --release --flavor demo
```

The release configuration uses the bundled guide offline. Ask **How many credits do I need next semester?** and choose **BSCS demo plan**.

### Optional local advisor over USB

Complete the [local setup](docs/local-rag.md) first. It requires Python 3.12, the model files and an authorized local Q&A folder. From the project root in an activated Python environment, start the service.

```sh
python -m uvicorn api.local:app --host 127.0.0.1 --port 8765 --no-access-log
```

Check [service health](http://127.0.0.1:8765/health). In a second terminal, forward the device port and run the debug build. `GIFT_RAG_URL` takes the complete question endpoint.

```sh
adb reverse tcp:8765 tcp:8765
flutter run --debug --flavor demo --dart-define=GIFT_RAG_URL=http://127.0.0.1:8765/api/advisor/ask
```

### Earlier APK

[Download the Android preview](https://github.com/arham2129/gift-genie/releases/download/v2.1.0-preview.1/Gift-Genie-Advisor-Preview.apk) · [Verify and install](docs/installation.md)

Version `v2.1.0-preview.1` predates the inline chat shown above. Run the source build for the current experience.

## Preview scope

| Stage | Scope |
| --- | --- |
| Available now | Guided questions, public policy summaries, planning tools, campus guides and draft requests |
| Simulated in the demo | Student history, BSCS roadmap, fees and transfer examples |
| Next | Connect the existing university provider interface to an authorized live API |

## Documentation

| Topic | Guides |
| --- | --- |
| Advising | [How answers work](docs/how-gift-genie-works.md) · [Data scope and provenance](docs/public-guide.md) |
| Development | [Architecture](docs/architecture.md) · [Campus API](docs/development.md) · [Local search](docs/local-rag.md) |
| Participation | [Contributing](CONTRIBUTING.md) · [Security](SECURITY.md) |

GIFT-genie is an independent student project. Confirm official decisions with GIFT University.

Campus photograph courtesy of [GIFT University](https://gift.edu.pk/images/facilities/banner-main-block.jpg).
