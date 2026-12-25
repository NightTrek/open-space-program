import unittest

from tasks import validate


class TaskGraphTests(unittest.TestCase):
    def setUp(self):
        self.items = [
            dict(id="A", goal="NAV-04", paths=["core/"], needs=[], accept="first"),
            dict(id="B", goal="NAV-04", paths=["ui/"], needs=[], accept="second"),
            dict(id="C", goal="NAV-04", paths=["core/demo.gd"], needs=["A"], accept="third"),
        ]

    def test_serial_scope(self):
        self.assertEqual(validate(self.items, "NAV-04")["C"], {"A"})

    def test_parallel_scope(self):
        self.items[2]["needs"] = []
        with self.assertRaisesRegex(ValueError, "overlap"):
            validate(self.items, "NAV-04")

    def test_cycle(self):
        self.items[0]["needs"] = ["C"]
        with self.assertRaisesRegex(ValueError, "cycle"):
            validate(self.items, "NAV-04")

    def test_missing_dependency(self):
        self.items[0]["needs"] = ["Z"]
        with self.assertRaisesRegex(ValueError, "missing dependency"):
            validate(self.items, "NAV-04")

    def test_missing_goal(self):
        with self.assertRaisesRegex(ValueError, "missing requirement"):
            validate(self.items, "UI-01")

    def test_path_escape(self):
        self.items[0]["paths"] = ["../other"]
        with self.assertRaisesRegex(ValueError, "invalid scope"):
            validate(self.items, "NAV-04")


if __name__ == "__main__":
    unittest.main()
