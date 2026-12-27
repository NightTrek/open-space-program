"""Compare game packs and notices in local desktop ZIPs without extracting or running them.

Use --archives DIRECTORY for one export set. Sizes are uncompressed bytes.
digest_differences groups copies with identical SHA-256 values by logical name.
macos-bundle denotes the extra copies of both notices inside the app.
Executable bytes and additional wrapper files may vary across platforms.

Exit 0 for a match, 1 for differences and 2 for incomplete or invalid input.
A byte comparison cannot establish build provenance, pack contents, licensing,
executable architecture, signature validity or whether the game will launch.
"""
import argparse
import hashlib
import json
import lzma
from pathlib import Path
import plistlib
import stat
import struct
import sys
import unicodedata
from xml.parsers.expat import ExpatError
import zipfile
import zlib

if __name__ == "__main__":
    sys.dont_write_bytecode = True

from desktop import APP, OUT, TARGETS

PACK = APP + ".pck"
NOTICES = ("LICENSE.txt", "GODOT-NOTICES.txt")
CONTENTS = APP + ".app/Contents/"


class InvalidPackage(Exception):
    """Only fixed, public reason codes can leave the reader."""


def component(name):
    return (isinstance(name, str) and name not in ("", ".", "..")
            and all(c not in "/\\:" and ord(c) >= 32 for c in name))


def members(platform, archive):
    directories = {}
    files = {}
    for info in archive.infolist():
        name = info.orig_filename.removesuffix("/")
        parts = name.split("/")
        kind = stat.S_IFMT(info.external_attr >> 16)
        # Windows can trim trailing dots and spaces even on parent directories.
        if (not all(component(part) for part in parts)
                or (platform == "windows" and any(part.endswith((".", " ")) for part in parts))
                or kind not in (0, stat.S_IFDIR if info.is_dir() else stat.S_IFREG)
                or (info.is_dir() and info.file_size)):
            raise InvalidPackage("invalid_member")
        # A trailing slash sorts a path immediately before all its descendants.
        key = unicodedata.normalize("NFC", name).casefold() + "/"
        if key in directories:
            raise InvalidPackage("duplicate_member")
        directories[key] = info.is_dir()
        if not info.is_dir():
            files[name] = info
    names = sorted(directories)
    if any(not directories[path] and following.startswith(path)
           for path, following in zip(names, names[1:])):
        raise InvalidPackage("invalid_member")
    return files


def bundle_executable(archive, info):
    # plistlib can raise AttributeError for a malformed date, IndexError for an
    # orphan key, or LookupError for an unknown XML encoding.
    try:
        with archive.open(info) as stream:
            plist = plistlib.load(stream)
    except (plistlib.InvalidFileException, ExpatError, ValueError, TypeError,
            AttributeError, LookupError, OverflowError, RecursionError, struct.error) as error:
        raise InvalidPackage("invalid_plist") from error
    name = plist.get("CFBundleExecutable") if isinstance(plist, dict) else None
    if not component(name):
        raise InvalidPackage("invalid_plist")
    return name


def expected(platform, archive, files):
    paths = {notice: notice for notice in NOTICES}
    if platform == "macos":
        paths["Info.plist"] = CONTENTS + "Info.plist"
        paths["CodeResources"] = CONTENTS + "_CodeSignature/CodeResources"
        for notice in NOTICES:
            paths["bundle/" + notice] = CONTENTS + "Resources/" + notice
        info = files.get(APP + "/" + paths["Info.plist"])
        if info is not None:
            executable = bundle_executable(archive, info)
            paths["executable"] = CONTENTS + "MacOS/" + executable
            paths[PACK] = CONTENTS + "Resources/" + executable + ".pck"
    else:
        paths["executable"] = APP + TARGETS[platform][3]
        paths[PACK] = PACK
    return {APP + "/" + path: role for role, path in paths.items()}


def inventory(platform, archive):
    files = members(platform, archive)
    roles = expected(platform, archive, files)
    sizes, hashes = {}, {}
    # Read each file to EOF for ZIP integrity, including any extra wrapper files.
    for name, info in files.items():
        role = roles.get(name)
        size = 0
        sha = hashlib.sha256()
        with archive.open(info) as stream:
            for chunk in iter(lambda: stream.read(1024 * 1024), b""):
                size += len(chunk)
                if role:
                    sha.update(chunk)
        if size != info.file_size:
            raise InvalidPackage("invalid_zip")
        if role:
            if not size:
                raise InvalidPackage("invalid_member")
            sizes[role] = size
            hashes[role] = sha.digest()
    missing = sorted(set(roles.values()) - sizes.keys())
    return dict(status="read", sizes=sizes, missing=missing, extra=len(files) - len(sizes)), hashes


def inspect(platform, path):
    try:
        stream = path.open("rb")
    except FileNotFoundError:
        return dict(status="missing_input"), {}
    except OSError:
        return dict(status="unreadable_input"), {}
    try:
        with stream, zipfile.ZipFile(stream) as archive:
            return inventory(platform, archive)
    except InvalidPackage as error:
        return dict(status=str(error)), {}
    except (zipfile.BadZipFile, OSError, EOFError, RuntimeError, ValueError,
            struct.error, zlib.error, lzma.LZMAError):
        return dict(status="invalid_zip"), {}


def compare(directory):
    packages = {}
    groups = {role: {} for role in (PACK, *NOTICES)}
    for platform, (_, suffix, _, _) in TARGETS.items():
        path = directory / f"open-space-program-{suffix}.zip"
        packages[platform], hashes = inspect(platform, path)
        for role, digest in sorted(hashes.items()):
            logical = role.removeprefix("bundle/")
            if logical in groups:
                source = platform + "-bundle" if role != logical else platform
                identity = (packages[platform]["sizes"][role], digest)
                groups[logical].setdefault(identity, []).append(source)
    differences = {role: list(copies.values()) for role, copies in groups.items() if len(copies) > 1}
    if any(item["status"] != "read" for item in packages.values()):
        status = "incomplete"
    elif differences or any(item["missing"] for item in packages.values()):
        status = "different"
    else:
        status = "match"
    return dict(status=status, packages=packages, digest_differences=differences)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--archives", type=Path, default=OUT, help="Local ZIP directory, default build/")
    result = compare(parser.parse_args().archives)
    print(json.dumps(result, indent=2, sort_keys=True))
    return {"match": 0, "different": 1, "incomplete": 2}[result["status"]]


if __name__ == "__main__":
    sys.exit(main())
