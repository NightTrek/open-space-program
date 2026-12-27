"""Look for changes to declared evidence, independently of any test result."""
from collections import defaultdict

import suites

from .changes import ReviewError, blob


def display_name(name):
    """A JSON escape can introduce a nonprinting character or an unpaired surrogate."""
    return name if name.isprintable() else ascii(name)


def differences(old, new):
    if not new:
        yield "suite removed or renamed"
        return
    if old.script != new.script:
        yield "test script changed"
    minima = {phase.name: phase.minimum for phase in new.phases}
    common = minima.keys() & {phase.name for phase in old.phases}
    before = [phase.name for phase in old.phases if phase.name in common]
    after = [phase.name for phase in new.phases if phase.name in common]
    if before != after:
        yield f"phase order changed from {', '.join(before)} to {', '.join(after)}"
    for phase in old.phases:
        if phase.name not in minima:
            yield f"phase {phase.name} removed"
        elif minima[phase.name] < phase.minimum:
            yield f"{phase.name} minimum reduced from {phase.minimum} to {minima[phase.name]}"
    if missing := old.evidence - new.evidence:
        yield f"{len(missing)} rendered case(s) removed"
    images = {image.case: image for image in new.images}
    for image in old.images:
        replacement = images.get(image.case)
        if replacement and replacement.filename != image.filename:
            yield f"capture renamed from {display_name(image.filename)} to {display_name(replacement.filename)}"
        elif replacement != image:
            yield f"capture {display_name(image.filename)} removed or remapped"


def declaration(root, ref, path):
    """Reuse the runner's single-manifest validator on inert JSON."""
    return suites._suite(suites.decode_json(blob(root, ref, path)), path)


def unchanged_copy(root, ref, trusted, before, after):
    # A new file can duplicate a suite outside the diff. The trusted checkout
    # may differ from either revision, so confirm the original in the subject.
    path = "tests/suites/" + trusted.manifest
    if path in before or path in after:
        return False
    try:
        return declaration(root, ref, path).name.casefold() == trusted.name.casefold()
    except (ValueError, ReviewError, OSError, RuntimeError):
        return False


def inspect(root, comparison, changes, known, risks, gaps):
    """Match by suite within each comparison, even across a file move."""
    if comparison["kind"] == "paths":
        return set()
    base = comparison.get("merge_base", comparison["base"])
    layers = {"revision": (base, comparison.get("head")), "index": (base, ""), "worktree": ("", None)}
    declarations = defaultdict(lambda: ({}, {}))
    for change in changes:
        source, status, path = change["source"], change["status"], change["path"]
        # A plain mv appears as an unstaged deletion and an untracked addition.
        if source == "untracked":
            source = "worktree"
        if status == "U":
            gaps.append(f"Resolve the conflict in {path} before relying on this plan.")
            continue
        paths = (None if status in ("A", "?", "C") else change.get("previous", path),
                 None if status == "D" else path)
        for side, name in enumerate(paths):
            if not name or not name.startswith("tests/suites/") or not name.endswith(".json"):
                continue
            try:
                entry = declaration(root, layers[source][side], name)
                if side and entry.name not in known:
                    gaps.append(f"{name} is absent from the trusted registry. Review it before running.")
                declarations[source][side][name] = entry
            except (ValueError, ReviewError, OSError, RuntimeError):
                gaps.append(f"Could not compare {name} in {source}. Inspect its declaration.")

    trusted = {name.casefold(): entry for name, entry in known.items()}
    removed, ambiguous = set(), set()
    for source, (before, after) in declarations.items():
        by_name = defaultdict(list)
        for entry in after.values():
            by_name[entry.name.casefold()].append(entry)
        for key, entries in by_name.items():
            if len(entries) > 1 or (key in trusted and unchanged_copy(
                    root, layers[source][1], trusted[key], before, after)):
                gaps.append(f"{source} · duplicate suite {key}. Resolve the declarations before running it.")
                ambiguous.add(key)
        for path, old in before.items():
            candidates = by_name.get(old.name.casefold(), ())
            if len(candidates) > 1:
                # Only a same-file comparison is reliable for a duplicated name.
                new = after.get(path)
                if not new or new.name != old.name:
                    continue
            else:
                new = next((entry for entry in candidates if entry.name == old.name), None)
            risks.extend(f"{source} · {old.name} · {detail}" for detail in differences(old, new))
        removed.update(entry.name for entry in before.values())
        removed.difference_update(entry.name for entry in after.values())
    return removed | {name for name in known if name.casefold() in ambiguous}
