# Security and privacy

Use fictional records in demonstrations. Keep both services on loopback. Before a campus deployment, require authenticated access at the gateway, TLS, shared rate limits, request size limits, retention controls and university review. The local advisor and document search are readable by anyone who can reach them. CORS only governs browsers.

Export the variables in [.env.example](.env.example) through your environment. Generate a separate random ingestion token for each deployment. Do not log tokens, request bodies or URLs with search parameters. Use Uvicorn with `--no-access-log` and disable query strings in proxy logs. The application limits requests per client per minute in each worker and requires fixed-length writes. Trust forwarded headers only from a known proxy.

Keep originals, sidecars, vector stores, model files, logs and reports out of Git. Check every outgoing commit. Remove student details from screenshots. On a shared device clear local history and workspace data before handover.

Report vulnerabilities privately to the maintainer through GitHub private reporting if enabled. Otherwise ask for a private contact in an issue without posting sensitive details. Revoke exposed credentials immediately.
