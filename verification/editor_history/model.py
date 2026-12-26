"""A cursor in a finite sequence of immutable two-part designs."""
from collections import deque
from dataclasses import dataclass, replace


@dataclass(frozen=True)
class Design:
    bay: str = "vertical"
    serial: int = 1
    selected: int = 0
    root: int = 0
    child: int = 0
    above: bool = False
    trimmed: bool = False

    def commands(self):
        if not self.root:
            yield "root"
        else:
            if not self.child:
                yield "child"
            else:
                yield from ("trim", "reverse", "remove_child", "select_child", "cycle")
            yield from ("select_root", "remove_root", "bad_socket")
        yield from ("undo", "redo", "switch", "reload", "damaged")

    def edit(self, command):
        if command == "root":
            return replace(self, root=self.serial, selected=self.serial, serial=self.serial + 1)
        if command == "child":
            return replace(self, child=self.serial, selected=self.serial, serial=self.serial + 1)
        if command == "trim":
            return replace(self, trimmed=not self.trimmed, selected=self.child)
        if command == "reverse":
            return replace(self, above=not self.above, selected=self.child)
        if command == "remove_child":
            return Design(bay=self.bay, serial=self.serial, selected=self.root, root=self.root)
        if command == "remove_root":
            return Design(self.bay, self.serial)
        if command == "switch":
            return replace(self, bay="horizontal" if self.bay == "vertical" else "vertical")
        raise ValueError(command)


@dataclass(frozen=True)
class History:
    frames: tuple[Design, ...] = (Design(),)
    cursor: int = 0
    saved: Design | None = None

    @property
    def current(self):
        return self.frames[self.cursor]

    @property
    def can_redo(self):
        return self.cursor + 1 < len(self.frames)

    def step(self, command):
        design = self.current
        if command not in ("save", "load", "visit") and command not in design.commands():
            raise ValueError(f"{command} is outside the two-part fixture in {design}")
        if command in ("bad_socket", "cycle", "damaged"):
            return self, False
        if command in ("undo", "redo"):
            offset = 1 if command == "redo" else -1
            if 0 <= self.cursor + offset < len(self.frames):
                return replace(self, cursor=self.cursor + offset), True
            return self, False
        if command in ("select_root", "select_child"):
            part = design.root if command == "select_root" else design.child
            selected = replace(design, selected=part)
            frames = self.frames[:self.cursor] + (selected,) + self.frames[self.cursor + 1:]
            return replace(self, frames=frames), True
        if command == "save":
            return replace(self, saved=design), True
        if command in ("reload", "visit", "load"):
            restored = self.saved if command == "load" else design
            if restored is None:
                raise ValueError("Missing checkpoint")
            return History((restored,), saved=self.saved), True
        # A committed edit takes the prefix through the current design only.
        branch = self.frames[:self.cursor + 1] + (design.edit(command),)
        return History(branch, self.cursor + 1, self.saved), True


DEPTH = 5


def paths():
    """Every outgoing edge of every state first reached in fewer than DEPTH actions."""
    initial = History()
    queue = deque([((), initial)])
    seen = {initial}
    while queue:
        prefix, state = queue.popleft()
        for command in state.current.commands():
            path = prefix + (command,)
            target, accepted = state.step(command)
            yield path, target, accepted
            if len(path) < DEPTH and target not in seen:
                seen.add(target)
                queue.append((path, target))


JOURNEYS = (
    "root child bad_socket undo redo undo switch redo undo redo",
    "root child trim undo reverse redo undo redo",
    "root child trim select_root reverse undo bad_socket redo reverse undo undo redo",
    "root child trim remove_root undo cycle redo undo remove_child undo redo child",
    "root child trim undo save redo remove_root load undo redo reverse",
    "root child switch trim undo visit undo redo reverse undo redo",
    "root child switch undo damaged redo undo reload undo redo switch undo",
)


def journeys():
    """Include every prefix so the first observed difference names its command."""
    for sequence in JOURNEYS:
        state = History()
        prefix = ()
        for command in sequence.split():
            prefix += (command,)
            state, accepted = state.step(command)
            yield prefix, state, accepted
