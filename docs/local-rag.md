# Gift Genie on an 8 GB Windows PC

Open [Gift Genie.code-workspace](../Gift%20Genie.code-workspace). The workspace targets Windows x64, Python 3.12 via uv, Flutter 3.29.3, JDK 17 and the Android SDK. This checkout uses sibling folders `../flutter` and `../gift-jdk`. If installed elsewhere, update the SDK locations in Settings and Flutter commands in Tasks. Accept the recommended extensions.

## First run

1. Follow the [private input guide](../data/json_dataset/README.md). The default is `data/json_dataset/`. An explicit GIFT_SOURCE_DOCS override is available for isolated tests. Compare the health fingerprint with the manifest before using a different snapshot. The USB launcher requires a matching snapshot.
2. Run **Terminal → Run Task → Bootstrap**. It prepares the venv, installs dependencies, runs Flutter package resolution, fetches missing model files with checksum validation and builds the index. Internet access is needed for initial downloads. The existing workstation already has the dependencies and index.
3. In Run and Debug select **Gift Genie + local RAG** and press F5. The Python server listens on loopback port 8765. Chrome uses port 7357. Check [health](http://127.0.0.1:8765/health) for the reader, pair count and cache statistics. Both processes can be stopped together. Use one worker. Do not expose the unauthenticated local service to the network.
4. Try a question copied from a source file. Compare its citation with the one-based pair number in that file. Then try an unsupported question. The fallback offers an advisor draft. A citation identifies supplied material, not university approval.
5. For Android debug, select a single connected device or emulator in VS Code and choose **Gift Genie + Android USB**. The prelaunch task runs `adb reverse tcp:8765 tcp:8765`. Run `adb reverse --remove tcp:8765` when finished. The debug network config permits HTTP to loopback. Release builds have no local service URL by default. Pass `--dart-define=GIFT_RAG_URL=https://your-authorized-service.example/api/advisor/ask` at build time for a separately secured deployment. Never put credentials in a dart-define. No model is bundled in the APK.

## Working with data

Each file may be a JSON array or an object like this illustrative example.

```json
{"qa_pairs":[{"question":"When does the sample lab open?","answer":"The sample lab opens at 9 AM."}]}
```

The importer requires nonempty strings. Each pair is one retrieval unit. It hashes files on startup, reuses parsed data by path and hash, and caches normalized question vectors by exact question, tokenizer, encoder and preprocessing version. Correcting only an answer updates evidence without re-embedding. Removed sources and unused vectors are dropped on the next successful index pass. SQLite commits the refresh as a transaction. Restart the service after editing files to reload the in-memory snapshot. An invalid file stops startup rather than serving an older index silently.

**Index Q&A** refreshes the cache. **Trace question** shows the five closest questions, answers, sources, scores, latency and result mode in a separate process. Stop the server first on low-memory machines. The CLI prints source text, so use a private terminal. Routine JSON lines in `logs/rag.jsonl` omit questions and answers. Filenames, cached Q&A and logs may still be sensitive. Keep them local. The SQLite cache is unencrypted.

```powershell
.venv/Scripts/python.exe -m scripts.inspect_rag
.venv/Scripts/python.exe -m scripts.inspect_rag "When does the sample lab open?"
.venv/Scripts/python.exe -m uvicorn api.local:app --no-access-log --port 8765
```

## Request path

- Flutter remains in `lib/` and widget tests in `test/` to respect Flutter tooling. [AdvisorRepository](../lib/advisor_repository.dart) keeps the UI independent of HTTP. Record-specific prompts retrieve scoped fields and calculate credits, fees, recommendations and course dependencies locally. Transfer screening remains a deterministic calculation. Conversation copy, record aliases and output templates are in `assets/advisor/conversation.v1.json`. Bundled policy lookup remains available when disconnected. A server abstention is never overridden with an offline guess.
- General questions send the typed question and may include program, intake and semester for academic queries to `POST /api/advisor/ask` in [api/local.py](../api/local.py). Avoid entering personal information. The local endpoint accepts 2–350 characters. It returns answer, citations, mode, reason, candidate scores and timings. Open the [API explorer](http://127.0.0.1:8765/docs) while running.
- [rag/index.py](../rag/index.py) uses int8 MiniLM with mean pooling, L2 normalization and a 256-token input cap. Ranking combines 78% cosine and 22% token Jaccard. Normalized exact matches score 1. [app/advising.py](../app/advising.py) declines weak scores below 0.74 and competing different answers closer than 0.045. These are starting heuristics, not calibrated probabilities. Evaluate program and intake ambiguities against advisor-reviewed questions before deployment.
- A recognized semester load is looked up by program and requested term. The current term only resolves “this semester”. A matching key scores 1 while raw preserves the hybrid score. Conflicting totals, a missing program on degree-specific hits and detected arithmetic errors lead to review. Other exact quotes require a score of 0.95 and a lead of 0.10. Only reader inference is serialized.
- Prefer explicit program and intake fields on each pair. For legacy curriculum files, three initial pairs identifying the same degree supply a default. This is a heuristic. Unlabelled intake records do not establish validity for a particular cohort. A fingerprint checks file identity, not academic correctness. The manifest hashes a compact sorted JSON map of relative POSIX file names to SHA-256 digests of the original bytes.
- For other accepted matches Qwen reads the strongest source. Only a verified full quote is accepted as `llm_quote`. A mismatched generation or unavailable reader falls back to the retrieved source verbatim (`extractive`). Insufficient evidence returns `abstain`. Replace the Python Repository implementation at startup with an authenticated university adapter returning ranked Hit objects to keep the transport and widgets unchanged. Enforce access and student identity in that adapter before retrieval. The existing PostgreSQL Guides and account service in `backend/` remains separate.
- **Check local** runs lint and local Python and Flutter tests. **Check all** also needs a disposable pgvector database and DATABASE_URL as described in [development](development.md). The Campus API configuration uses the Windows selector event loop. Tests that ingest sample documents must never target production.

## Memory and latency

[MiniLM](https://huggingface.co/Xenova/all-MiniLM-L6-v2) is approximately 23 MB on disk. [Qwen2.5 0.5B Instruct Q4_K_M](https://huggingface.co/Qwen/Qwen2.5-0.5B-Instruct-GGUF) is approximately 491 MB. The CPU reader uses two threads, one serialized generation, 1,536 context tokens and at most 128 output tokens. In one Windows web smoke test the API worker peaked near 578 MiB working set. Retrieval took 57 ms and the full request took 3.86 seconds. This excludes the OS, file cache, IDE, browser, Gradle and emulator. Longer passages can exceed the model window and use extractive mode.

On an 8 GB computer prefer a physical Android phone or one browser window. Gradle, VS Code language servers and a 2 GB emulator can cause paging and slow generation. Stop unused emulators and additional model processes. For lower memory and latency launch **Local RAG (extractive)** plus **Flutter web** separately or set GIFT_EXTRACTIVE=1. This retains MiniLM retrieval without loading Qwen. If health unexpectedly reports extractive mode check the reader_unavailable log and verify model files with **Prepare models**.
