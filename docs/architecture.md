# Architecture

The [conversation flow](../lib/advisor_flow.dart) handles public lookup and guided questions first. The [advisor repository](../lib/advisor_repository.dart) resolves private record questions on the device and sends general questions to the configured [local Q&A service](../api/local.py). The service retrieves source pairs, checks confidence and uses a quantized model with verbatim answer verification. The offline client can use its bundled policy summaries and sample records. [The provider boundary](../backend/university.py) reserves authenticated access for a future university integration. General document search in Guides uses a separate retrieval path.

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

**On the device.** [Workspace state](../lib/workspace.dart) separates guest work from account data. [Offline search](../lib/offline.dart) matches terms against bundled passages and returns a quote or declines to answer. The [API client](../lib/api.dart) can fall back to local samples for public queries when the server is unreachable. Account operations require the server.

**On the server.** [FastAPI](../backend/main.py) handles sessions, workspace updates and document jobs. A revision check prevents silent overwrites. Retrying the most recent accepted operation returns its revision. Conflicting edits require a user decision. A worker claims scheduled reminders with `SKIP LOCKED`.

**Inside search.** [PostgreSQL retrieval](../backend/store.py) combines full-text results, hashed term vectors and optional local MiniLM embeddings using reciprocal rank fusion. Each branch contributes up to 20 candidates. The [answer selector](../backend/rag.py) checks the top five and returns a verbatim passage with source identifiers when the evidence is strong enough.
