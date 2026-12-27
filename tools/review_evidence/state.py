"""Compare one evidence bundle with an independently supplied review intake.

The caller supplies a fresh attempt ID on each replacement or retry and
validates the artifacts behind each receipt. Completeness grants no approval.
"""
from collections.abc import Iterable
from dataclasses import dataclass
import re

MODES = ("headless", "rendered", "production-self-test")


@dataclass(frozen=True)
class Intake:
    base: str
    head: str
    tree: str
    attempt: str


@dataclass(frozen=True)
class Receipt:
    intake: Intake
    mode: str
    ok: bool


@dataclass(frozen=True)
class Decision:
    complete: bool
    missing: tuple[str, ...]
    failed: tuple[str, ...]
    duplicates: tuple[str, ...]
    stale: int
    malformed: int


def valid_intake(value: Intake) -> bool:
    """Require canonical, non-null Git object IDs from a single hash format."""
    if type(value) is not Intake or type(value.attempt) is not str or not value.attempt.strip():
        return False
    ids = (value.base, value.head, value.tree)
    return (all(type(oid) is str for oid in ids)
            and len(value.base) == len(value.head) == len(value.tree) in (40, 64)
            and all(re.fullmatch("[0-9a-f]+", oid) and oid.strip("0") for oid in ids))


def decide(expected: Intake, receipts: Iterable[Receipt]) -> Decision:
    """Recompute from the whole bundle. A later receipt can invalidate a result."""
    if not valid_intake(expected):
        raise ValueError("Invalid expected review intake")
    counts = dict.fromkeys(MODES, 0)
    failures = set()
    stale = malformed = 0
    for row in receipts:
        if (type(row) is not Receipt or type(row.mode) is not str or row.mode not in counts
                or type(row.ok) is not bool or not valid_intake(row.intake)):
            malformed += 1
        elif row.intake != expected:
            stale += 1
        else:
            counts[row.mode] += 1
            if not row.ok:
                failures.add(row.mode)

    missing = tuple(mode for mode in MODES if counts[mode] == 0)
    failed = tuple(mode for mode in MODES if mode in failures)
    duplicates = tuple(mode for mode in MODES if counts[mode] > 1)
    complete = not (missing or failed or duplicates or stale or malformed)
    return Decision(complete, missing, failed, duplicates, stale, malformed)
