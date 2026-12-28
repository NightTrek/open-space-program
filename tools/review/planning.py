"""Plan checks using the trusted context map, task graph and journey registry."""
from collections import defaultdict
from pathlib import PurePosixPath
import re

from contexts import Project, references
from suites import Registry
from work.manifests import load_graph
from work.scopes import ScopeIndex, overlap

from . import declarations
from .changes import ReviewError, collect


CLAIM_STORE = ["tools/work/claims.py", "tools/work/ledger.py"]

# Some model checks have separate offline tests of the observation or model itself.
FORMAL = {
    "claims": ("test_claims.py", [*CLAIM_STORE, "tools/work/scopes.py", "tools/tasks.py"]),
    "propellant": ("test_check.py", ["core/propellants", "core/rigid/propulsion.gd", "core/rigid/craft.gd"]),
    "staging": (None, [
        "core/rigid/assembly.gd", "core/rigid/structure.gd", "core/rigid/craft.gd",
        "core/flightline/runway.gd", "core/flightline/flight.gd",
    ]),
    "coast": ("test_check.py", [
        "core/rigid/orbit.gd", "core/rigid/craft.gd", "core/projection", "core/flight/conic.gd",
        "core/flight/escape.gd",
    ]),
}

# The replay runner checks both production observations and expected failures.
REPLAYS = {
    "berthing": ("test_model.py", [
        "core/berthing", "core/flightline/berth_records.gd", "core/flightline/berths.gd",
        "core/flightline/runway.gd", "core/flightline/workshop.gd", "client/flightline/checkpoint.gd",
    ]),
    "editor_history": ("test_model.py", ["core/drafting/plan.gd", "core/drafting/library.gd"]),
    "review": ("test_review.py", ["tools/review_evidence", "tools/test_review_evidence.py"]),
}

GUIDES = [
    "AGENTS.md", "CONTRIBUTING.md", "README.md", "docs/developer-experience.md",
    "docs/10-verification.md", "docs/11-contributors.md", "docs/agent-coordination.md",
    "docs/proposals/review-practice.md", "docs/review/plan.md", ".agents/skills",
    ".codex/agents", ".github/pull_request_template.md", "docs/early-feedback.md",
    "verification/propellant/README.md",
]

# The trusted checkout supplies script names. A proposed path only selects a match.
NESTED_TESTS = {
    "tools/devtools/test_guide.py": GUIDES,
    "tools/devtools/test_exercise.py": ["tools/devtools/exercise.py", *CLAIM_STORE],
    "tools/devtools/test_packet.py": ["tools/devtools/packet.py"],
    "tools/devtools/test_processes.py": CLAIM_STORE,
    "tools/devtools/test_quick.py": ["tools/devtools/quick.py"],
    "tools/benchmarks/fleet/test_run.py": ["tools/benchmarks/fleet/run.py"],
    "verification/thermal_balance/test_balance.py": [
        "verification/thermal_balance/balance.py", "verification/thermal_balance/check.py",
    ],
}

# Tool-level checks live outside the Godot suite registry.
FRAME_GUIDE = "docs/review/flight-frames.md"
TOOLS = {
    "check": ["tools/evidence.py", "tools/suites.py", "tests/suites"],
    "contexts": ["contexts"],
    "tasks": ["tasks", "tools/work"],
    "claim_generations": CLAIM_STORE,
    "desktop": ["tools/desktop", "export_presets.cfg"],
    "package_inventory": ["tools/desktop.py"],
    "registry_diff": ["tools/suites.py"],
    "parallel": ["tools/work/batches.py"],
    "review": ["tools/review", "tools/devtools/options.py"],
    "review_evidence": [
        "tools/review_evidence", "verification/review", "tools/devtools/options.py",
        "tools/flight_frames.py", "tools/test_flight_frames.py", FRAME_GUIDE,
    ],
    "flight_frames": [
        FRAME_GUIDE, "tools/evidence.py", "tools/suites.py", "tools/devtools/options.py",
        "tools/review_evidence/__init__.py", "tools/review_evidence/bundle.py",
        "tools/review_evidence/state.py", "tests/suites/drafting/assembly_shelf.json",
    ],
    "doctor": [], "first_failure": ["tools/suites.py"], "journey_card": [],
    "live_check": ["tools/check.py", "tools/first_failure.py", "tools/suites.py"],
    "board": [], "pulls": [], "schedule": [],
    "board_reconcile": ["tools/board.py", "tools/pulls.py", "tools/work/manifests.py"],
}

# Observed failures across contexts can be more specific than static imports.
RENDERED_REGRESSIONS = {
    "client/program/palette.gd": ("berthing_ui", "BERTH_UI.band.ports.1",
                                  "PR #95 at 88c53cc · inspect the docking collar chooser"),
    "client/projection/chart.gd": ("burn_surface", "PROJUI.burn_surface.globe.orbit",
                                   "PR #298 at 3c192e64 · compare Ground track and Inertial map centres"),
}

INTEGRATION = [
    "python3 tools/verify.py --phase-timeout 0",
    "xvfb-run -a env LIBGL_ALWAYS_SOFTWARE=1 python3 tools/verify.py --rendered --phase-timeout 0",
    "python3 tools/dev.py self-test",
]


def related_paths(path):
    """Keep the original file and include the script its Godot sidecar belongs to."""
    if path.endswith((".gd.uid", ".gdshader.uid", ".gdshaderinc.uid", ".cs.uid")):
        return (path, path.removesuffix(".uid"))
    return (path,)


def task_matches(root, paths, selected):
    tasks, _ = load_graph(root)
    if selected is not None and selected not in tasks:
        raise ReviewError("Unknown task. Use a task ID from the trusted checkout.")
    index = ScopeIndex.from_records(tasks)
    matches = {path: sorted(index.affected(related_paths(path))) for path in paths}
    overlaps = {path: ids for path, ids in matches.items() if len(ids) > 1}
    outside = []
    relevant = {key for ids in matches.values() for key in ids}
    if selected:
        relevant.add(selected)
        scopes = tasks[selected]["paths"]
        outside = [path for path in paths if not any(PurePosixPath(p).is_relative_to(scope)
                                                     for p in related_paths(path) for scope in scopes)]

    links = {}
    for chapter in sorted((root / "docs").glob("*.md")):
        for i, line in enumerate(chapter.read_text(encoding="utf-8").splitlines(), 1):
            if heading := re.match(r"^#+\s+([A-Z]+-\d+)\b", line):
                links[heading[1]] = f"docs/{chapter.name}#L{i}"
    details = {}
    for key in sorted(relevant):
        goal = tasks[key]["goal"]
        details[key] = dict(goal=goal, requirement=links.get(goal),
                            paths=[p for p in paths if key in matches[p]])
    return details, overlaps, outside


def focused(root, project, registry, paths, impact, removed, risks, gaps):
    """Prioritize changed tests, then direct imports and a local domain example."""
    focus, imports = {}, defaultdict(list)
    candidates = {}
    for name, entry in registry.suites.items():
        script = "tests/" + entry.script
        manifest = "tests/suites/" + entry.manifest
        if name in removed or script in removed or not (root / script).is_file():
            if name in impact["suites"] or script in paths or manifest in paths:
                gaps.append(f"Confirm a replacement for {name} before relying on its coverage.")
            continue
        candidates[name] = entry
        if script in paths or manifest in paths:
            focus[name] = "changed test or declaration"
        if name in impact["suites"]:
            text = (root / script).read_text(encoding="utf-8")
            for resource in references(text, script):
                if resource in paths:
                    imports[resource].append(name)

    for path, (name, case, note) in RENDERED_REGRESSIONS.items():
        if overlap(paths, [path]):
            if name in candidates and case in candidates[name].evidence:
                focus[name] = f"{case} · {note}"
                risks.append(f"{focus[name]}.")
            else:
                gaps.append(f"Cannot locate {case} in the trusted {name} suite.")

    owners = {key: [s for s in project.contexts[key]["suites"] if s in candidates]
              for key in impact["direct"]}
    for path in paths:
        for key in sorted(project.impacts.affected([path])):
            local = owners[key]
            stem = PurePosixPath(path).stem
            if stem in local:
                focus.setdefault(stem, f"matches {path}")
            if names := imports.get(path):
                name = next((name for name in local if name in names), names[0])
                focus.setdefault(name, f"references {path}")
    for key, local in owners.items():
        if not local:
            gaps.append(f"No registered local suite for {key}.")
        elif not focus.keys() & set(local):
            focus[local[0]] = f"declared by {key}"
    details, commands = {}, []
    for name, reason in focus.items():
        details[name] = dict(reason=reason, script="tests/" + candidates[name].script)
        commands.append(f"python3 tools/check.py --suite {name}")
        if candidates[name].evidence:
            commands.append(f"python3 tools/check.py --rendered --suite {name}")
    return details, commands


def supporting_checks(paths, *, journeys=()):
    """Offer individual offline checks, selected game journeys and then the wider sweep."""
    commands = []
    for script, scopes in NESTED_TESTS.items():
        if overlap(paths, [script, *scopes]):
            commands.append(f"python3 -B {script}")
    for name, extras in TOOLS.items():
        if overlap(paths, [f"tools/{name}.py", f"tools/test_{name}.py", *extras]):
            commands.append(f"python3 -B tools/test_{name}.py")

    formal = []
    for name, (test, scopes) in FORMAL.items():
        if overlap(paths, [f"verification/{name}", *scopes]):
            if test:
                commands.append(f"python3 -B verification/{name}/{test}")
            formal.append(f"python3 -B verification/{name}/check.py")
    for name, (test, scopes) in REPLAYS.items():
        if overlap(paths, [f"verification/{name}", *scopes]):
            commands.append(f"python3 -B verification/{name}/{test}")
            formal.append(f"python3 tools/dev.py proof --only {name}")
    driver = overlap(paths, ["verification/run.py", "verification/replays.py"])
    runner = driver or overlap(paths, ["verification/solver.py", "verification/test_run.py"])
    replays = driver or overlap(paths, ["verification/test_replays.py"])
    if runner:
        commands.append("python3 -B verification/test_run.py")
    if replays:
        commands.append("python3 -B verification/test_replays.py")
    if formal or runner or replays or "verification/README.md" in paths:
        formal.append("python3 tools/dev.py proof --all --prove")
    contributor_tools = overlap(paths, ["tools/dev.py", "tools/test_dev.py", "tools/devtools"])
    if contributor_tools:
        commands.append("python3 -B tools/test_dev.py")
    commands.extend(journeys)
    if contributor_tools:
        commands.append("python3 tools/dev.py quick")
    return commands, formal


def plan(root, args):
    comparison, changes, gaps = collect(root, args)
    paths = sorted({row[key] for row in changes for key in ("path", "previous") if key in row})
    tasks, overlaps, outside = task_matches(root, paths, args.task)
    related = sorted({p for path in paths for p in related_paths(path)})
    try:
        registry = Registry.read(root / "tests", must_exist=False)
        project = Project(root)
        impact = project.impact(related)
        unassigned = set(impact["unassigned"])
        impact["unassigned"] = [p for p in paths if unassigned.issuperset(related_paths(p))]
        contracts = sorted({path for key in impact["direct"] for path in project.contexts[key]["api"]
                            if path in paths})
    except (ValueError, KeyError, TypeError, OSError):
        gaps.append("Trusted context or suite data unavailable. Inspect the map and declarations.")
        registry = None
        impact = dict(direct=[], downstream=[], suites=[], unassigned=paths)
        contracts = []
    risks = []
    removed = declarations.inspect(root, comparison, changes, registry.suites if registry else {}, risks, gaps)
    for row in changes:
        if row["status"] in ("R", "D"):
            path = row.get("previous", row["path"])
            removed.add(path)
            if path.startswith("tests/") and path.endswith(".gd"):
                risks.append(f"Check replacement coverage for {path}.")
    if contracts:
        risks.append("Review public contracts with their consumers.")
    if overlap(paths, ["client/storage", "core/storage", "core/persistence", "core/commerce",
                       "LICENSE", ".github", "project.godot", "docs/constraint-review.md"]):
        risks.append("Check compatibility and request independent review for shared changes.")
    if overlap(paths, ["contexts", "tests/suites", "tasks"]):
        gaps.append("Metadata changed. Compare the candidate with the trusted map.")
    if impact["unassigned"]:
        gaps.append("Review paths outside the context map separately.")
    focus, journeys = {}, []
    if registry:
        focus, journeys = focused(root, project, registry, related, impact, removed, risks, gaps)
    commands, formal = supporting_checks(related, journeys=journeys)
    if paths and not commands and not formal:
        gaps.append("No focused check identified. Choose a manual example.")
    return dict(checks_run=False, comparison=comparison, changes=changes, paths=paths, impact=impact,
                task=args.task, tasks=tasks, overlaps=overlaps, outside_task=outside,
                contracts=contracts, risks=risks, gaps=gaps, focus=focus,
                commands=dict(focused=commands, formal=formal, integration=INTEGRATION if paths else []))
