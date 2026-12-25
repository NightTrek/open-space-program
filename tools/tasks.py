"""Validate dependencies and file ownership. Print the independent frontier as JSON."""
import json
from pathlib import Path, PurePosixPath
import sys

ROOT = Path(__file__).resolve().parents[1]


def validate(tasks, goals):
    by_id = {t["id"]: t for t in tasks}
    if len(by_id) != len(tasks) or not tasks:
        raise ValueError("empty or duplicate task list")
    prior = {}

    def visit(key, stack):
        if key in stack or key not in by_id:
            raise ValueError(f"cycle or missing dependency: {stack + [key]}")
        if key not in prior:
            parents = by_id[key]["needs"]
            prior[key] = set(parents).union(*(visit(p, stack + [key]) for p in parents))
        return prior[key]

    for key, task in by_id.items():
        visit(key, [])
        if task["goal"] not in goals or not task["accept"].strip() or not task["paths"]:
            raise ValueError(f"{key}: missing requirement, evidence or scope")
        for raw in task["paths"]:
            p = PurePosixPath(raw)
            if p.is_absolute() or ".." in p.parts or not p.parts or "\\" in raw:
                raise ValueError(f"{key}: invalid scope {raw}")
    for a in by_id:
        for b in by_id:
            if a >= b or a in prior[b] or b in prior[a]:
                continue
            for x in map(PurePosixPath, by_id[a]["paths"]):
                for y in map(PurePosixPath, by_id[b]["paths"]):
                    if x == y or x in y.parents or y in x.parents:
                        raise ValueError(f"overlap: {a} {x} and {b} {y}")
    return prior


if __name__ == "__main__":
    tasks = json.loads((ROOT / "tasks/m1.json").read_text())
    goals = "\n".join(p.read_text() for p in (ROOT / "docs").glob("*.md"))
    prior = validate(tasks, goals)
    done = set(sys.argv[1:])
    if done - prior.keys() or any(prior[k] - done for k in done):
        sys.exit("Unknown or incomplete prerequisite chain")
    print(json.dumps({"ready": [k for k in prior if k not in done and prior[k] <= done]}))
