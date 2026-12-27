"""Report overlapping work announced on open pull requests. Read JSON from stdin."""
import argparse
from collections import defaultdict
import json
from pathlib import Path
import re
import sys

from work.graph import recorded
from work.manifests import load_graph
from work.scopes import ScopeIndex

_DELIMITERS = re.compile(r"\\[\\<]|\\?`+|<!--|-->")


def read_pulls(stream):
    """Stream JSON lines or compact pages from the GitHub CLI."""
    for line_number, raw in enumerate(stream, 1):
        if not raw.strip():
            continue
        try:
            stack = [json.loads(raw)]
        except json.JSONDecodeError as exc:
            raise ValueError(f"Invalid JSON on line {line_number}") from exc
        while stack:
            row = stack.pop()
            if isinstance(row, list):
                stack.extend(reversed(row))
                continue
            if (not isinstance(row, dict) or type(row.get("number")) is not int
                    or row["number"] < 1):
                raise ValueError(f"Missing pull request number on line {line_number}")
            if row.get("state", "open") == "open":
                yield row


def _visible_line(line, comment):
    """Keep visible text on both sides without joining words or moving them to column zero."""
    # Only a matched run opens inline code. Index the last runs once so unmatched
    # backticks cannot hide openers or force repeated searches of the same suffix.
    last = {len(m[0]): m.start() for m in re.finditer(r"`+", line)}
    parts = []
    code = start = 0
    for match in _DELIMITERS.finditer(line):
        token = match[0]
        if comment:
            if token == "-->":
                comment = False
                start = match.end()
                # Retain punctuation attached to words so an interrupted task ID
                # or event cannot become a complete token.
                parts.append("-->" if start < len(line) and not line[start].isspace() else " ")
        elif token.endswith("`"):
            # A backslash escapes one opening tick but is literal inside a code span.
            width = len(token.lstrip("\\"))
            if code == width:
                code = 0
            elif not code:
                if token.startswith("\\"):
                    width -= 1
                if last.get(width, -1) > match.start():
                    code = width
        elif not code and token == "<!--":
            end = match.start()
            parts.append(line[start:end])
            if end and not line[end - 1].isspace():
                parts.append("<")
            comment = True
    if not comment:
        parts.append(line[start:])
    return "".join(parts), comment


def notice_lines(body):
    """Read column-zero notices, skipping Markdown examples and HTML comment blocks.

    This is a conservative line protocol, not an HTML or Markdown renderer.
    No contents of a notice are evaluated.
    """
    fence = None
    comment = paragraph = False
    for line in body.splitlines():
        content = line.lstrip(" ")
        indent = len(line) - len(content)
        if fence:
            if indent <= 3 and content.startswith(fence) and not content.rstrip().strip(fence[0]):
                fence = None
            continue
        if not comment and indent <= 3 and content.startswith(("```", "~~~")):
            fence = content[:len(content) - len(content.lstrip(content[0]))]
            paragraph = False
            continue

        # Indented code cannot interrupt a paragraph. Retain its state across continuations.
        indented = indent >= 4 or content.startswith("\t")
        if comment or not content.strip():
            paragraph = False
        elif not indented:
            paragraph = not content.startswith("<!--")
        if comment or "<!--" in line:
            example = (indented and not paragraph) or content.startswith(">")
            if comment or not example:
                line, comment = _visible_line(line, comment)
            if line.strip():
                # Literal openers must stay inert if a link reader scans this text again.
                yield line.replace("<!--", "&lt;!--")
        else:
            yield line


def marker_lines(body):
    for line in notice_lines(body):
        if line.startswith("Open-Orbit-Task"):
            words = line.split()
            if words[0] in ("Open-Orbit-Task", "Open-Orbit-Task:"):
                yield from words[1:]


def announce(row):
    """Use only the optional branch convention and plain text task markers."""
    branch = row.get("branch")
    if branch is None and isinstance(row.get("head"), dict):
        branch = row["head"].get("ref")
    body = row.get("body")
    if any(v is not None and not isinstance(v, str) for v in (branch, body)):
        raise ValueError(f"Invalid metadata for pull request {row['number']}")
    ids = set()
    if branch and branch.startswith("work/"):
        ids.add(branch.removeprefix("work/"))
    ids.update(marker_lines(body or ""))
    return ids


def report(tasks, prior, pulls, task=None, summary=False):
    """PR authors can announce intent, never reserve paths or set evidence."""
    notices = defaultdict(set)
    unknown, opened, named = set(), set(), set()
    for row in pulls:
        number = row["number"]
        opened.add(number)
        ids = announce(row)
        if ids:
            named.add(number)
        for key in ids:
            if key not in tasks:
                unknown.add(number)
            else:
                notices[key].add(number)

    scopes = ScopeIndex.from_records({key: tasks[key] for key in notices})

    def related(key):
        owners = scopes.affected(tasks[key]["paths"])
        return sorted({number for owner in owners for number in notices[owner]})

    if task is not None:
        if task not in tasks:
            raise ValueError(f"Unknown task {task}")
        return {"task": task, "announced": sorted(notices.get(task, set())), "related": related(task)}

    done = {key for key, row in tasks.items() if recorded(row)}
    available = prior.unblocked(done) - done
    free = [key for key in tasks if key in available and not scopes.affected(tasks[key]["paths"])]
    overlap = {}
    for key in sorted(notices):
        peers = related(key)
        if len(peers) > 1:
            overlap[key] = peers
    fields = {"ready_without_notice": free, "overlap": overlap,
              "unrecognized": sorted(unknown), "no_task": sorted(opened - named),
              "announced": {key: sorted(notices[key]) for key in sorted(notices)}}
    if summary:
        fields = {k: len(v) for k, v in fields.items()}
    return {"open_pulls": len(opened), **fields}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--task", help="Find pull request numbers overlapping this task")
    parser.add_argument("--summary", action="store_true", help="Only report counts")
    args = parser.parse_args()
    try:
        tasks, prior = load_graph(Path(__file__).resolve().parents[1])
        print(json.dumps(report(tasks, prior, read_pulls(sys.stdin), args.task, args.summary)))
    except (OSError, ValueError, TypeError, KeyError) as error:
        parser.exit(1, f"Could not inspect announcements. {error}\n")


if __name__ == "__main__":
    main()
