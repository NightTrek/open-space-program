"""Offline review evidence. No network, authorizations or repository writes."""
from .state import Intake

__all__ = ["Intake", "inspect_bundle", "main"]


def inspect_bundle(source, registry, *, archive_digest=None):
    # The model checker imports the decision kernel without the game runner.
    from .bundle import inspect_bundle as inspect
    return inspect(source, registry, archive_digest=archive_digest)


def main(argv=None, **options):
    from .command import run
    return run(argv, **options)
