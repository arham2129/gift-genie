# Public advising guide

[Open the questions and source register](../assets/advising/public.json). Ask a listed question in the app. Try “What is the normal HEC semester load?” or “How do I read a degree roadmap?” The phone uses normalized wording for guide lookup. Credit planning and summer questions also have guided paths. Other wording may fall through to the sample rules or the optional local service. The private index is separate.

## Reading an entry

Join each record's source key to the sources map for the publisher URL, rights note, publication scope, date and short citation. A null effective date means the authoritative start term is unknown. A review date records a project check, never an endorsement. A null program, intake, semester or school means unspecified. Do not fill it with the student's institution. Ambiguity slots describe context worth checking before personalizing a general answer. They are editorial hints, not a questionnaire.

| Reference | Use and limits |
| --- | --- |
| [HEC · Undergraduate Education Policy v1.1](https://www.hec.gov.pk/english/services/universities/HEDP/Documents/UGE-Policy.pdf) | Fall 2023. No open reuse grant verified. Reference only, no source text redistributed. |
| FAST-NUCES · 2025 handbook §§4.18–4.28. The original PDF is offline. See [current university downloads](https://nu.edu.pk/Downloads) for later editions. | Effective date unconfirmed. No open reuse grant verified. Reference only, no source text redistributed. |
| [VU · Fall 2026 course selection](https://vu.edu.pk/NewsDetails?NewsId=9530&type=) | Fall 2026. No open reuse grant verified. Reference only, no source text redistributed. |
| [VU · Semester Unfreeze handbook](https://handbook.vu.edu.pk/HandBook_Pages/Semester%20UnFreeze%20%20Rules.htm) | Effective date unconfirmed. No open reuse grant verified. Reference only, no source text redistributed. |

The [HEC adoption page](https://www.hec.gov.pk/english/policies/Pages/UGEP.aspx) gives the implementation term. FAST rules apply only within the named handbook. A dated VU notice is historical guidance for its stated term. Verify amendments and exceptions with the department before registration.

The public entries are original summaries of facts and invented advising examples. No handbook, portal export or third-party Q&A dataset is bundled. GitHub and Kaggle discovery did not establish permission and applicable policy dates for a reusable institutional collection. A software license alone does not cover the institution's handbook.

## Validation report

Run `python -m scripts.check_public`. The initial review covered 140 practice scenarios, 14 national policy questions, 10 FAST questions and 9 VU questions. Zero malformed rows, repeated IDs, normalized duplicate questions or answers, or conflicting answers for an identical normalized question were flagged. This check cannot detect every contradiction across paraphrases or subsequent policy amendments.

- plan (24)
- prerequisite (8)
- registration (15)
- withdrawal (10)
- repeat (6)
- summer (6)
- freeze (10)
- attendance (7)
- grades (8)
- exams (9)
- transfer (8)
- migration (6)
- internship (7)
- project (8)
- standing (5)
- completion (7)
- billing (9)
- aid (8)
- digital (6)
- conduct (6)

For updates, verify publication dates and rights, write new summaries in your own words and keep the institution or policy version in the question. Never derive public examples from private records. Keep local university data in the ignored input folder and verification notes outside the public asset.
