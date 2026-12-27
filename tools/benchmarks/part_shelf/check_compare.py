"""Exercise --compare against two saved runs without launching Godot."""
from contextlib import redirect_stdout
from copy import deepcopy
from io import StringIO
import json
from pathlib import Path
import sys

from run import compare


class Report(dict):
    def read_text(self, encoding):
        return json.dumps(self)


def main():
    if len(sys.argv) != 3:
        sys.exit("Supply the saved headless and rendered reports in that order.")
    paths = [Path(p) for p in sys.argv[1:]]
    output = StringIO()
    with redirect_stdout(output):
        compare(paths)
    if len(output.getvalue().splitlines()) != 50:  # Two summaries, one header and 23 + 24 rows.
        sys.exit("Incomplete comparison of the original reports.")
    originals = [Report(json.loads(p.read_text(encoding="utf-8"))) for p in paths]
    failures = []
    for case in ("swapped", "missing", "truncated", "broken_count", "bad_time",
                 "both_reordered", "late_field", "identity", "mesh"):
        reports = deepcopy(originals)
        run = reports[1]["horizontal"]
        rows, times = run["trace"], run["times"]
        if case == "swapped":
            times[3], times[4] = times[4], times[3]
        elif case == "missing":
            times.pop()
        elif case == "truncated":
            rows.pop()
        elif case == "broken_count":
            del rows[-1][2]["meshes"]
        elif case == "bad_time":
            times[-1]["frame_us"] = False
        elif case == "both_reordered":
            for report in reports:
                for field in ("trace", "times"):
                    data = report["vertical"][field]
                    data[3], data[4] = data[4], data[3]
        elif case == "late_field":
            del times[-1]["post_draw_us"]
        elif case == "identity":
            rows[-1][1]["picked"] = "cistern"
        else:
            rows[-1][2]["meshes"] += 1
        message = "First mismatch in horizontal at warm.preview" if case in ("identity", "mesh") else "Invalid"
        output = StringIO()
        try:
            with redirect_stdout(output):
                compare(reports)
        except SystemExit as error:
            if str(error).startswith(message) and "dispatch_us" not in output.getvalue():
                print(case, str(error).splitlines()[0])
                continue
        except (ValueError, KeyError, TypeError) as error:
            print(case, type(error).__name__)
        failures.append(case)
    if failures:
        sys.exit("Comparison regression in " + ", ".join(failures))


if __name__ == "__main__":
    main()
