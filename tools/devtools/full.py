"""Run the three Flight checks locally from an isolated snapshot of trusted HEAD."""
from dataclasses import asdict
import hashlib
import json
from pathlib import Path
import shlex
import shutil
import subprocess
import sys
import tempfile
from uuid import uuid4
from zipfile import ZipFile, BadZipFile

from devtools import production
from review_evidence import Intake, inspect_bundle
from devtools.options import Once, Parser, UsageError
from suites import Registry

ROOT = Path(__file__).resolve().parents[2]


def git(*args):
    return subprocess.check_output(["git", "--no-replace-objects", "--no-optional-locks",
                                    "--git-dir=.git", "--work-tree=.", *args], cwd=ROOT,
                                   stderr=subprocess.DEVNULL)


def resolve(name, kind="commit"):
    return git("rev-parse", "--verify", "--end-of-options", name + "^{" + kind + "}").decode().strip()


def snapshot(commit: str, folder: Path):
    """Materialize tracked regular files and verify every blob against the pinned tree."""
    folder = folder.resolve()
    project = folder / "source"
    project.mkdir()
    archive = folder / "snapshot.zip"
    git("-c", "core.autocrlf=false", "archive", "--format=zip", "--output", str(archive), commit)
    # export-ignore, export-subst and platform conversions could change test inputs.
    with ZipFile(archive) as source:
        for record in git("ls-tree", "-r", "-z", commit).split(b"\0"):
            if not record:
                continue
            fields, raw = record.split(b"\t", 1)
            mode, _, oid = fields.split()
            name = raw.decode("utf-8")
            target = project / name
            if (mode not in (b"100644", b"100755") or "\\" in name
                    or not target.resolve().is_relative_to(project)):
                raise ValueError("Unsupported Git entry")
            data = source.read(name)
            digest = hashlib.new("sha1" if len(oid) == 40 else "sha256", usedforsecurity=False)
            digest.update(b"blob %d\0" % len(data))
            digest.update(data)
            if digest.hexdigest().encode() != oid:
                raise ValueError("Export does not match the Git tree")
            target.parent.mkdir(parents=True, exist_ok=True)
            with target.open("xb") as file:
                file.write(data)
            if mode == b"100755":
                target.chmod(0o755)
    return project


def plan(jobs):
    command = ["python3", "-B", "tools/verify.py", "--phase-timeout", "0", "--jobs", str(jobs)]
    return [command, [*command, "--rendered"], list(production.COMMAND)]


def execute(project, command, profile):
    if command[0] == "python3":
        subprocess.run([sys.executable, *command[1:]], cwd=project, check=True)
        return
    production.launch(project, project / "reports/checkride.log", profile)


def run(args, commands):
    stage = "locate the project Git checkout. Use a clone or linked worktree"
    try:
        commit = resolve("HEAD")
        stage = "test a dirty checkout. Commit reviewed inputs or use a clean worktree"
        if git("status", "--porcelain", "--untracked-files=normal"):
            raise ValueError("Uncommitted inputs")
        stage = "locate --base and --head in the history of the tested commit"
        if args.head == "" or args.base == "":
            raise ValueError("Empty revision")
        base, head = (resolve(ref) if ref is not None else commit for ref in (args.base, args.head))
        for ref in (base, head):
            git("merge-base", "--is-ancestor", ref, commit)
        intake = Intake(base, head, resolve(commit, "tree"), uuid4().hex)
        stage = "create a new output directory. Choose an unused --out path"
        if args.out is None and (ROOT / "reports").is_symlink():
            raise ValueError("Implicit reports directory is a symbolic link")
        out = args.out or ROOT / "reports" / intake.attempt
        out.mkdir(mode=0o700, parents=True, exist_ok=False)
        identity = json.dumps(asdict(intake), indent=2)
        (out / "intake.json").write_text(identity + "\n", encoding="utf-8")
        print(identity, flush=True)
        stage = "snapshot the exact tree and read its test registry"
        with tempfile.TemporaryDirectory() as folder:
            project = snapshot(commit, Path(folder))
            stage = "load tests/suites and the registered scripts from this exact commit"
            # Bind the trusted launcher before starting either long verification stage.
            from check import profile
            registry = Registry.read(project / "tests")
            if (project / "reports").exists():
                raise ValueError("Expected no preexisting reports")
            try:
                for command in commands:
                    stage = "finish " + shlex.join(command)
                    print("Running", shlex.join(command), flush=True)
                    execute(project, command, profile)
            finally:
                # Leave failed reports available for diagnosis without publishing a receipt.
                if (project / "reports").is_dir():
                    shutil.move(project / "reports", out / "reports")
        stage = "check the complete reports and production log"
        bundle = inspect_bundle(out / "reports", registry)
        stage = "write a new receipt"
        with (out / "receipt.json").open("x", encoding="utf-8") as file:
            json.dump(bundle.manifest(intake), file, indent=2)
            file.write("\n")
        print(f"Passed {bundle.headless} headless and {bundle.rendered} rendered checks, "
              f"{bundle.images} screenshots and a production self-test.")
        print("Local output", "in --out" if args.out else f"reports/{intake.attempt}")
        print("Match the current base, head, tree and attempt independently before review.")
        return 0
    except (OSError, ValueError, KeyError, BadZipFile, subprocess.SubprocessError) as exc:
        print(f"Could not {stage} ({type(exc).__name__}). No new success attested.", file=sys.stderr)
        return 1


def main(argv=None):
    parser = Parser(prog="python3 tools/dev.py full", description=__doc__, allow_abbrev=False)
    parser.add_argument("--out", action=Once, type=Path, help="new private folder, default reports/<attempt>")
    parser.add_argument("--base", action=Once, help="expected target ancestor of the tested commit, default HEAD")
    parser.add_argument("--head", action=Once, help="expected change ancestor of the tested commit, default HEAD")
    parser.add_argument("--jobs", "-j", type=int, default=1, help="parallel game processes per mode")
    parser.add_argument("--plan", action="store_true", help="print the exact stages without executing them")
    try:
        args = parser.parse_args(argv)
        if args.jobs <= 0:
            raise UsageError("--jobs must be positive")
    except UsageError as exc:
        print(exc, file=sys.stderr)
        return 2
    commands = plan(args.jobs)
    if args.plan:
        print("No checks run. A real run needs a clean commit, Godot 4.7.2 stable and a display.")
        for command in commands:
            print(shlex.join(command))
        return 0
    return run(args, commands)
