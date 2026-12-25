"""Inspect exported desktop archives without installing them or running executables."""
import argparse
import hashlib
import os
from pathlib import Path
import plistlib
import struct
import subprocess
import tempfile
import zipfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
OUT = ROOT / "build"
APP = "OpenSpaceProgram"
MAC = f"{APP}.app/Contents"
TARGETS = {
    "linux": ("linux-x86_64", APP + ".x86_64"),
    "windows": ("windows-x86_64", APP + ".exe"),
    "macos": ("macos-universal", None),
}


def require(condition, reason):
    if not condition:
        raise ValueError(reason)


def check_binary(archive, platform, binary):
    info = archive.getinfo(f"{APP}/{binary}")
    if platform != "windows":
        require(info.external_attr >> 16 & 0o111, "Lost executable permissions")
    with archive.open(info) as file:
        header = file.read(4096)
    if platform == "linux":
        require(header[:6] == b"\x7fELF\x02\x01" and header[18:20] == b"\x3e\0", "Expected ELF x64")
    elif platform == "windows":
        pe = struct.unpack_from("<I", header, 60)[0]
        require(header[:2] == b"MZ" and header[pe:pe+6] == b"PE\0\0\x64\x86", "Expected PE x64")
    else:
        magic, count = struct.unpack_from(">II", header)
        require(magic == 0xCAFEBABE and count == 2, "Expected universal macOS binary")
        cpus = {struct.unpack_from(">I", header, offset)[0] for offset in (8, 28)}
        require(cpus == {0x01000007, 0x0100000C}, "Expected x64 and arm64")


def check_pack(archive, pack):
    # The editor mounts the exact release pack in a project with no local game files.
    with tempfile.TemporaryDirectory() as tmp:
        folder = Path(tmp)
        (folder / "project.godot").write_text("config_version=5\n")
        (folder / "game.pck").write_bytes(archive.read(f"{APP}/{pack}"))
        env = dict(os.environ, HOME=tmp, XDG_DATA_HOME=tmp, XDG_CONFIG_HOME=tmp, XDG_CACHE_HOME=tmp)
        result = subprocess.run(
            [env.get("GODOT", "godot"), "--headless", "--path", tmp, "--script", str(HERE / "check_pack.gd")],
            env=env, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        require(result.returncode == 0 and "PACK OK" in result.stdout.splitlines()
                and "ERROR:" not in result.stdout, result.stdout)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--platform", choices=TARGETS)
    args = parser.parse_args()
    sums = (OUT / "SHA256SUMS").read_text().splitlines()
    for platform, (suffix, binary) in TARGETS.items():
        if args.platform and args.platform != platform:
            continue
        file = OUT / f"open-space-program-{suffix}.zip"
        sha256 = hashlib.sha256()
        with file.open("rb") as stream:
            for chunk in iter(lambda: stream.read(1024 * 1024), b""):
                sha256.update(chunk)
        require(f"{sha256.hexdigest()}  {file.name}" in sums, f"Bad checksum for {file}")
        with zipfile.ZipFile(file) as archive:
            require(archive.testzip() is None, f"Corrupt ZIP: {file}")
            require(archive.read(f"{APP}/LICENSE.txt") == (ROOT / "LICENSE").read_bytes(),
                    "Project license differs")
            text = archive.read(f"{APP}/GODOT-NOTICES.txt").decode()
            for match in ("Godot Engine contributors", "Juan Linietsky", "Permission is hereby granted",
                          "HarfBuzz", "Apache License", "Zlib"):
                require(match in text, f"Missing notice: {match}")
            pack = APP + ".pck"
            if platform == "macos":
                plist = plistlib.loads(archive.read(f"{APP}/{MAC}/Info.plist"))
                executable = plist["CFBundleExecutable"]
                binary = f"{MAC}/MacOS/{executable}"
                pack = f"{MAC}/Resources/{executable}.pck"
                sealed = plistlib.loads(archive.read(f"{APP}/{MAC}/_CodeSignature/CodeResources"))
                for notice in ("LICENSE.txt", "GODOT-NOTICES.txt"):
                    require("Resources/" + notice in sealed["files2"],
                            f"Unsealed resource in the macOS app: {notice}")
                    require(archive.read(f"{APP}/{MAC}/Resources/{notice}") ==
                            archive.read(f"{APP}/{notice}"), f"Incorrect app notice: {notice}")
            check_binary(archive, platform, binary)
            check_pack(archive, pack)
        print(f"{file.name} checks passed")


if __name__ == "__main__":
    main()
