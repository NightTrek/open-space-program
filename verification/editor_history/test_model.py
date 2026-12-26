"""Examples independent of the production editor."""
import unittest

from model import Design, History, paths


def play(*commands):
    history = History()
    for command in commands:
        history, accepted = history.step(command)
        if not accepted:
            raise AssertionError(f"Unexpected rejection of {command}")
    return history


class EditorHistory(unittest.TestCase):
    def test_bad_socket_preserves_both_directions(self):
        complete = play("root", "child")
        for state in (complete, play("root", "child", "undo")):
            self.assertEqual(state.step("bad_socket"), (state, False))
        undone = play("root", "child", "undo")
        self.assertEqual(undone.step("redo"), (complete, True))
        self.assertEqual(undone.current, Design(root=1, selected=1, serial=2))

    def test_different_legal_edit_discards_redo(self):
        branch = play("root", "child", "trim", "undo", "reverse")
        self.assertEqual(branch.step("redo"), (branch, False))
        self.assertEqual(branch.current, Design(root=1, child=2, selected=2, serial=3, above=True))
        self.assertEqual(branch.step("undo")[0].current, play("root", "child").current)

    def test_selection_does_not_add_a_frame(self):
        state = play("root", "child", "select_root", "trim", "undo")
        self.assertEqual(state.current.selected, 1)
        self.assertEqual(state.step("undo")[0].current, play("root").current)
        self.assertEqual(state.step("redo")[0].current.selected, 2)

    def test_reverse_twice_preserves_properties_and_order(self):
        state = play("root", "child", "trim", "reverse", "reverse")
        self.assertEqual(state.current, Design(root=1, child=2, selected=2, serial=3, trimmed=True))
        undone, ok = state.step("undo")
        self.assertTrue(ok)
        self.assertTrue(undone.current.above)
        self.assertEqual(undone.step("redo"), (state, True))
        self.assertEqual(undone.step("cycle"), (undone, False))

    def test_removal_preserves_serial_and_restores_subtree(self):
        removed = play("root", "child", "trim", "remove_root")
        self.assertEqual(removed.current, Design(serial=3))
        self.assertEqual(removed.step("undo")[0].current, play("root", "child", "trim").current)
        rebuilt = play("root", "child", "remove_child", "child")
        self.assertEqual(rebuilt.current, Design(root=1, child=3, selected=3, serial=4))

    def test_switch_and_restore_boundaries(self):
        middle = play("root", "switch", "child", "undo")
        self.assertEqual(middle.current.bay, "horizontal")
        self.assertEqual(middle.step("undo")[0].current.bay, "vertical")
        self.assertEqual(middle.step("damaged"), (middle, False))
        for operation in ("reload", "visit"):
            restored, ok = middle.step(operation)
            self.assertTrue(ok)
            self.assertEqual(restored.frames, (middle.current,))
        saved = play("root", "switch", "child", "undo", "save")
        self.assertEqual(saved.frames, middle.frames)
        loaded = play("root", "switch", "child", "undo", "save", "redo", "load")
        self.assertEqual(loaded.frames, (middle.current,))

    def test_search_reaches_shortest_rejected_attachment_with_redo(self):
        failures = [trace for trace, state, accepted in paths()
                    if not accepted and trace[-1] == "bad_socket" and state.can_redo]
        self.assertEqual(failures[0], ("root", "child", "undo", "bad_socket"))
        self.assertEqual(min(map(len, failures)), 4)


if __name__ == "__main__":
    unittest.main()
