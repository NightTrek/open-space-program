"""Plan two frontiers without changing recorded evidence, claims or announcements."""
from collections import Counter, defaultdict

from work.graph import recorded
from work.scopes import ScopeIndex, components


class PlanError(ValueError):
    """Planner diagnostics contain no raw claim, path or pull request text."""


def _claims(tasks, done, claims):
    changed = []
    held = ScopeIndex()
    for key, row in claims.items():
        paths = row.get("paths") if isinstance(row, dict) else None
        if not isinstance(paths, list) or not paths or not all(isinstance(p, str) for p in paths):
            raise PlanError("Missing or invalid claim scopes.")
        try:
            for path in paths:
                held.add(key, path)
            if key in tasks and set(map(components, paths)) != set(map(components, tasks[key]["paths"])):
                changed.append(key)
        except ValueError:
            raise PlanError("Invalid local claim scope.") from None
    return held, {"active": len(claims), "unknown": len(claims.keys() - tasks.keys()),
                  "recorded": sorted(claims.keys() & done), "changed_paths": sorted(changed)}


def _names(item, where):
    if isinstance(item, str):
        yield "path", item
    elif isinstance(item, dict):
        if "filename" in item and "path" in item and item["filename"] != item["path"]:
            raise PlanError(f"Conflicting filename and path on {where}.")
        field = "filename" if "filename" in item else "path"
        yield field, item.get(field)
        renamed = any(isinstance(v, str) and v.lower() == "renamed"
                      for v in (item.get("status"), item.get("changeType")))
        if "previous_filename" in item or renamed:
            yield "previous_filename", item.get("previous_filename")
    else:
        raise PlanError(f"Invalid change on {where}.")


def _pulls(tasks, done, entries):
    markers, files = ScopeIndex(), ScopeIndex()
    references = None
    seen, retired = Counter(), defaultdict(set)
    named, unknown, supplied, matched = set(), set(), set(), set()
    unmatched = []
    for number, ids, changes in entries or ():
        seen[number] += 1
        if ids:
            named.add(number)
        for key in ids:
            if key not in tasks:
                unknown.add(number)
            elif key in done:
                retired[key].add(number)
            else:
                for name in tasks[key]["paths"]:
                    markers.add(number, name)
        if changes is None:
            continue
        supplied.add(number)
        for pos, entry in enumerate(changes, 1):
            if references is None:
                references = ScopeIndex.from_records(tasks)
            where = f"pull request {number}, record {seen[number]}, file {pos}"
            for field, name in _names(entry, where):
                try:
                    if not isinstance(name, str) or "\0" in name:
                        raise ValueError
                    # Several PRs can touch the same wide directory. Look up
                    # its descendants once and keep each distinct PR number.
                    if name not in matched and next(references.overlaps(name), None) is None:
                        unmatched.append(dict(number=number, record=seen[number], file=pos, field=field))
                    else:
                        matched.add(name)
                        files.add(number, name)
                except ValueError:
                    raise PlanError(f"Missing or invalid {field} on {where}.") from None
    details = {
        "supplied": entries is not None, "open": len(seen),
        "unknown_markers": sorted(unknown), "no_marker": sorted(seen.keys() - named),
        "recorded_markers": {k: sorted(retired[k]) for k in sorted(retired)},
        "no_file_list": sorted(seen.keys() - supplied),
        "unmatched_files": sorted(unmatched, key=lambda x: (x["number"], x["record"], x["file"], x["field"])),
    }
    return markers, files, details


def _counts(values):
    return {key: len(value) if isinstance(value, (list, dict)) else value for key, value in values.items()}


def plan(tasks, prior, claims, pulls=None, *, selected=None, milestone=None, summary=False, activity=None):
    """Use a validated task graph. Every pair of overlapping writers is ordered.

    An unfinished task and its dependent cannot both be on one ready frontier.
    Keep local eligibility distinct from the optional public advice.
    """
    visible = tasks.keys() if selected is None else set(selected)
    if milestone is not None:
        visible = {key for key in visible if key.partition("-")[0] == milestone}
    if not visible or not visible <= tasks.keys():
        raise PlanError("Select known task IDs or a known milestone.")
    done = {key for key, item in tasks.items() if recorded(item)}
    available = prior.unblocked(done)
    proved = done & available
    pending = visible - done
    held, claim_info = _claims(tasks, done, claims)
    markers, files, pull_info = _pulls(tasks, done, pulls)

    # Report direct dependencies only. A recorded parent with an open chain
    # is still unresolved, and its own direct gaps appear in recorded_gaps.
    def missing(key):
        return sorted(set(prior.parents[key]) - proved)

    excluded = {key: {"needs": missing(key)} for key in sorted(pending - available)}

    def frontier(keys):
        ready, batch = [], []
        for key in sorted(keys):
            reasons = {}
            paths = tasks[key]["paths"]
            holders = held.affected(paths)
            if key in claims:
                holders.add(key)
            if holders:
                known = sorted(k for k in holders if k in tasks)
                if known:
                    reasons["claims"] = known
                if len(known) < len(holders):
                    reasons["unknown_claims"] = len(holders) - len(known)
            else:
                ready.append(key)
            for label, index in (("markers", markers), ("files", files)):
                if summary:
                    # Counts need only one witness, even if every pull request
                    # covers every candidate.
                    if any(next(index.overlaps(path), None) is not None for path in paths):
                        reasons[label] = True
                    continue
                hits = index.affected(paths)
                if hits:
                    reasons[label] = sorted(hits)
            if reasons:
                excluded.setdefault(key, {}).update(reasons)
            else:
                batch.append(key)
        return ready, batch

    ready, batch = frontier(pending & available)
    next_batch = []
    if batch:
        after = prior.unblocked(done.union(batch))
        _, next_batch = frontier((pending - available) & after)
    result = {
        "selected": len(visible), "done": sorted(visible & done),
        "ready": ready, "batch": batch, "next_if_batch_recorded": next_batch, "excluded": excluded,
        "missing_evidence": sorted(k for k in pending if tasks[k].get("status") == "done"),
        "recorded_gaps": {key: missing(key) for key in sorted(done - available)},
    }
    if summary:
        result = _counts(result)
        result["reasons"] = dict(Counter(reason for row in excluded.values() for reason in row))
        claim_info, pull_info = _counts(claim_info), _counts(pull_info)
    if activity is not None:
        # Commentary is an annotation on a completed plan. It cannot change a
        # dependency, a claim, evidence, a PR overlap or either work batch.
        discussion = {
            "mentioned": {k: activity[k] for k in sorted(visible & activity.keys())},
            "batch_with_activity": [k for k in batch if k in activity],
            "batch_without_activity": [k for k in batch if k not in activity],
        }
        result["discussion"] = _counts(discussion) if summary else discussion
    return dict(result, claims=claim_info, pulls=pull_info)
