"""Run a native exported game from a new scratch directory, without the editor."""
import argparse
import hashlib
import os
from pathlib import Path
import platform
import plistlib
import subprocess
import tempfile
import zipfile


def play(archive, rendered):
    suffix = {"Darwin": "macos-universal", "Windows": "windows-x86_64", "Linux": "linux-x86_64"}
    system = platform.system()
    filename = f"open-space-program-{suffix[system]}.zip"
    package = archive / filename
    actual = hashlib.sha256(package.read_bytes()).hexdigest()
    if f"{actual}  {filename}" not in (archive / "SHA256SUMS").read_text().splitlines():
        raise ValueError(f"{filename} does not match the manifest")
    with tempfile.TemporaryDirectory() as work:
        scratch = Path(work)
        if system == "Windows":
            with zipfile.ZipFile(package) as exported:
                exported.extractall(scratch)
            exe = scratch / "OpenSpaceProgram/OpenSpaceProgram.exe"
        else:
            subprocess.run(["unzip", "-q", str(package.resolve()), "-d", work], check=True)
            exe = scratch / "OpenSpaceProgram/OpenSpaceProgram.x86_64"
            if system == "Darwin":
                app = scratch / "OpenSpaceProgram/OpenSpaceProgram.app"
                subprocess.run(["codesign", "--verify", "--deep", "--strict", str(app)], check=True)
                info = plistlib.loads((app / "Contents/Info.plist").read_bytes())
                exe = app / "Contents/MacOS" / info["CFBundleExecutable"]
        home = scratch / "home"
        home.mkdir()
        log = scratch / "flight.log"
        env = dict(os.environ, HOME=str(home), APPDATA=str(home), USERPROFILE=str(home),
                   XDG_DATA_HOME=str(home), XDG_CONFIG_HOME=str(home), XDG_CACHE_HOME=str(home))
        driver = ["--audio-driver", "Dummy"] if rendered else ["--headless"]
        result = subprocess.run([str(exe), *driver, "--log-file", str(log), "--", "--self-test"],
                                cwd=work, env=env, stdout=subprocess.PIPE,
                                stderr=subprocess.STDOUT, text=True, errors="replace")
        output = result.stdout
        if log.is_file():
            output += "\n" + log.read_text(encoding="utf-8", errors="replace")
        print(system, platform.machine(), filename, actual)
        print(output)
        if result.returncode or "SELF-TEST PASS" not in output or "ERROR:" in output:
            raise RuntimeError(f"Native flight failed, process exit {result.returncode}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--archives", type=Path, default=Path(__file__).resolve().parents[2] / "build")
    parser.add_argument("--rendered", action="store_true")
    args = parser.parse_args()
    play(args.archives, args.rendered)
