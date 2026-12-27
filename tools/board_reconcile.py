"""List coordination questions from local GitHub REST exports. Never posts or writes.

python3 tools/board_reconcile.py --comments comments.json --issues issues.json --pulls pulls.json
Each file can contain rows, arrays or pages of JSON. Repeat a flag to combine
files of the same kind. Use - for one stream.
Include comment user.id or user.login, issue labels and state, pull state, draft,
body and updated_at. Review times use comment created_at. Numeric comment IDs
order notices as in board.py. Edits and gaps may be invisible in these snapshots.
Only the same account's release or handoff ends its claim in this review list.
Login-only notices can match one observed account ID. Reused logins stay ambiguous.
Counts exclude invalid rows, conflicting copies and PRs in the issue export.
"""
import argparse
from collections import defaultdict
from datetime import datetime
import json
from pathlib import Path
import re
import sys

if __name__ == "__main__":
    sys.dont_write_bytecode = True

import board
from pulls import announce, marker_lines, notice_lines
from work.manifests import load_graph

PULLS = board.ISSUES.replace("/issues/", "/pull/")
API_PULLS = board.API.replace("/issues/", "/pulls/")


def unique_fields(pairs):
    row = dict(pairs)
    if len(row) != len(pairs):
        raise ValueError("Duplicate JSON field")
    return row


def pages(path):
    """Read both pretty-printed pages and streams of compact JSON objects."""
    data = sys.stdin.read() if path == "-" else Path(path).read_text(encoding="utf-8")
    decoder = json.JSONDecoder(object_pairs_hook=unique_fields)
    pos = 0
    while pos < len(data):
        if data[pos].isspace():
            pos += 1
            continue
        page, pos = decoder.raw_decode(data, pos)
        pending = [page]
        while pending:
            row = pending.pop()
            if isinstance(row, list):
                pending.extend(reversed(row))
            else:
                yield row


def exports(paths):
    """Keep duplicates and conflicting copies visible to the same index."""
    for path in paths:
        yield from pages(path)


def local_urls(row, kind, number):
    if kind == "comment":
        return True  # Check issue_url against each task's own thread below.
    api, web = (board.API, board.ISSUES) if kind == "issue" else (API_PULLS, PULLS)
    return all(row[field] in (api + str(number), web + str(number))
               for field in ("url", "html_url") if field in row)


def index(rows, kind, report):
    """Quarantine inconsistent copies instead of letting page order pick one."""
    if rows is None:
        report("missing_" + kind + "s_export")
        return {}
    seen, conflicts = {}, set()
    invalid = 0
    for row in rows:
        number = row.get("id" if kind == "comment" else "number") if isinstance(row, dict) else None
        if type(number) is not int or number < 1:
            invalid += 1
        elif kind == "issue" and "pull_request" in row:
            continue  # The REST issues endpoint includes pull requests.
        elif not local_urls(row, kind, number):
            invalid += 1
        elif number in seen:
            # JSON booleans and integers must remain distinct in either page order.
            if json.dumps(row, sort_keys=True) != json.dumps(seen[number], sort_keys=True):
                conflicts.add(number)
        else:
            seen[number] = row
    if invalid:
        report("invalid_" + kind, count=invalid)
    for number in sorted(conflicts):
        report("conflicting_" + kind, **{kind: number})
        del seen[number]
    return seen


def claimant(row):
    user = row.get("user") or row.get("author")
    if not isinstance(user, dict):
        return None, None
    account, login = user.get("id"), user.get("login")
    return (account if type(account) is int and account > 0 else None,
            login.strip().casefold() if isinstance(login, str) and login.strip() else None)


def links(body, kind):
    prefix = board.ISSUES if kind == "issue" else PULLS
    pattern = rf"(?<![\w/#])(?:#|{re.escape(prefix)})([1-9][0-9]*)\b"
    # notice_lines skips examples and comment blocks. Inline comments may span lines too.
    visible = re.sub(r"<!--.*?(?:-->|\Z)", " ", "\n".join(notice_lines(body)), flags=re.DOTALL)
    return {match for line in visible.splitlines() if not line.lstrip().startswith(">")
            for match in re.findall(pattern, line)}


def timestamp(value):
    if isinstance(value, str):
        try:
            time = datetime.fromisoformat(value.replace("Z", "+00:00"))
            if time.tzinfo is not None:
                return time
        except ValueError:
            pass
    return None


def check_issues(threads, issues, active, uncertain, report):
    mapped = set(threads.values())
    for number, row in sorted(issues.items()):
        if row.get("state") == "closed":
            continue
        body = row.get("body")
        if isinstance(body, str):
            ids = set(marker_lines(body))
            if ids - threads.keys():
                report("unknown_task", issue=number, count=len(ids - threads.keys()))
            for key in sorted(ids & threads.keys()):
                if number not in (29, threads[key]):
                    report("wrong_thread", task=key, issue=number)
        if number not in mapped:
            continue
        if row.get("state") != "open":
            report("unknown_issue_state", issue=number)
            continue
        labels = row.get("labels")
        if not isinstance(labels, list):
            report("missing_labels", issue=number)
            continue
        names = [entry.get("name") if isinstance(entry, dict) else entry for entry in labels]
        if any(not isinstance(name, str) for name in names):
            report("invalid_labels", issue=number)
            continue
        names = {name.casefold() for name in names}
        if number in active and "help wanted" in names:
            report("activity_unknown" if number in uncertain else "help_wanted_with_activity", issue=number)
        if number not in active and "in progress" in names:
            report("activity_unknown" if number in uncertain else "in_progress_without_activity", issue=number)


def reconcile(tasks, comments=None, issues=None, pulls=None):
    review = []

    def report(reason, **refs):
        review.append(dict(reason=reason, **refs))

    threads = {key: int(board.destination(row).removeprefix(board.ISSUES)) for key, row in tasks.items()}
    has_comments = comments is not None
    comments = index(comments, "comment", report)
    issues = index(issues, "issue", report)
    pulls = index(pulls, "pull", report)
    incomplete = bool(review)  # Missing, invalid or conflicting export rows.
    uncertain = set()
    report("export_coverage_unverified")
    counts = dict(comments=len(comments), issues=len(issues), pulls=len(pulls))
    # Resolve login-only rows against the entire local snapshot before replaying notices.
    addresses = {board.API + str(issue) for issue in threads.values()} | {board.API + "29"}
    aliases = defaultdict(set)
    for row in comments.values():
        address = row.get("issue_url")
        if isinstance(address, str) and address in addresses and isinstance(row.get("body"), str):
            account, login = claimant(row)
            if account and login:
                aliases[login].add(account)
    claims, board_links = defaultdict(dict), defaultdict(set)
    untagged = {}
    latest, reviews, linked_reviews = {}, {}, {}
    for number, row in sorted(comments.items()):
        body = row.get("body")
        if not isinstance(body, str) or not isinstance(row.get("issue_url"), str):
            report("invalid_comment", comment=number)
            incomplete = True
            continue
        keys = set(marker_lines(body))
        if not keys and row["issue_url"] in addresses and row["issue_url"] != board.API + "29":
            # Plain links on a task thread provide context but never establish a review.
            for pull in links(body, "pull"):
                untagged[row["issue_url"], pull] = number
        if keys - tasks.keys():
            report("unknown_task", comment=number, count=len(keys - tasks.keys()))
        event, _ = board._notice(body)
        for key in sorted(keys & tasks.keys()):
            issue = threads[key]
            refs = dict(task=key, issue=issue, comment=number)
            if row["issue_url"] not in (board.API + str(issue), board.API + "29"):
                report("wrong_thread", **refs)
                continue
            if issues.get(issue, {}).get("state") == "closed":
                continue
            refs_to_pulls = links(body, "pull")
            board_links[key].update(refs_to_pulls)
            if not event:
                report("ambiguous_notice", **refs)
                uncertain.add(issue)
                continue
            latest[key] = number
            if event == "review":
                reviews[key] = number
                for pull in refs_to_pulls:
                    linked_reviews[key, pull] = number
            if event in ("review", "handoff", "release", "complete"):
                report(event, **refs)
            if event in ("claim", "release", "handoff"):
                actor, login = claimant(row)
                if actor is None and login:
                    if len(aliases[login]) > 1:
                        report("ambiguous_claimant", **refs)
                        uncertain.add(issue)
                        continue
                    actor = next(iter(aliases[login]), login)
                if actor is None:
                    report("missing_claimant", **refs)
                    uncertain.add(issue)
                elif event == "claim":
                    claims[key][actor] = number
                elif claims[key].pop(actor, None) is None:
                    report("unmatched_" + event, **refs)

    active = set()
    for number, row in sorted(pulls.items()):
        if row.get("state") == "closed":
            continue
        if row.get("state") != "open":
            report("unknown_pull_state", pull=number)
            incomplete = True
            continue
        try:
            keys = announce(row)
        except ValueError:
            report("invalid_pull", pull=number)
            incomplete = True
            continue
        kind = "draft" if row.get("draft") is True else "pull"
        if type(row.get("draft")) is not bool:
            report("unknown_draft_state", pull=number)
        if keys - tasks.keys():
            report("unknown_task", pull=number, count=len(keys - tasks.keys()))
        refs_to_issues = links(row.get("body") or "", "issue")
        if not keys & tasks.keys():
            report(kind + "_without_task", pull=number)
            # A board marker cannot supply the missing PR marker. Either kind of
            # reciprocal link leaves the issue's activity uncertain.
            for key, issue in threads.items():
                if str(issue) in refs_to_issues and (
                        str(number) in board_links.get(key, ())
                        or (board.API + str(issue), str(number)) in untagged):
                    uncertain.add(issue)
        for key in sorted(keys & tasks.keys()):
            issue = threads[key]
            refs = dict(task=key, issue=issue, pull=number)
            active.add(key)
            if issues.get(issue, {}).get("state") == "closed":
                report("open_pull_closed_issue", **refs)
                continue
            if str(issue) not in refs_to_issues:
                report(kind + "_missing_issue_link", **refs)
            if str(number) not in board_links[key] and has_comments:
                plain = untagged.get((board.API + str(issue), str(number)))
                if plain:
                    report("untagged_pull_link", comment=plain, **refs)
                else:
                    report("pull_link_unseen_on_board", **refs)
            comment = linked_reviews.get((key, str(number)))
            if comment:
                reviewed = timestamp(comments[comment].get("created_at"))
                updated = timestamp(row.get("updated_at"))
                if not (reviewed and updated):
                    report("review_time_unknown", comment=comment, **refs)
                elif updated > reviewed:
                    report("pull_updated_after_review", comment=comment, **refs)

    for key in sorted(set(latest) | active):
        refs = dict(task=key, issue=threads[key])
        if threads[key] not in issues:
            report("issue_unseen", **refs)
        if key in reviews and latest[key] > reviews[key]:
            report("notice_after_review", comments=[reviews[key], latest[key]], **refs)
        if len(claims[key]) > 1:
            report("multiple_claimants", comments=sorted(claims[key].values()), count=len(claims[key]), **refs)

    active.update(key for key, by_user in claims.items() if by_user)
    if incomplete:
        uncertain.update(threads.values())
    check_issues(threads, issues, {threads[key] for key in active}, uncertain, report)
    return dict(counts=counts, review=review)


class ExportParser(argparse.ArgumentParser):
    def error(self, message):
        # Default argparse diagnostics can expose unrecognized arguments and local paths.
        self.exit(2, "Check export arguments with python3 tools/board_reconcile.py --help.\n")


def main():
    parser = ExportParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    for name in ("comments", "issues", "pulls"):
        parser.add_argument("--" + name, metavar="FILE", action="append", default=[])
    args = vars(parser.parse_args())
    if sum(paths.count("-") for paths in args.values()) > 1:
        parser.exit(2, "Use stdin for only one export.\n")
    try:
        tasks, _ = load_graph(Path(__file__).resolve().parents[1])
        feeds = {kind: exports(paths) for kind, paths in args.items() if paths}
        result = reconcile(tasks, **feeds)
        print(json.dumps(result, sort_keys=True, indent=2))
    except (OSError, ValueError, TypeError, KeyError, RecursionError):
        parser.exit(1, "Cannot read the trusted task index or JSON exports.\n")


if __name__ == "__main__":
    main()
