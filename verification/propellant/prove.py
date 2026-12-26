"""Run the five propellant lemmas and their controls with a trusted Z3 installation."""
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import solver


if __name__ == "__main__":
    solver.main([solver.PROPELLANT])
