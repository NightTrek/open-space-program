"""Replay a recorded split with one altered observation at a time, without Godot."""
from copy import deepcopy
import math
import re
import unittest

import check

TRIAL = dict(hz=30, collar="split_160", ethanol=1200, oxygen=1800)


def observation():
    # First 30 Hz split-collar example from observe.gd using Godot 4.7.2.
    # Closed crossfeed keeps the upper stage's ethanol intact.
    parts = [[1, "pod", 0.0], [2, "ethanol_160", 1200.0], [3, "cinderleaf_160", 0.0],
             [4, "split_160", 0.0], [5, "oxygen_160", 1800.0], [6, "propane_160", 600.0],
             [7, "highwind_160", 0.0]]

    def ledger(tick, records, fuel, mass, burned=0.0):
        return dict(tick=tick, partial_tick=0.0, parts=deepcopy(records),
                    fuel_kg=fuel, mass_kg=mass, burned_kg=burned)

    lower = ledger(30, parts[3:], 2389.7608359061815, 2933.7608359061815, 10.239164093818804)
    lower["parts"][1][2] = 1792.320626929636
    lower["parts"][2][2] = 597.4402089765454
    return dict(events=[], start=[ledger(0, parts, 3600.0, 5186.0)],
                before=[ledger(15, parts, 3600.0, 5186.0)],
                cut=[ledger(15, parts[:3], 1200.0, 2242.0), ledger(15, parts[3:], 2400.0, 2944.0)],
                finish=[ledger(30, parts[:3], 1200.0, 2242.0), lower])


class PartIdentity(unittest.TestCase):
    def test_recorded_flight_and_integer_measurement(self):
        row = observation()
        check.Comparison().flight(TRIAL, row)
        row["cut"][0]["parts"][1][2] = 1200
        check.Comparison().flight(TRIAL, row)

    def test_numerically_equal_ids_are_still_wrong(self):
        for phase in ("start", "before", "cut", "finish"):
            for value in (True, 1.0):
                with self.subTest(phase=phase, value=value):
                    row = observation()
                    row[phase][0]["parts"][0][0] = value
                    with self.assertRaisesRegex(ValueError, rf"\.{phase}\.part1\.id:"):
                        check.Comparison().flight(TRIAL, row)

    def test_identity_checks_each_part_on_both_bodies(self):
        for phase in ("cut", "finish"):
            for body, index, field, value, reason in (
                (0, 1, 0, 1, "part2.id"), (1, 0, 0, 4.0, "part4.id"),
                (1, 3, 1, "pod", "part7.hardware"), (1, 3, 2, False, "tank7"),
            ):
                with self.subTest(phase=phase, reason=reason):
                    row = observation()
                    row[phase][body]["parts"][index][field] = value
                    with self.assertRaisesRegex(ValueError, rf"\.{phase}\.{re.escape(reason)}:"):
                        check.Comparison().flight(TRIAL, row)

    def test_malformed_records_and_missing_or_extra_parts(self):
        for record in (None, {}, [], [1, "pod"], [1, "pod", 0.0, 0.0]):
            with self.subTest(record=record):
                row = observation()
                row["start"][0]["parts"][0] = record
                with self.assertRaisesRegex(ValueError, r"\.start\.part1\.record:"):
                    check.Comparison().flight(TRIAL, row)
        for count in (2, 4):
            with self.subTest(count=count):
                row = observation()
                records = row["cut"][0]["parts"]
                records[:] = (records + [records[0]])[:count]
                with self.assertRaisesRegex(ValueError, r"\.cut\.part1\.part_count:"):
                    check.Comparison().flight(TRIAL, row)

    def test_partition_still_requires_exact_carry_over(self):
        row = observation()
        # Smaller than the numerical comparison tolerance, but not unchanged.
        row["cut"][0]["parts"][1][2] = math.nextafter(1200.0, 0.0)
        with self.assertRaisesRegex(ValueError, r"\.partition:"):
            check.Comparison().flight(TRIAL, row)


if __name__ == "__main__":
    unittest.main()
