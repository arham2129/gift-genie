"""Read-only academic consistency checks. Findings stay in ignored outputs."""

import json
from collections import defaultdict

from rag.context import credit_mismatch
from rag.index import ROOT, digest, norm, snapshot, source_path


def validate(folder):
    findings = []
    seen: defaultdict[str, dict[str,str]] = defaultdict(dict)
    hashes = {}
    for path in sorted(folder.rglob("*.json")):
        raw = path.read_bytes()
        name = path.relative_to(folder).as_posix()
        hashes[name] = digest(raw)
        data = json.loads(raw.decode("utf-8-sig"))
        pairs = data if isinstance(data, list) else data["qa_pairs"]
        for n, pair in enumerate(pairs, 1):
            ref = f"{name}#{n}"
            answer = pair["answer"].lower()
            issue = credit_mismatch(answer)
            if issue:
                findings.append(dict(source=ref, **issue))
            seen[norm(pair["question"])][ref] = norm(answer)
    for group in seen.values():
        if len(set(group.values())) > 1:
            findings.append(
                {
                    "check": "same question, different answers (verify scope)",
                    "sources": list(group),
                }
            )
    return {"files": len(hashes), "sha256": snapshot(hashes), "findings": findings}


if __name__ == "__main__":
    report = validate(source_path())
    if not report["files"]:
        raise SystemExit("No JSON input found")
    out = ROOT / "outputs/validation.json"
    out.parent.mkdir(exist_ok=True)
    out.write_text(json.dumps(report, indent=2) + "\n", encoding="utf8")
    print(len(report["findings"]), "items for manual review in outputs/validation.json")
