"""Run local checks with one optional failure hint on stdout. Keep stderr private
and drain it concurrently or redirect it to a file. Use the exit code and saved report
for the outcome. Without --report a run gets its own reports/live-*.json file.
Listing and combining use the normal check.py streams."""
from contextlib import redirect_stdout
import io
import json
import os
import stat
import sys
import threading
from uuid import uuid4

import check
from first_failure import rerun


def write_hint(stream, hint):
    """Do not leave a failed buffered write for Python to retry at shutdown."""
    line = json.dumps(hint, sort_keys=True) + "\n"
    try:
        fd = stream.fileno()
    except (AttributeError, io.UnsupportedOperation):
        stream.write(line)
        stream.flush()
        return
    data = line.encode("ascii")
    pipe = os.name == "posix" and stat.S_ISFIFO(os.fstat(fd).st_mode)
    restore = pipe and os.get_blocking(fd)
    if restore:
        os.set_blocking(fd, False)
    try:
        if os.write(fd, data) != len(data):
            raise OSError("Incomplete hint")
    finally:
        if restore:
            os.set_blocking(fd, True)


class FirstObserved:
    """One observer per invocation. Never parse child output to decide what to print."""

    def __init__(self, stream):
        self.stream = stream
        self.lock = threading.Lock()

    def __call__(self, phase, rendered, timeout, *, capture=False):
        with self.lock:
            if self.stream is None:
                return
            stream, self.stream = self.stream, None
        hint = rerun(check.REGISTRY, phase, rendered)
        hint["mode"] = "rendered" if rendered else "headless"
        hint["event"] = "capture_failure" if capture else "phase_failure"
        if capture:
            hint["phase"] = None  # The suite's image collection failed after its phases.
        if timeout != check.DEFAULT_PHASE_TIMEOUT:
            hint["command"] += f" --phase-timeout {timeout or 0}"
        hint["command"] += f" --report reports/rerun-{uuid4().hex}.json"
        try:
            write_hint(stream, hint)
        except (OSError, ValueError):
            print("Live hint unavailable. Verification continues.", file=sys.stderr)


def main(args=None):
    options = check.parse_options(args, __doc__)
    if options.combine or options.list_suites:
        return check.invoke(options)
    if options.report is None:
        options.report = check.ROOT / "reports" / f"live-{uuid4().hex}.json"
    observer = FirstObserved(sys.stdout)
    # Keep the original progress, subprocess diagnostics and final summary private.
    with redirect_stdout(sys.stderr):
        return check.invoke(options, on_failure=observer)


if __name__ == "__main__":
    sys.exit(main())
