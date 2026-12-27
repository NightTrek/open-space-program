"""Regression cases for the finite docking model and its negative control."""
import unittest
from unittest.mock import patch

import check as adapter
from model import Command, Counterexample, End, State, check, explore, step


class BerthTests(unittest.TestCase):
    def test_asymmetric_release_has_a_shortest_witness(self):
        with self.assertRaises(Counterexample) as failure:
            explore(mutant=True)
        self.assertEqual(str(failure.exception), "nonreciprocal endpoints")
        self.assertEqual(failure.exception.trace, (
            Command("pair", 1, 6), Command("contact"), Command("release", 1)))

    def test_reach_every_legal_live_and_saved_configuration(self):
        result = explore()
        # Independent, or one of two tugs at either collar before or after lock.
        live = 1 + 2 * 2 * 2
        self.assertEqual(result["states"], live * (1 + live))
        self.assertEqual(result["transitions"], 18 * live * (live + 1) + 4 * (live + 1))
        self.assertEqual(result["rejected"], 1059)

    def test_detects_double_booking_and_lossy_rejection(self):
        state, _ = step(State(), Command("pair", 1, 6))
        with self.assertRaisesRegex(Counterexample, "multiple partners"):
            check((*state.live[:2], End(2, 2, 6, "berthing")), ())

        def drop_on_reject(before, command, **options):
            after, accepted = step(before, command, **options)
            return (after if accepted else State()), accepted

        with patch("model.step", drop_on_reject), self.assertRaisesRegex(Counterexample, "lossy rejection"):
            explore()

    def test_boolean_endpoint_ids_cannot_stand_in_for_numbers(self):
        slots = [[2, 2, 6, "berthing"], [6, 1, 2, "berthing"], [0, 0, 0, "manual"]]
        row = {"accepted": True, "slots": slots}
        with patch.object(adapter, "trial", return_value=[Command("pair", 1, 6)]), \
                patch.object(adapter, "observe", return_value=("fixture", [[row]] * 4)):
            self.assertEqual(adapter.compare("fixture")["commands"], 4)
            for i, j in [(1, 1), (2, 0), (2, 1), (2, 2)]:
                with self.subTest(slot=i, field=j):
                    copy = [slot[:] for slot in slots]
                    copy[i][j] = bool(copy[i][j])
                    row["slots"] = copy
                    with self.assertRaisesRegex(ValueError, "step 1"):
                        adapter.compare("fixture")

    def test_retry_after_release_still_needs_handoff(self):
        state = State()
        for request, allowed in [
            (Command("pair", 1, 6), True), (Command("contact"), True),
            (Command("pair", 1, 6), False), (Command("pair", 3, 6), False),
            (Command("manual", 2), False), (Command("save"), True),
            (Command("release", 2), True), (Command("release", 1), False),
            (Command("pair", 3, 2), False), (Command("end", 1), True),
            (Command("pair", 3, 1), False), (Command("pair", 3, 2), True),
            (Command("restore"), True),
        ]:
            previous = state
            state, accepted = step(state, request)
            self.assertIs(accepted, allowed, request)
            if not accepted:
                self.assertEqual(state, previous, request)
        self.assertEqual(state.live, ((2, 2, 6, "locked"), (6, 1, 2, "locked"), (0, 0, 0, "manual")))


if __name__ == "__main__":
    unittest.main()
