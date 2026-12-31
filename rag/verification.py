"""Optional private review annotations tied to one exact input snapshot."""

import hashlib
import json
from typing import Literal

from pydantic import BaseModel, ConfigDict, Field


class Strict(BaseModel):
    model_config = ConfigDict(extra="forbid", strict=True, str_strip_whitespace=True)


class Note(Strict):
    sources: list[str] = Field(min_length=1)
    action: Literal["caution", "summary", "reminder"]
    text: str = Field(min_length=1, max_length=1200)


class Payload(Strict):
    schema_version: Literal[1]
    version: int = Field(ge=1)
    dataset_sha256: str = Field(pattern="^[a-f0-9]{64}$")
    notes: list[Note] = Field(min_length=1)


class Envelope(Strict):
    payload: Payload
    sha256: str = Field(pattern="^[a-f0-9]{64}$")


def checksum(payload):
    canonical = json.dumps(
        payload, sort_keys=True, separators=(",", ":"), ensure_ascii=False
    )
    return hashlib.sha256(canonical.encode()).hexdigest()


def load_notes(path, fingerprint, scope):
    if path is None or not path.exists():
        return {}, {"active": False, "version": None, "sha256": None}
    try:
        doc = Envelope.model_validate_json(path.read_bytes())
    except ValueError:
        raise ValueError("Invalid verification file schema") from None
    if checksum(doc.payload.model_dump()) != doc.sha256:
        raise ValueError("Verification checksum mismatch")
    if doc.payload.dataset_sha256 != fingerprint:
        raise ValueError("Verification file belongs to a different dataset")
    notes = {}
    for note in doc.payload.notes:
        for ref in note.sources:
            if ref not in scope or ref in notes:
                raise ValueError("Unknown or repeated verification reference")
            if scope[ref] != scope[note.sources[0]]:
                raise ValueError("Cannot combine different programs or intakes")
            notes[ref] = note
    return notes, {
        "active": True,
        "version": doc.payload.version,
        "sha256": doc.sha256,
        "records": len(notes),
    }
