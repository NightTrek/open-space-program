"""Read existing milestone lists and independent contributor files."""
import json

from work.graph import validate


def read_tasks(directory):
    records, sources = [], {}
    for path in sorted(directory.rglob("*.json")):
        name = path.relative_to(directory)
        try:
            content = json.loads(path.read_text(encoding="utf-8"))
        except (ValueError, OSError) as exc:
            raise ValueError(f"{name}: {exc}") from exc
        rows = [content] if isinstance(content, dict) else content
        if not isinstance(rows, list):
            raise ValueError(f"{name}: expected a task or list of tasks")
        for index, row in enumerate(rows):
            location = f"{name}[{index}]"
            if not isinstance(row, dict):
                raise ValueError(f"{location}: expected a task")
            for field in ("id", "goal", "accept"):
                if not isinstance(row.get(field), str) or not row[field].strip():
                    raise ValueError(f"{location}: missing {field}")
            for field in ("needs", "paths"):
                values = row.get(field)
                if not isinstance(values, list) or not all(isinstance(s, str) for s in values):
                    raise ValueError(f"{location}: expected strings in {field}")
            key = row["id"]
            if key in sources:
                raise ValueError(f"duplicate task {key} in {sources[key]} and {location}")
            sources[key] = location
            records.append(row)
    return records


def load_graph(root):
    records = read_tasks(root / "tasks")
    goals = "\n".join(p.read_text(encoding="utf-8") for p in (root / "docs").glob("*.md"))
    prior = validate(records, goals)
    return {t["id"]: t for t in records}, prior
