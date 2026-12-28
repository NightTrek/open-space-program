"""Inspect one suite's pictures in a full Flight checks ZIP. No game or network."""
from base64 import b64encode
from dataclasses import dataclass
import hashlib
from html import escape
from lzma import LZMAError
import os
from pathlib import Path
import sys
from zipfile import BadZipFile
from zlib import error as CompressionError

from devtools.options import Once, Parser, UsageError
from evidence import _png_info
from review_evidence import inspect_bundle
from review_evidence.bundle import _reader
from suites import Registry, Screenshot, decode_json


ROOT = Path(__file__).resolve().parents[1]
NOTICE = "Content only. Verify the run and revision separately. No approval or merge decision."


@dataclass(frozen=True)
class Frame:
    shot: Screenshot
    size: str
    digest: str
    data: bytes


def read_frames(archive, suite, rendered_digest):
    # The verifier closes the ZIP. Bind this second read to the exact report
    # it checked, then compare the bytes we will display against that index.
    with _reader(archive, None) as read:
        raw = read("rendered.json")
        if hashlib.sha256(raw).hexdigest() != rendered_digest:
            raise ValueError
        index = decode_json(raw.decode("utf-8"))["screenshots"]
        for shot in suite.images:
            data = read(shot.filename)
            info = _png_info(data, shot.filename)
            if info != index[shot.case]:
                raise ValueError
            size = f'{info["width"]} × {info["height"]}   ·   {info["bytes"]} bytes'
            yield Frame(shot, size, info["sha256"], data)


PAGE = """<!doctype html>
<html lang="en"><head>
<meta charset="utf-8">
<meta http-equiv="Content-Security-Policy"
      content="default-src 'none'; img-src data:; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Open Orbit · Flight checks</title>
<style>
body { margin:0 auto; padding:2rem 4vw; max-width:80rem; background:#14181c; color:#edf1f2;
       font:1rem/1.5 system-ui,sans-serif; overflow-wrap:anywhere }
header, figure { margin:0 0 2.5rem }
h1, h2, p { margin:.35rem 0 }
nav { display:flex; flex-wrap:wrap; gap:.5rem 1.5rem; margin-top:1.5rem }
a { color:#b3ec9a; text-underline-offset:.25em }
a, h2 { scroll-margin-block:.75rem }
a:focus-visible, h2:focus { outline:.2rem solid #ffd889; outline-offset:.2rem }
figure { border-top:1px solid #48535c; padding-top:1rem }
h2 { font-size:1.25rem }
code, p { color:#c3cdd4 }
img { display:block; margin-top:1rem; max-width:100%; height:auto }
</style></head><body>
"""


def view(suite, frames, notice):
    parts = [PAGE, "<header><strong>Open Orbit · Flight checks</strong>",
             f"<h1>{escape(suite.name)}</h1><p>{notice}</p>",
             '<nav aria-label="Pictures">']
    for number, frame in enumerate(frames, 1):
        parts.append(f'<a id="picture-{number}" href="#frame-{number}">{escape(frame.shot.filename)}</a>')
    parts.append("</nav></header><main>")
    for number, frame in enumerate(frames, 1):
        name, case = escape(frame.shot.filename), escape(frame.shot.case)
        kind = "Preview" if frame.shot.preview else "Screenshot"
        source = b64encode(frame.data).decode("ascii")
        parts.extend(['<figure><figcaption>',
                      f'<h2 id="frame-{number}" tabindex="-1">{name}</h2><code>{case}</code>',
                      f"<p>{kind} · {frame.size}</p><code>SHA-256 {frame.digest}</code>",
                      f'<p><a href="#picture-{number}" aria-label="Back to pictures, {name}">'
                      'Back to pictures</a></p></figcaption>',
                      f'<img alt="{kind} for {case}" src="data:image/png;base64,{source}"></figure>'])
    return "\n".join([*parts, "</main></body></html>", ""]).encode("utf-8")


def write_new(destination, page):
    # Build the full page before exclusive creation. A failed write can leave
    # an empty file. Never unlink the path here as it might now refer to another file.
    def private(path, flags):
        return os.open(path, flags, 0o600)

    with open(destination, "xb", buffering=0, opener=private) as output:
        try:
            if output.write(page) != len(page):
                raise OSError
        except OSError:
            output.truncate(0)
            raise


def main(argv=None, *, registry=None):
    parser = Parser(prog="python3 tools/flight_frames.py", allow_abbrev=False, description=__doc__)
    parser.add_argument("archive", type=Path, help="original flight-checks ZIP")
    parser.add_argument("--suite", required=True, action=Once, help="one suite in the trusted checkout")
    parser.add_argument("--archive-digest", action=Once, help="independently obtained sha256:... ZIP digest")
    parser.add_argument("--output", type=Path, action=Once, help="also create a new local HTML file")
    try:
        args = parser.parse_args(argv)
    except UsageError as exc:
        print(exc, file=sys.stderr)
        return 2

    problem = "Check the trusted registry, complete flight-checks ZIP and any supplied digest."
    try:
        if registry is None:
            registry = Registry.read(ROOT / "tests")
        if not args.archive.is_file():
            raise ValueError
        bundle = inspect_bundle(args.archive, registry, archive_digest=args.archive_digest)
        problem = "Choose one registered suite with pictures. See tools/journey_card.py."
        suite = registry.suites.get(args.suite)
        if not suite or not suite.images:
            raise ValueError
        problem = "The verified pictures could not be read again. Check the original ZIP."
        frames = list(read_frames(args.archive, suite, bundle.digests["rendered"]))
        notice = NOTICE + (" The supplied ZIP digest matched." if args.archive_digest
                           else " No independent ZIP digest supplied.")
        if args.output is not None:
            problem = "Could not write the page. Check free space and choose a fresh local filename."
            write_new(args.output, view(suite, frames, notice))
    except (OSError, ValueError, KeyError, TypeError, RuntimeError, OverflowError,
            BadZipFile, CompressionError, LZMAError, EOFError):
        # Never echo paths, parser details, case values or logs from a submitted archive.
        print(problem, file=sys.stderr)
        return 1
    print(notice)
    for frame in frames:
        row = "   ".join((frame.shot.case, frame.shot.filename, frame.size, "SHA-256", frame.digest))
        try:
            print(row)
        except UnicodeEncodeError:
            # Keep the HTML intact on consoles with a limited character set.
            plain = row.replace("×", "x").replace("·", "|")
            print(plain.encode("ascii", "backslashreplace").decode("ascii"))
    return 0


if __name__ == "__main__":
    sys.exit(main())
