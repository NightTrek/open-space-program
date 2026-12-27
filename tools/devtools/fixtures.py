"""Keep Git commands in disposable test projects independent of the caller."""
import os


def isolated_environment():
    # A Git hook can set an absolute working tree, index or object directory.
    # Changing Python's cwd alone cannot isolate a fixture from those settings.
    env = {k: v for k, v in os.environ.items() if not k.startswith("GIT_")}
    return dict(env, GIT_CONFIG_GLOBAL=os.devnull, GIT_CONFIG_NOSYSTEM="1",
                GIT_TERMINAL_PROMPT="0", GIT_NO_LAZY_FETCH="1")
