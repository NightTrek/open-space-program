"""Print an offline checklist for a registered journey. No game or reports are opened."""
import argparse
import json
from pathlib import Path

from contexts import descriptions
from suites import Registry, source_file


ROOT = Path(__file__).resolve().parents[1]


def _description(script):
    """Use only the introductory comment, without loading the GDScript."""
    notes = []
    with script.open(encoding="utf-8") as source:
        for line in source:
            text = line.strip()
            if not notes and (not text or text.startswith("extends ")):
                continue
            if not text.startswith("#"):
                break
            notes.append(text.lstrip("#").strip())
    return " ".join(notes).strip()


def card(name, root=ROOT):
    # As in check.py --list-suites, only the selected script has to be present.
    tests = root / "tests"
    registry = Registry.read(tests, must_exist=False)
    if name not in registry.suites:
        raise ValueError(f"No test suite named {name!r}. List the choices with python3 tools/check.py --list-suites")
    suite = registry.suites[name]
    script = source_file(tests, suite.script)
    owners = [{"id": path.stem, "name": item["name"]} for path, item in descriptions(root)
              if name in item["suites"]]
    # Screenshot and preview cases already belong to suite.evidence. Show each
    # requirement once, separately from the minimum number of phase checks.
    observations = suite.evidence.difference(image.case for image in suite.images)
    command = f"python3 tools/check.py --suite {name}"
    # check.run also invokes workload() when this phase is present. It
    # records measurements separately from registered checks and images.
    workloads = []
    if any(phase.name == "bench" for phase in suite.phases):
        workloads.append({"script": "bench/run.gd", "args": ["--smoke"], "report": "berth",
                          "headless": "unsupported", "rendered": "smoke"})
    return {
        "status": "planned",
        "workloads": workloads,
        "suite": name,
        "manifest": "tests/suites/" + suite.manifest,
        "script": script.relative_to(root).as_posix(),
        "description": _description(script),
        "owners": sorted(owners, key=lambda owner: owner["id"]),
        "minimum_checks": suite.load,
        "phases": [{"id": phase.name, "minimum_checks": phase.minimum} for phase in suite.phases],
        "shared_profile": len(suite.phases) > 1,
        "rendered_observations": sorted(observations),
        "screenshots": [{"case": image.case, "preview": image.preview,
                         "path": f"reports/rendered-{name}.images/{image.filename}"}
                        for image in sorted(suite.images, key=lambda item: item.case)],
        "commands": {"headless": command, "rendered": command + " --rendered"},
    }


def readable(plan):
    lines = [f"{plan['suite']}    Planned only. No tests run or results inspected."]
    if plan["description"]:
        lines.append(plan["description"])
    lines.extend([f"Script    {plan['script']}", f"Manifest  {plan['manifest']}"])
    domains = ", ".join(f"{owner['name']} ({owner['id']})" for owner in plan["owners"])
    lines.append("Domains   " + (domains or "No domain mapping"))
    profile = (f"{len(plan['phases'])} registered phases in order, one shared disposable profile"
               if plan["shared_profile"] else "1 registered phase with a disposable profile")
    minimum = plan["minimum_checks"]
    lines.extend(["", f"{profile}    •    Minimum {minimum} {'check' if minimum == 1 else 'checks'}"])
    for phase in plan["phases"]:
        lines.append(f"  [ ] {phase['id']}    minimum {phase['minimum_checks']}")
    lines.extend(["", "Expected rendered evidence"])
    for workload in plan["workloads"]:
        invocation = " ".join([workload["script"], "--", *workload["args"]])
        lines.append(f"  [ ] Separate cold berth workload    {invocation}")
        lines.append(f"      Headless reports {workload['headless']} without frame times.")
        lines.append(f"      Rendered reports {workload['rendered']} with frame_ms and percentiles under {workload['report']}.")
    if not plan["workloads"] and not plan["rendered_observations"] and not plan["screenshots"]:
        lines.append("  None declared")
    for case in plan["rendered_observations"]:
        lines.append(f"  [ ] {case}    observation")
    for image in plan["screenshots"]:
        kind = "preview" if image["preview"] else "screenshot"
        lines.append(f"  [ ] {image['case']}    {kind}    {image['path']}")
    lines.extend(["", "Focused commands from the repository root",
                  "  " + plan["commands"]["headless"], "  " + plan["commands"]["rendered"]])
    return "\n".join(lines)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    target = parser.add_mutually_exclusive_group(required=True)
    target.add_argument("name", nargs="?", help="Suite name, e.g. sandbox_day")
    target.add_argument("--suite", metavar="NAME", help="Suite name as used by tools/check.py")
    parser.add_argument("--json", action="store_true", help="Print a machine-readable plan")
    args = parser.parse_args()
    try:
        plan = card(args.name or args.suite)
    except (OSError, ValueError, TypeError) as error:
        parser.exit(1, str(error).replace(str(ROOT) + "/", "") + "\n")
    print(json.dumps(plan, sort_keys=True) if args.json else readable(plan))


if __name__ == "__main__":
    main()
