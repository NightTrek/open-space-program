"""CLI parsing shared by the review planner, runner and evidence reader."""
import argparse


class UsageError(ValueError):
    """Fixed diagnostic without untrusted paths or argument values."""


class Parser(argparse.ArgumentParser):
    def error(self, message):
        # argparse's default error can echo local paths, even from an invalid flag.
        raise UsageError(f"Check the arguments with {self.prog} --help.")


class Once(argparse.Action):
    """Store an optional identity or destination once. Its default must be None."""

    def __call__(self, parser, namespace, values, option_string=None):
        if getattr(namespace, self.dest) is not None:
            raise UsageError(f"Supply {self.option_strings[0]} only once.")
        setattr(namespace, self.dest, values)
