"""Read-only student boundary. No student identifiers accepted from clients."""

from pathlib import Path
from typing import Annotated, Literal, Protocol

from fastapi import APIRouter, Depends, HTTPException, Response
from pydantic import BaseModel, ConfigDict, Field, model_validator

from .student import identity

router = APIRouter(prefix="/advisor", tags=["Batch advisor"])
Code = Annotated[str, Field(pattern=r"^[A-Z]{2,6}[0-9]{3,4}$")]


class Strict(BaseModel):
    model_config = ConfigDict(extra="forbid", strict=True, allow_inf_nan=False)


class Result(Strict):
    code: Code
    grade: str = Field(min_length=1, max_length=4)
    earned: bool


class Enrollment(Strict):
    code: Code
    faculty: str = Field(min_length=1, max_length=120)


class Fees(Strict):
    tuition: int = Field(ge=0)
    lab: int = Field(ge=0)
    services: int = Field(ge=0)


class StudentSnapshot(Strict):
    mode: Literal["demo", "live"]
    program: str
    intake: str
    profile: str
    term: int = Field(ge=1)
    cgpa: float = Field(ge=0, le=4)
    fees: Fees
    transcript: list[Result]
    enrolled: list[Enrollment]
    offered: list[Code]
    roadmapVersion: str

    @model_validator(mode="after")
    def unique_courses(self):
        for codes in (
            [x.code for x in self.transcript],
            [x.code for x in self.enrolled],
            self.offered,
        ):
            if len(set(codes)) != len(codes):
                raise ValueError("Expected one resolved record per course")
        return self


class UniversityDataProvider(Protocol):
    async def snapshot(self, principal: str) -> StudentSnapshot:
        """Resolve only a verified institutional link for this app session."""
        ...


class FixtureProvider:
    async def snapshot(self, principal: str) -> StudentSnapshot:
        path = Path(__file__).resolve().parents[1] / "assets/advisor/student.v1.json"
        record = StudentSnapshot.model_validate_json(path.read_text(encoding="utf8"))
        if record.mode != "demo":
            raise ValueError("Demo data only")
        return record


def provider() -> UniversityDataProvider:
    raise HTTPException(503, "Student records are not linked. Ask your batch advisor.")


@router.get("/me", response_model=StudentSnapshot)
async def me(
    response: Response,
    principal: Annotated[str, Depends(identity)],
    source: Annotated[UniversityDataProvider, Depends(provider)],
):
    response.headers["Cache-Control"] = "private, no-store"
    try:
        return await source.snapshot(principal)
    except (TimeoutError, OSError, ValueError) as exc:
        raise HTTPException(503, "Student record unavailable.") from exc
