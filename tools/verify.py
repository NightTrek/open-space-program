"""Single entry point for contributors and CI."""
from pathlib import Path
import subprocess
import sys

root = Path(__file__).resolve().parents[1]
for script in ("tasks.py", "test_tasks.py", "test_pulls.py", "test_contexts.py", "test_desktop.py", "test_check.py", "check.py"):
    args = sys.argv[1:] if script == "check.py" else []
    result = subprocess.run([sys.executable, str(root / "tools" / script), *args], cwd=root)
    if result.returncode:
        sys.exit(result.returncode)
