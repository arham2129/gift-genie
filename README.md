<p align="center">
  <img src="docs/assets/campus.png" width="100%" alt="GIFT-genie — Plan your semester at GIFT University. The main block overlooks the campus lawn.">
</p>

<p align="center"><strong>GIFT-genie is an all-in-one academic companion for GIFT University students.</strong><br>Manage classes and assignments, plan your GPA and attendance, find campus resources and get batch-advisor guidance in one app.</p>

<p align="center">
  <a href="https://github.com/arham2129/gift-genie/actions/workflows/ci.yml"><img alt="GIFT-genie CI on main" src="https://github.com/arham2129/gift-genie/actions/workflows/ci.yml/badge.svg?branch=main"></a>
  <img alt="Flutter 3.29.3" src="https://img.shields.io/badge/Flutter-3.29.3-1769AA">
  <a href="https://github.com/arham2129/gift-genie/releases/tag/v2.1.0-preview.1"><img alt="Android preview" src="https://img.shields.io/badge/Android-preview-19705D"></a>
</p>

## Why GIFT-genie matters

A room change arrives on WhatsApp. The assignment deadline is in a portal. The prerequisite is buried in a roadmap PDF, and figuring out the GPA you need still takes a calculator.

GIFT-genie gives you one place to organize the week and plan the semester. Check what’s due between classes, then use the same workspace to explore a summer repeat. When a rule depends on your program or intake, bring a focused question to your batch advisor instead of spending your turn in the queue piecing the details together.

## See it in action

### Start with today’s classes and deadlines

<p align="center">
  <img src="docs/assets/week.png" width="39%" alt="GIFT-genie weekly timetable showing class times in PKT and room numbers.">
  &nbsp;&nbsp;
  <img src="docs/assets/tasks.png" width="39%" alt="GIFT-genie assignments with upcoming coursework and due dates.">
</p>
<p align="center"><em>Find your next room and decide which assignment to tackle between classes.</em></p>

### Check your progress before finals

<p align="center">
  <img src="docs/assets/gpa.png" width="39%" alt="GIFT-genie target GPA planner showing the average needed across the remaining credits.">
  &nbsp;&nbsp;
  <img src="docs/assets/attendance.png" width="39%" alt="GIFT-genie attendance tracker showing the record for each course.">
</p>
<p align="center"><em>Work out the grades you need and see which courses need attention.</em></p>

### Ask your batch advisor a better question

<p align="center">
  <img src="docs/assets/ask.png" width="39%" alt="GIFT-genie offers the BSCS demo plan, HEC guidelines or Other for a next-semester credit question.">
  &nbsp;&nbsp;
  <img src="docs/assets/plan.png" width="39%" alt="GIFT-genie lists five Semester 6 courses totaling 16 credits and cites the sample BSCS plan.">
</p>
<p align="center"><em>Ask “How many credits do I need next semester?” Choose the BSCS demo plan to see the courses behind the total.</em></p>

## What students can do

| Workflow | In GIFT-genie |
| --- | --- |
| **Daily workspace** | Check the dashboard for your next class, room and upcoming deadlines in PKT. Manage your weekly timetable and assignments. Read announcements and in-app notifications. |
| **Academic planning** | Review degree progress, remaining credits, prerequisites and co-requisites. Set a GPA target and track attendance by course. |
| **Advising and escalation** | Answer a follow-up in chat, screen potential transfer credits and copy a draft request for your batch advisor. |
| **Campus essentials and personalization** | Find rooms, courses and facilities with Campus Finder. Search the Campus Library for cited passages, manage your profile and choose light, dark or system appearance. |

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

Check service health.

```sh
curl http://127.0.0.1:8765/health
```

In a second terminal, forward the device port and run the debug build. `GIFT_RAG_URL` takes the complete question endpoint.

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
| Available now | Daily workspace, academic planners, campus tools and guided advising for Pakistani university roadmaps |
| Simulated in the demo | Student history, BSCS roadmap, fees and transfer examples |
| Next | Connect the existing university provider interface to an authorized live API |

## Documentation

| Topic | Guides |
| --- | --- |
| Advising | [How answers work](docs/how-gift-genie-works.md) · [Data scope and provenance](docs/public-guide.md) |
| Development | [Architecture](docs/architecture.md) · [Campus API](docs/development.md) · [Local search](docs/local-rag.md) |
| Participation | [Contributing](CONTRIBUTING.md) · [Security](SECURITY.md) |

GIFT-genie is an independent student project. Confirm official decisions with GIFT University.

## License and credits

Source available for review. All rights reserved. The campus photograph is separate from the project code.

[Campus photograph](https://gift.edu.pk/images/facilities/banner-main-block.jpg) © GIFT University (used as backdrop reference).
