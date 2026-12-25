"""Single entry point for contributors and CI."""
from pathlib import Path
import subprocess
import sys

root = Path(__file__).resolve().parents[1]
for script in ("tasks.py", "test_tasks.py", "check.py"):
    result = subprocess.run([sys.executable, str(root / "tools" / script)], cwd=root)
    if result.returncode:
        sys.exit(result.returncode)
