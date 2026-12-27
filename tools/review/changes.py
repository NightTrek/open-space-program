"""Read path changes and selected data blobs without checking out a subject."""
import os
from pathlib import PurePosixPath, PureWindowsPath
import subprocess

from work.scopes import components


class ReviewError(Exception):
    """A message safe to display without raw Git output or local paths."""


def git(root, *args):
    try:
        # Keep prompts, lazy object downloads, external diff drivers and optional
        # index refreshes out of a read-only comparison.
        return subprocess.check_output(
            ["git", "--no-replace-objects", "--git-dir=.git", "--work-tree=.", "--no-optional-locks",
             "-c", "core.fsmonitor=false", *args],
            cwd=root, env=dict(os.environ, GIT_NO_LAZY_FETCH="1", GIT_TERMINAL_PROMPT="0"),
            stderr=subprocess.DEVNULL)
    except (OSError, subprocess.CalledProcessError) as error:
        raise ReviewError("Cannot read the local Git comparison. Check the checkout or use --path.") from error


def revision(root, value, option):
    try:
        return git(root, "rev-parse", "--verify", "--end-of-options",
                   value + "^{commit}").decode("ascii").strip()
    except ReviewError as error:
        raise ReviewError(f"Cannot resolve {option} to a local commit.") from error


def relative(raw):
    try:
        parts = components(raw)
        if (PureWindowsPath(raw).drive or not raw.isprintable()
                or parts[0].startswith("~") or ".git" in parts or ":" in raw):
            raise ValueError
        return PurePosixPath(*parts).as_posix()
    except ValueError as error:
        raise ReviewError("Use printable repository-relative paths with forward slashes.") from error


def diff(root, *refs):
    data = git(root, "diff", "--no-ext-diff", "--no-textconv", "--find-renames",
               "--name-status", "-z", *refs, "--")
    fields = iter(os.fsdecode(data).split("\0")[:-1])
    for status in fields:
        before = next(fields) if status[0] in "RC" else None
        yield status[0], next(fields), before


def collect(root, args):
    if args.path:
        paths = sorted({relative(path) for path in args.path})
        return {"kind": "paths"}, [dict(source="paths", status="path", path=p) for p in paths], []

    if not (root / ".git").exists():
        raise ReviewError("This project has no Git checkout. Use --path in a source archive.")
    base = revision(root, args.base or "HEAD", "--base" if args.base else "HEAD")
    changes, gaps = [], []

    def portable(path):
        try:
            return relative(path)
        except ReviewError:
            return None

    def add(source, rows):
        for status, path, previous in rows:
            current = portable(path)
            prior = portable(previous) if previous else None
            if not current or (previous and not prior):
                gaps.append("A nonportable Git path was withheld. Inspect the local diff.")
                # Only a rename removes the original. A copy leaves it in place.
                if prior and status == "R":
                    changes.append(dict(source=source, status="D", path=prior))
                elif current:
                    changes.append(dict(source=source, status="A", path=current))
                continue
            row = dict(source=source, status=status, path=current)
            if prior:
                row["previous"] = prior
            changes.append(row)

    if args.head is not None:
        head = revision(root, args.head, "--head")
        comparison = dict(kind="exact", base=base, head=head)
        start = base
        if not args.exact:
            ancestors = git(root, "merge-base", "--all", base, head).decode("ascii").splitlines()
            if len(ancestors) != 1:
                raise ReviewError("No unique merge base. Use --exact to compare the two trees.")
            start = ancestors[0]
            comparison.update(kind="merge-base", merge_base=start)
        add("revision", diff(root, start, head))
    else:
        comparison = dict(kind="worktree", base=base)
        if "GIT_INDEX_FILE" in os.environ:
            gaps.append("GIT_INDEX_FILE selects an alternate index. Confirm it belongs to this checkout.")
        # Keep both observations even when an unstaged edit undoes a staged one.
        add("index", diff(root, "--cached", base))
        add("worktree", diff(root))
        extras = git(root, "ls-files", "--others", "--exclude-standard", "-z")
        add("untracked", (("?", path, None) for path in os.fsdecode(extras).split("\0")[:-1]))
    return comparison, changes, gaps


def blob(root, ref, path):
    if ref is not None:
        # An empty ref addresses the index. Commit identifiers are resolved above.
        return git(root, "cat-file", "blob", f"{ref}:{path}").decode("utf-8")
    target = root / path
    if target.is_symlink() or not target.resolve().is_relative_to(root) or not target.is_file():
        raise ReviewError("No local declaration.")
    return target.read_text(encoding="utf-8")
