"""Build desktop preview ZIPs offline with the standard Godot 4.7.2 release templates."""
import argparse
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "build"
APP = "OpenSpaceProgram"
VERSION = "4.7.2.stable"
TEMPLATES_SHA256 = "f298490b8d44d934be425a5a65a51bf15f422428b229a06a6e11d9ffea248011"
# Preset, archive suffix, release template, Godot output extension.
TARGETS = {
    "linux": ("Linux", "linux-x86_64", "linux_release.x86_64", ".x86_64"),
    "windows": ("Windows", "windows-x86_64", "windows_release_x86_64.exe", ".exe"),
    "macos": ("macOS", "macos-universal", "macos.zip", ".app"),
}


def digest(file):
    sha256 = hashlib.sha256()
    for chunk in iter(lambda: file.read(1024 * 1024), b""):
        sha256.update(chunk)
    return sha256.hexdigest()


def install(archive, directory, targets):
    with archive.open("rb") as file:
        if digest(file) != TEMPLATES_SHA256:
            raise ValueError(f"Expected official 4.7.2 stable export templates (SHA256 {TEMPLATES_SHA256})")
        directory.mkdir(parents=True)
        with zipfile.ZipFile(file) as templates:
            for name in ["version.txt"] + [target[2] for target in targets]:
                with templates.open("templates/" + name) as src, (directory / name).open("wb") as dst:
                    shutil.copyfileobj(src, dst)


def run(project, env, *args):
    command = [os.environ.get("GODOT", "godot"), "--headless", "--path", str(project), *args]
    result = subprocess.run(command, env=env, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    # Godot may report script errors while returning a successful process status.
    if result.returncode or "ERROR:" in result.stdout:
        raise ValueError(result.stdout)
    for line in result.stdout.splitlines():
        if "WARNING:" in line:
            print(line)
    return result.stdout.strip()


def package(tmp, env, target):
    preset, suffix, _, extension = target
    print(f"Exporting {preset}", flush=True)
    package = tmp / suffix / APP
    package.mkdir(parents=True)
    run(tmp / "game", env, "--export-release", preset, str(package / (APP + extension)))
    shutil.copyfile(ROOT / "LICENSE", package / "LICENSE.txt")
    shutil.copyfile(tmp / "GODOT-NOTICES.txt", package / "GODOT-NOTICES.txt")
    archive = tmp / f"open-space-program-{suffix}.zip"
    with zipfile.ZipFile(archive, "w", zipfile.ZIP_DEFLATED) as zip_file:
        for path in sorted(package.rglob("*")):
            if path.is_file():
                zip_file.write(path, path.relative_to(package.parent))
    return archive


def build(archive, targets):
    OUT.mkdir(exist_ok=True)
    with tempfile.TemporaryDirectory(dir=OUT) as work:
        tmp = Path(work)
        home = tmp / "home"
        env = dict(PATH=os.environ["PATH"], HOME=str(home), XDG_DATA_HOME=str(home / "data"),
                   XDG_CONFIG_HOME=str(home / "config"), XDG_CACHE_HOME=str(home / "cache"))
        templates = home / "data" / "godot" / "export_templates" / VERSION
        install(archive, templates, targets)
        (tmp / "project.godot").write_text("config_version=5\n")
        engine = run(tmp, env, "--version")
        if not engine.startswith(VERSION + "."):
            raise ValueError(f"Expected Godot {VERSION}, got {engine}")
        run(tmp, env, "--script", str(ROOT / "tools" / "desktop" / "notices.gd"))
        # Import in a disposable copy. No repository cache, tests or editor credentials enter the pack.
        game = tmp / "game"
        game.mkdir()
        for filename in ("project.godot", "export_presets.cfg"):
            shutil.copyfile(ROOT / filename, game / filename)
        for folder in ("client", "core", "fixtures"):
            shutil.copytree(ROOT / folder, game / folder, ignore=shutil.ignore_patterns(".*"))
        if TARGETS["macos"] in targets:
            # Insert the notices into this temporary template before Godot seals
            # the app. A file added to Resources after signing invalidates it.
            with zipfile.ZipFile(templates / "macos.zip", "a", zipfile.ZIP_DEFLATED) as mac:
                resources = "macos_template.app/Contents/Resources/"
                mac.write(ROOT / "LICENSE", resources + "LICENSE.txt")
                mac.write(tmp / "GODOT-NOTICES.txt", resources + "GODOT-NOTICES.txt")
            # Godot needs ETC2/ASTC imports for Apple Silicon even on texture-free projects.
            with (game / "project.godot").open("a") as project:
                project.write("\n[rendering]\ntextures/vram_compression/import_etc2_astc=true\n")
        run(game, env, "--import")
        artifacts = [package(tmp, env, target) for target in targets]
        sums = tmp / "SHA256SUMS"
        with sums.open("w") as stream:
            for path in artifacts:
                with path.open("rb") as file:
                    print(f"{digest(file)}  {path.name}", file=stream)
        for path in [*artifacts, sums]:
            path.replace(OUT / path.name)
            print(OUT / path.name)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("templates", type=Path, help="Godot_v4.7.2-stable_export_templates.tpz")
    parser.add_argument("--platform", choices=TARGETS, help="Only build this target (default: all three)")
    args = parser.parse_args()
    targets = [TARGETS[args.platform]] if args.platform else list(TARGETS.values())
    try:
        build(args.templates, targets)
    except (OSError, ValueError, zipfile.BadZipFile, KeyError) as err:
        parser.exit(1, f"Desktop export failed: {err}\n")


if __name__ == "__main__":
    main()
