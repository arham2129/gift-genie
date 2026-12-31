![Gift Genie — Plan your semester with confidence](docs/gift-genie.png)

# Gift Genie

Check a semester plan, understand a course requirement and prepare a question for your batch advisor. Gift Genie is a Flutter preview for students at Pakistani universities.

![Status](https://img.shields.io/badge/status-advising_preview-285BB6) [![CI](https://github.com/arham2129/gift-genie/actions/workflows/ci.yml/badge.svg)](https://github.com/arham2129/gift-genie/actions/workflows/ci.yml) [![Android](https://img.shields.io/badge/Android-earlier_preview-28785D)](https://github.com/arham2129/gift-genie/releases/tag/v2.1.0-preview.1)

## Why it matters

A student deciding whether to repeat a course needs more than a credit total. Is the course offered this summer? Does it unlock another course? Which office can approve the change? Gift Genie helps students check what they can themselves and bring the remaining decision to their advisor.

## What you can do

- **Plan registration.** Review sample degree progress, semester loads, prerequisites and linked courses.
- **Ask a follow-up.** Tap a choice or type a short reply to continue the same question.
- **Check your options.** Explore GPA and attendance scenarios, screen possible transfer credits and look up campus guides.
- **Prepare for a meeting.** Review a draft request before sharing it yourself. The app cannot grant approvals or send it for you.

## From a question to a plan

Ask “How many credit hours do I need next semester?” Choose the sample BSCS plan to see its courses and total, or select HEC guidance for the national framework.

<p align="center">
  <img src="docs/chat-question.png" alt="Inline choices for the sample plan, HEC guidelines or another guide" width="42%">
  <img src="docs/chat-answer.png" alt="Semester six sample course list with a total of 16 credits" width="42%">
</p>

## Try it

For the current chat, connect an Android device and use Flutter 3.29.3 in the project folder.

```sh
flutter pub get
flutter run --flavor demo --dart-define=GIFT_RAG_URL=
```

The [earlier Android preview](https://github.com/arham2129/gift-genie/releases/tag/v2.1.0-preview.1) predates these chat changes. See [installation and checksum steps](docs/installation.md).

## Where the answers come from

The bundled guide distinguishes HEC guidance, dated university references and practice examples. The demo uses fictional records. No live student system is connected. Confirm eligibility, deadlines and payments with your department. Keep real credentials and student information out of the demo.

[Public data and review report](docs/public-guide.md) · [How answers work](docs/how-gift-genie-works.md) · [Architecture](docs/architecture.md) · [Campus API and setup](docs/development.md) · [Optional local search](docs/local-rag.md) · [Contributing](CONTRIBUTING.md) · [Security](SECURITY.md)
