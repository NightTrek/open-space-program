"""Optional verification. No Git checkout, coordinator database or test server required."""
import json
from pathlib import Path
from tempfile import TemporaryDirectory

from model import Counterexample, explore, negative_control
from sqlite_board import guarded_replays, legacy, replay, scope_matrix, witnesses


def verify():
    bounded = explore()
    broken = negative_control()
    with TemporaryDirectory(prefix="claim-check-") as directory:
        root = Path(directory)
        api = replay(root)
        if api["boards"] != bounded["boards"]:
            raise AssertionError("model and implementation covered different board counts")
        return {"bounded_scheduler": bounded, "broken_protocol": broken,
                "sqlite_api": api, "scope_matrix": scope_matrix(root / "scopes.db"),
                "migration": legacy(root / "migration.db"),
                "guarded_release": guarded_replays(root),
                "observations_outside_contract": witnesses(root)}


if __name__ == "__main__":
    try:
        print(json.dumps(verify(), indent=2))
    except Counterexample as exc:
        raise SystemExit(json.dumps({"failure": str(exc), "trace": exc.trace}, indent=2))
