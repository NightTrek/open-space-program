"""Check contributor examples as data. Never run a command from a guide."""
import json
from pathlib import Path
import re
import shlex
import sys
import tempfile
import unittest
from urllib.parse import unquote, urlsplit

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))
from suites import Registry

SKILLS = ".agents/skills/orbit-*/SKILL.md"
GUIDES = ("README.md", "AGENTS.md", "CONTRIBUTING.md", "docs/developer-experience.md",
          "docs/early-feedback.md", "verification/propellant/README.md",
          "docs/10-verification.md", "docs/11-contributors.md", "docs/agent-coordination.md",
          ".github/pull_request_template.md",
          "docs/proposals/review-practice.md", "docs/review/plan.md", SKILLS,
          ".agents/skills/orbit-*/references/*.md")
SCRIPT = re.compile(r"(?<![\w./])(?:tools|verification)/(?:[\w.-]+/)*[\w.-]+\.py\b")
SELECTORS = {"tools/check.py": "--suite", "tools/live_check.py": "--suite", "tools/dev.py": "focus"}


def literal_suites(span):
    """Only recognize a suite in the context of its own command. Never evaluate shell text."""
    words = shlex.shlex(span, posix=True, punctuation_chars=";&|")
    words.whitespace_split = True
    selector = None
    for word in words:
        if word == "--" or word.startswith((";", "&", "|")):
            selector = None
        elif selector is None:
            selector = SELECTORS.get(word.removeprefix("./"))
        elif word == selector:
            yield next(words, "")
        elif selector == "--suite" and word.startswith("--suite="):
            yield word.removeprefix("--suite=")
        elif selector == "focus":
            # Other dev.py subcommands do not name a suite.
            selector = None


def focused_suites(line):
    """Check literal shell examples, inline code and the live viewer's JSON example."""
    if field := re.match(r'\s*"command"\s*:\s*', line):
        try:
            line, _ = json.JSONDecoder().raw_decode(line[field.end():])
        except json.JSONDecodeError:
            return
        if not isinstance(line, str):
            return
    for span in line.split("`"):
        if any(path in span for path in SELECTORS):
            try:
                for suite in literal_suites(span):
                    if re.fullmatch(r"[A-Za-z0-9_][\w.-]*", suite):
                        yield suite
            except ValueError:
                # The surrounding prose can contain unpaired quotes.
                continue


def stale_pr_examples(guide, page):
    """Compare PR examples to the two assignments in the guide, without evaluating shell text."""
    assigned = {ref: name for name, ref in re.findall(
        r"(?m)^(\w+)=[^\n]*?\$\{?(TARGET_REF|CHANGE_REF)\b", guide.read_text(encoding="utf-8"))}
    if set(assigned) != {"TARGET_REF", "CHANGE_REF"}:
        yield "Missing PR revision assignments in the guide"
        return
    expected = {"base": assigned["TARGET_REF"], "head": assigned["CHANGE_REF"]}
    found = False
    for number, line in enumerate(page.read_text(encoding="utf-8").splitlines(), 1):
        for command in re.findall(r"tools/dev\.py\s+review\b[^`]*", line):
            if not re.search(r"--(?:base|head)\b", command):
                continue
            found = True
            refs = dict(re.findall(r'--(base|head)(?:\s+|=)"?\$\{?(\w+)', command))
            for option, name in expected.items():
                if refs.get(option) != name:
                    yield f"{number} expected ${name}"
    if not found:
        yield "Missing PR comparison"


def simple_headings(page):
    """GitHub fragments for the plain hash headings used by the local guides."""
    for title in re.findall(r"(?m)^#{1,6}[ \t]+(.+)$", page.read_text(encoding="utf-8")):
        yield re.sub(r"[^\w -]", "", title.strip().lower()).replace(" ", "-")


def stale_references(root, page, suites):
    """Report the line and stale target. Resolve links from the page and commands from the checkout."""
    pending = []
    for number, line in enumerate(page.read_text(encoding="utf-8").splitlines(), 1):
        for link in re.findall(r"\]\(\s*<?([^>\s)]+)", line):
            url = urlsplit(link)
            path = unquote(url.path)
            if url.scheme or url.netloc or Path(path).is_absolute():
                continue
            target = page.parent / path if path else page
            if not target.exists():
                yield f"{number} {path}"
            elif (target.suffix == ".md" and re.fullmatch(r"[a-z0-9_-]+", url.fragment)
                  and target.resolve().is_relative_to(root.resolve()) and target.is_file()
                  and url.fragment not in simple_headings(target)):
                yield f"{number} {link}"
        for script in SCRIPT.findall(line):
            if not (root / script).is_file():
                yield f"{number} {script}"
        if line.endswith("\\"):
            pending.append(line[:-1])
            continue
        first = number - len(pending)
        command = "".join(pending) + line
        pending.clear()
        for suite in focused_suites(command):
            if suite not in ("SUITE", "SUITE_NAME", "NAME") and suite not in suites:
                yield f"{first} {suite}"


class GuideTests(unittest.TestCase):
    def test_links_scripts_and_focused_suites(self):
        suites = Registry.read(ROOT / "tests").suites
        for pattern in GUIDES:
            for page in ROOT.glob(pattern):
                with self.subTest(page=page.relative_to(ROOT)):
                    self.assertEqual(list(stale_references(ROOT, page, suites)), [])

    def test_pr_examples_use_local_revision_variables_from_the_guide(self):
        guide = ROOT / "docs/developer-experience.md"
        for page in (guide, ROOT / "AGENTS.md", ROOT / ".agents/skills/orbit-review/SKILL.md"):
            with self.subTest(page=page.relative_to(ROOT)):
                self.assertEqual(list(stale_pr_examples(guide, page)), [])

    def test_integration_head_cannot_replace_the_pr_tip(self):
        with tempfile.TemporaryDirectory() as work:
            root = Path(work)
            guide = root / "guide.md"
            guide.write_text('BASE=$(git rev-parse "$TARGET_REF")\nPR_HEAD=$(git rev-parse "$CHANGE_REF")\n'
                             'HEAD=$(git rev-parse HEAD)\n', encoding="utf-8")
            page = root / "AGENTS.md"
            example = 'Compare with `python3 tools/dev.py review --base "$BASE" --head "$PR_HEAD"`.\n'
            page.write_text(example, encoding="utf-8")
            self.assertEqual(list(stale_pr_examples(guide, page)), [])
            for name in ("BASE", "PR_HEAD"):
                with self.subTest(name=name):
                    page.write_text(example.replace("$" + name, "$HEAD"), encoding="utf-8")
                    self.assertEqual(list(stale_pr_examples(guide, page)), [f"1 expected ${name}"])

    def test_renamed_heading_breaks_local_links_even_when_the_file_exists(self):
        with tempfile.TemporaryDirectory() as work:
            root = Path(work)
            page = root / "example.md"
            (root / "flight.md").write_text("## UI-01 · Operating under pressure\n", encoding="utf-8")
            page.write_text("## Local checks\n[Here](#local-checks) [Old](#removed)\n"
                            "[Good](flight.md#ui-01--operating-under-pressure)\n"
                            "[Old](flight.md#renamed) [Web](https://example.org/#ignored)\n", encoding="utf-8")
            self.assertEqual(list(stale_references(root, page, {})), ["2 #removed", "4 flight.md#renamed"])

    def test_skill_metadata_and_invocation(self):
        for page in ROOT.glob(SKILLS):
            name = page.parent.name
            with self.subTest(skill=name):
                header, separator, _ = page.read_text(encoding="utf-8").partition("\n---\n")
                self.assertTrue(header.startswith("---\n") and separator)
                metadata = dict(re.findall(r"^(name|description):[ \t]*(.*)$", header, re.MULTILINE))
                self.assertEqual(metadata.get("name", "").strip(" '\""), name)
                self.assertTrue(metadata.get("description", "").strip(" '\""))
                ui = page.parent / "agents/openai.yaml"
                if ui.exists():
                    invocation = re.escape("$" + name) + r"(?![\w-])"
                    self.assertRegex(ui.read_text(encoding="utf-8"), r"(?m)^[ \t]*default_prompt:.*" + invocation)

    def test_agent_presets(self):
        try:
            import tomllib
        except ImportError:
            self.skipTest("TOML inspection needs Python 3.11 or later")
        for path in ROOT.glob(".codex/agents/*.toml"):
            preset = tomllib.loads(path.read_text(encoding="utf-8"))
            for key in ("name", "description", "developer_instructions"):
                with self.subTest(preset=path.name, key=key):
                    self.assertIsInstance(preset.get(key), str)
                    self.assertTrue(preset[key].strip())

    def test_live_and_saved_commands_share_the_suite_registry(self):
        with tempfile.TemporaryDirectory() as work:
            root = Path(work)
            (root / "tools").mkdir()
            for name in ("check", "live_check"):
                (root / f"tools/{name}.py").write_text("raise SystemExit(1)", encoding="utf-8")
            page = root / "example.md"
            page.write_text(
                "[Observer](removed.md)\n"
                "python3 -B tools/live_check.py --suite retired\n"
                "python3 tools/live_check.py --jobs 2 --rendered --suite='old_view'\n"
                "python3 tools/check.py -j 2 --phase-timeout 0 --suite old_saved\n"
                "python3 tools/live_check.py --jobs 2 \\\n"
                "  --suite old_multiline\n"
                '  "command": "python3 tools/check.py --suite archived --report fresh.json"\n'
                "python3 tools/live_check.py --report 'out --suite file' --suite current\n"
                "python3 tools/live_check.py --suite \"$SUITE\"\n"
                "python3 tools/check.py --rendered # --suite comment\n"
                "python3 tools/live_check.py --list-suites && other --suite unrelated\n"
                "Try `tools/live_check.py` with `--suite`.\n"
                "Use `tools/check.py --suite current` and `tools/live_check.py --suite old_inline`.\n",
                encoding="utf-8")
            self.assertEqual(list(stale_references(root, page, {"current"})),
                             ["1 removed.md", "2 retired", "3 old_view", "4 old_saved",
                              "5 old_multiline", "7 archived", "13 old_inline"])

    def test_command_boundaries_and_last_json_argument(self):
        for line in (
            '"command": "python3 tools/check.py --suite retired"',
            '"command": "python3 tools/live_check.py --suite \\"retired\\"",',
            "python3 ./tools/live_check.py --suite=retired",
            "python3 tools/check.py --report tools/dev.py --suite retired",
            "python3 tools/dev.py focus 'retired' --rendered",
            "python3 tools/check.py --suite current && python3 tools/live_check.py --suite retired",
            "python3 tools/check.py --report 'out tools/check.py --suite ignored file' --suite retired",
        ):
            with self.subTest(line=line):
                self.assertEqual(list(focused_suites(line))[-1:], ["retired"])
        for line in ("python3 tools/live_check.py --report 'out tools/check.py --suite ignored file'",
                     "python3 tools/check.py --list-suites # tools/check.py --suite ignored",
                     "python3 tools/dev.py review --path focus ignored",
                     "python3 tools/check.py --list-suites && other --suite ignored"):
            with self.subTest(line=line):
                self.assertEqual(list(focused_suites(line)), [])

    def test_retired_suite_and_missing_files_are_reported(self):
        with tempfile.TemporaryDirectory() as work:
            root = Path(work)
            (root / "tools").mkdir()
            (root / "tools/dev.py").write_text("raise SystemExit(1)", encoding="utf-8")
            page = root / "example.md"
            page.write_text("[Plan](missing.md#review) [External](https://example.org)\n"
                            "python3 tools/dev.py focus previous_name\n"
                            "python3 tools/dev.py focus SUITE\n"
                            "python3 -B verification/old.py\n"
                            "python3 tools/check.py --suite renamed\n"
                            "python3 tools/dev.py focus current_name\n", encoding="utf-8")
            self.assertEqual(list(stale_references(root, page, {"current_name"})),
                             ["1 missing.md", "2 previous_name", "4 verification/old.py",
                              "5 tools/check.py", "5 renamed"])


if __name__ == "__main__":
    unittest.main()
