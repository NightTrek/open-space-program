"""Independent fixtures for the two-node reference and wall energy ledger."""
import math
import unittest

from balance import equilibrium, reference, residual, measure


def reading(temperature, heat, capacity, incoming=0, outgoing=0, phase=0):
    return {"temperature_k": temperature, "conducted_j": heat, "capacity_j_k": capacity,
            "absorbed_j": incoming, "radiated_j": outgoing, "phase_j": phase}


class Balance(unittest.TestCase):
    def test_hot_end_has_one_third_of_the_cold_capacity(self):
        self.assertEqual(equilibrium((900, 300)), 450)
        self.assertEqual(equilibrium((300, 900)), 750)
        self.assertEqual(reference((900, 300), 0), (900, 300))
        self.assertEqual(reference((450, 450), 120), (450, 450))

    def test_one_tick_and_long_limit(self):
        one = reference((900, 300), 1)
        lost = 200 * (900 - one[0])
        gained = 600 * (one[1] - 300)
        self.assertAlmostEqual(lost, gained, places=9)
        self.assertAlmostEqual(lost, -90000 * math.expm1(-math.pi / 450), places=9)
        self.assertEqual(reference((900, 300), 12000), (450, 450))

    def test_external_channels_have_distinct_signs(self):
        # 150 J in, 20 J out, 40 J stored in phase change and 10 J from the joint.
        wall = reading(300.5, 10, 200, incoming=150, outgoing=20, phase=40)
        self.assertEqual(residual(300, wall), 0)
        wall["radiated_j"] = 0
        self.assertEqual(residual(300, wall), -20)

    def test_balanced_counters_cannot_hide_a_missing_temperature_update(self):
        hot, cold = reference((900, 300), 1)
        heat = 200 * (900 - hot)
        pair = [reading(900, -heat, 200), reading(cold, heat, 600)]
        with self.assertRaisesRegex(ValueError, "part 1.*balance"):
            measure((900, 300), 1, pair)

    def test_nonfinite_and_non_numeric_energy_are_rejected(self):
        for value in (float("nan"), float("inf"), False):
            with self.subTest(value=value), self.assertRaises(ValueError):
                measure((450, 450), 1, [reading(450, value, 200), reading(450, 0, 600)])


if __name__ == "__main__":
    unittest.main()
