# Batch advising pilot

The target is to resolve at least 90% of routine batch-advisor questions correctly without human intervention. No production resolution rate has been measured. Use the [Advisor Preview](https://github.com/arham2129/gift-genie/releases/tag/v2.1.0-preview.1) or build from source. The published v2.0.0 APKs predate the advisor pilot.

## Try the demo

Build the [Android demo](android-demo.md), open **Genie → Advisor** and select Fall 2026 or Spring 2027. Both intakes simulate a student in semester five. The planner and the read-only advising record are separate. Editing a planner grade never changes a transcript.

| Ask or tap | Expected result |
| --- | --- |
| How many credits remain? | 64 earned out of 128. The two enrolled courses do not count yet. |
| Which courses are recommended this semester? | CS303, EL301 and GE301 in the sample. The filter checks the term, offerings, completed prerequisites and existing enrolment. It does not authorize registration. |
| Prerequisites for CS302? | CS201 before enrolment and CS301 alongside it. Expand the eight-term plan to inspect other codes. |
| Who teaches CS301? / Semester fees? | Simulated lecturer or semester charges in PKR. Ask one question at a time. |
| How do I appeal an F grade? | A dated reference, the grade review route and an advisor draft. |
| Conduct points / UMC points | Different disciplinary and academic grids. Enter a supported rule code such as 2.2.5 to look up its band. |
| Parking permit? | An explicit handoff rather than an invented policy. |

**Transfer** accepts one course per line in the format `code,grade,credits`. Load the sample and try both states of the recognition checkbox. Use the department switch for the INT101 example. Enter prior exemptions to test the limits. Candidate selection follows row order. Repeated targets, missing mappings, unverified recognition and hour mismatches need review. No transcript image processing, GPA conversion, automatic approval or actual transfer takes place.

**Guides** retains general document search, bookmarks and the original assistant. Its questions and history follow the existing workspace rules. Keep personal information out of Guides. Advisor and Transfer inputs are not saved in workspace history or sent to the document search endpoint.

## Sources and replacement rules

- [GIFT Student Handbook, Spring 2025](https://gift.edu.pk/downloads/student-handbook/student-handbook.pdf) covers migration and discipline changes on PDF page 15, standing on 16, application types on 21, and appeals and separate sanction grids on 31–33. Verify the applicable edition before relying on it for either intake.
- [HEC semester guidelines](https://www.hec.gov.pk/english/services/universities/Documents/Final%20Examination%20Policy%20Guidelines.pdf) cover credit transfers in §16 and grade grievances in §19. These do not establish GIFT's current document checklist, an individual sanction or a destination university's admission decision.
- [Policy references](../assets/advisor/policy.v1.json) contain manually summarized passages, topic terms, source pages and selected grid codes. [The advisor](../lib/advisor.dart) retrieves these by topic and assembles a cited answer locally. This is deterministic retrieval with templates. It does not run a language model or search arbitrary uploads. The separate online Guides path uses PostgreSQL hybrid retrieval.
- [The sample roadmap](../assets/advisor/roadmap.v1.json) contains eight terms and synthetic course mappings. The 50% **course** exemption limit comes from the GIFT handbook. The separate 64-credit ceiling is a fixture assumption only. The sample has no official standing. [The student snapshot](../assets/advisor/student.v1.json) contains only invented records.
- For a new edition, have the registrar verify the source PDF, affected cohorts, revision, term sequence, elective groups, prerequisite logic, credit limits and mapped course outcomes. Convert approved data into a new version of the JSON, extend the resolver and rerun the tests. Never treat a PDF upload or a similar course title as approval. Live degree calculations stay disabled until a matching approved roadmap exists.

## University integration

[OpenAPI proposal](university-api.openapi.yaml) · [Snapshot JSON Schema](student-snapshot.schema.json) · [Provider interface](../backend/university.py)

The demo reads bundled assets directly. The Standard client without a configured endpoint labels sample data. A configured client uses the active session to fetch `GET /advisor/me` relative to the API base on opening the advisor or refreshing the record. Where no link exists, users can explicitly choose sample data. Never merge live records and fixtures.

1. Keep the upstream host and client secrets on the server. Obtain approved scopes, a sandbox and an institutional OAuth/OIDC client. Verify issuer, audience and subject, link the verified subject to the authenticated Genie account with consent, and support revocation. Never infer identity from a handle or accept a student number in the request.
2. Implement `UniversityDataProvider.snapshot(principal)` with server-side token exchange, bounded timeouts and a validated response. Return one resolved result per course with the registrar's earned-credit flag. Monetary fields are whole PKR. Normalize repeats, substitutions and currency before exposing records. Reject missing fields, stale data or an invalid link. Bind the provider through FastAPI dependency injection. Until configured, the authenticated route returns 503. The test fixture provider is never mounted by default.
3. Validate the documented response and check record isolation with two sandbox accounts. Generate the schema from `StudentSnapshot.model_json_schema()` when changing the data contract. Enable a live cohort only after policy review and privacy testing.

## Escalation and measurement

Run `python -m backend.score_advising reviews.csv` on an advisor-reviewed export. Use exactly four columns, `domain,routine,required_handoff,outcome`. Domains are `progress`, `logistics`, `transfer`, and `appeals`. Use `yes` or `no` for the two flags and `verified`, `incorrect`, `referred` or `unanswered` for the outcome. Reserve `verified` for complete, correct, automatically resolved answers. Include each sampled question once. Do not export identities, question text or records. The scorer rejects extra fields and excludes mandatory handoffs from successful automation.

Build with `--dart-define=ADVISOR_HANDOFF_EMAIL=advisor@example.invalid` to set the draft destination. The default identifies an unconfigured destination. **Draft advisor request** previews the question, program, intake, term, available CGPA and credits, references and review reason. The user decides whether to copy it. No ticket is transmitted. Remove sensitive details and use a verified university channel. Do not wait for a reply before checking a time-sensitive filing deadline.

For evaluation, sample anonymized inquiries across both intakes and all four domains. Have advisors classify routine versus exceptional cases before scoring. Hold out a test set with expected answers, applicable source versions and required escalations. Count only fully correct, source-supported, student-specific answers needing no follow-up as resolved. Divide by **all routine inquiries**, including failures and deferrals. Report by domain as well as overall, plus incorrect automatic decisions and missed mandatory handoffs. A 90% target never overrides a required review. The existing ten-question library benchmark is unrelated.
