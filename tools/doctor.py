"""Show offline checks for Linux. Only run the trusted GODOT executable (or godot on PATH) with --version."""
import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

if __name__ == "__main__":
    sys.dont_write_bytecode = True

import desktop


def engine_status(env):
    """Return a public status and whether the desktop builder accepts the version."""
    executable = shutil.which(env.get("GODOT", "godot"), path=env.get("PATH", ""))
    if not executable:
        return "missing", False
    try:
        # Even --version can populate font caches. Keep both the working directory
        # and the profile disposable and pass only the loader's environment.
        with tempfile.TemporaryDirectory() as home:
            child = {key: env[key] for key in ("PATH", "SYSTEMROOT", "WINDIR", "LD_LIBRARY_PATH") if key in env}
            child.update(HOME=home, USERPROFILE=home, APPDATA=home, LOCALAPPDATA=home,
                         XDG_DATA_HOME=home, XDG_CONFIG_HOME=home, XDG_CACHE_HOME=home)
            version = subprocess.check_output(
                [os.path.abspath(executable), "--version"], env=child, cwd=home, timeout=15,
                stdin=subprocess.DEVNULL, stderr=subprocess.DEVNULL).strip()
    except (OSError, ValueError, subprocess.SubprocessError):
        return "failed", False
    # check.py accepts the release prefix. desktop.py also requires a build suffix.
    required = desktop.VERSION.encode()
    if not version.startswith(required):
        return "mismatch", False
    return "compatible", version.startswith(required + b".")


def template_status(archive):
    if archive is None:
        return "not_supplied"
    try:
        if not archive.is_file():
            return "unavailable"
        with archive.open("rb") as stream:
            return "verified" if desktop.digest(stream) == desktop.TEMPLATES_SHA256 else "mismatch"
    except OSError:
        return "unavailable"


def report(env, archive=None):
    python = sys.version_info >= (3, 10)
    godot, desktop_version = engine_status(env)
    display = bool(env.get("DISPLAY") or env.get("WAYLAND_DISPLAY"))
    templates = template_status(archive)
    headless = python and godot == "compatible"
    packaging = python and desktop_version and templates == "verified" and "PATH" in env
    tips = []
    if not python:
        tips.append("Use Python 3.10 or later.")
    if godot != "compatible":
        tips.append(f"Put standard Godot {desktop.VERSION} on PATH or set GODOT to its absolute path.")
    elif not desktop_version:
        tips.append("Desktop packaging also needs a Godot build suffix after the release version.")
    if not display:
        tips.append("For rendered checks use an X11 or Wayland display. Headless checks need neither.")
    if "PATH" not in env:
        tips.append("Desktop packaging needs PATH.")
    if templates == "verified":
        tips.append("For optional packaging, set TEMPLATES to the verified archive path.")
    else:
        tips.append('Set TEMPLATES to the official .tpz archive path from docs/desktop.md, then run '
                    'python3 tools/doctor.py --templates "$TEMPLATES".')
    return {
        "schema": 1,
        "python": {"required": "3.10+", "compatible": python},
        "godot": {"required": desktop.VERSION, "status": godot},
        "display": "configured" if display else "missing",
        "templates": templates,
        "checks": {
            "source": {"ready": python, "command": "python3 tools/verify.py --list-suites"},
            "headless": {"ready": headless, "command": "python3 tools/verify.py"},
            "rendered": {"ready": headless and display, "command": "python3 tools/verify.py --rendered"},
            "desktop": {"ready": packaging, "command": 'python3 tools/desktop.py "$TEMPLATES"'},
        },
        "tips": tips,
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--json", action="store_true", help="Print a machine-readable report")
    parser.add_argument("--templates", type=Path, metavar="ARCHIVE",
                        help="Check a local export templates .tpz against the desktop builder's SHA-256")
    args = parser.parse_args()
    data = report(os.environ, args.templates)
    if args.json:
        print(json.dumps(data, sort_keys=True))
        return
    print("Offline prerequisites for Linux (no tests or display connection attempted)")
    python = "compatible" if data["python"]["compatible"] else "required"
    print(f"Python {data['python']['required']} {python}   "
          f"Godot {desktop.VERSION} {data['godot']['status']}   Display {data['display']}   "
          f"Templates {data['templates'].replace('_', ' ')}")
    for name, check in data["checks"].items():
        status = "ready" if check["ready"] else "needs setup"
        print(f"{name:10} {status:13} {check['command']}")
    for tip in data["tips"]:
        print(tip)


if __name__ == "__main__":
    main()
