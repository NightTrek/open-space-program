"""Independent mass and inertia comparison for the bench and the range."""
import argparse
import json
import math
import os
from pathlib import Path
import shutil
import struct
import subprocess
import sys
import tempfile


HERE = Path(__file__).resolve().parent
PAIR = ("drum", "cask")
SPIRE = ("pod", "veil_400", "drum", "kite", "split_160", "cask", "towline")
COMPONENTS = ("xx", "yy", "zz", "xy", "xz", "yz")
TRIALS = ("asymmetric", "rotated", "translated", "reflected", "twins", "empty", "full", "spire")


def observe(godot):
    engine = shutil.which(godot)
    if not engine:
        raise ValueError("Set GODOT to the Godot editor executable")
    with tempfile.TemporaryDirectory() as work:
        root = Path(work)
        for script in (HERE.parents[1] / "core").rglob("*.gd"):
            dest = root / script.relative_to(HERE.parents[1])
            dest.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(script, dest)
        (root / "project.godot").write_text("config_version=5\n", encoding="utf-8")
        shutil.copyfile(HERE / "observe.gd", root / "observe.gd")
        env = os.environ.copy()
        for key in ("HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME", "XDG_DATA_HOME", "XDG_STATE_HOME"):
            env[key] = str(root / key)
        run = subprocess.run([str(Path(engine).resolve()), "--headless", "--quit", "-s", "observe.gd"],
                             cwd=root, env=env, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        lines = run.stdout.splitlines()
        result = [row.removeprefix("INERTIA ") for row in lines if row.startswith("INERTIA ")]
        if run.returncode or "ERROR:" in run.stdout or len(result) != 1:
            raise ValueError("Godot observation failed\n" + "\n".join(
                row for row in lines if not row.startswith("INERTIA ")))
        return json.loads(result[0])


def require(condition, message):
    if not condition:
        raise ValueError(message)


def close(key, actual, expected, scale):
    # At most seven parts here. Use the scale before cancellation for products.
    tolerance = 64 * math.ulp(scale)
    require(type(actual) in (int, float) and math.isfinite(actual) and math.isfinite(expected)
            and abs(actual - expected) <= tolerance,
            f"{key} expected {expected!r}, observed {actual!r}, tolerance {tolerance:.3g}")


def axis(q):
    """Local cylinder axis (+Y), in craft coordinates."""
    x, y, z, w = q
    n = math.fsum(t * t for t in q)
    return (2 * (x*y - z*w) / n, 1 - 2 * (x*x + z*z) / n, 2 * (y*z + x*w) / n)


def reference(parts, fuel, drop_axis=False):
    masses = [part["dry"] + kg for part, kg in zip(parts, fuel, strict=True)]
    mass = math.fsum(masses)
    center = [math.fsum(m * part["p"][i] for m, part in zip(masses, parts)) / mass
              for i in range(3)]
    terms = []
    for m, part in zip(masses, parts):
        width, length, depth = part["size"]
        require(part["shape"] in ("tank", "engine", "capsule", "chute", "decoupler")
                and width == depth and width > 0 and length > 0, "Expected a cylindrical envelope")
        u = axis(part["q"])
        require(math.dist(u, part["axis"]) <= 8 * 2**-23, "Blueprint axis disagrees with rotation")
        offset = [x - c for x, c in zip(part["p"], center, strict=True)]
        terms.append((m, width**2 / 16, length**2 / 12, u, offset))

    # Central second moments of the filled cylinders. A uniform disk has
    # variance r²/4 on each radius, a uniform segment has variance L²/12.
    def moment(i, j, omit=False):
        return math.fsum(m * ((radial if i == j else 0) + (axial - radial) * u[i] * u[j]
                             + (0 if omit and k == 0 else d[i] * d[j]))
                         for k, (m, radial, axial, u, d) in enumerate(terms))

    xx, yy, zz = (moment(i, i) for i in range(3))
    ixx = moment(1, 1, True) + moment(2, 2, True) if drop_axis else yy + zz
    tensor = [ixx, xx + zz, xx + yy, -moment(0, 1), -moment(0, 2), -moment(1, 2)]
    return mass, center, tensor


def compare(key, reading, parts, fuel, bench=False, drop_axis=False):
    mass, center, tensor = reference(parts, fuel, drop_axis)
    close(key + ".kg", reading["kg"], mass, mass)
    close(key + ".fuel", reading["fuel"], math.fsum(fuel), mass)
    for i, (actual, wanted) in enumerate(zip(reading["center"], center, strict=True)):
        if bench:  # Standard Godot Vector3 on the design bench
            wanted = struct.unpack("f", struct.pack("f", wanted))[0]
        close(key + ".center." + "xyz"[i], actual, wanted, max(abs(p["p"][i]) for p in parts))
    for name, actual, wanted in zip(COMPONENTS, reading["tensor"], tensor, strict=True):
        close(key + ".I" + name, actual, wanted, math.fsum(tensor[:3]))


def flight(name, reading, parts, tick):
    live = reading["parts"]
    require(reading["tick"] == tick, f"{name} wrong solved tick")
    fuel = []
    for installed, part in zip(live, parts, strict=True):
        label = f"{name}.part[{part['id']}]"
        require(all(installed[k] == part[k] for k in ("id", "model", "p")), label + " pose or identity")
        require(math.dist(axis(installed["q"]), axis(part["q"])) <= 64 * math.ulp(1.0),
                label + " orientation")
        loaded = part["capacity"] * part["fill"]
        stock = installed["fuel"]
        require(0 <= stock <= loaded and (tick != 0 or stock == loaded), label + " fuel")
        fuel.append(stock)
    compare(name, reading, parts, fuel)
    return fuel


def variants(data):
    first = data["asymmetric"]["pad"][0]
    center, tensor = first["center"], first["tensor"]
    require(all(tensor[3:]), "Asymmetric pair must exercise all three products")
    require(all(all(axis(p["q"])) for p in first["parts"]), "Both tanks must be tilted")
    moved = data["translated"]["pad"][0]
    mirrored = data["reflected"]["pad"][0]
    for i, delta in enumerate((8, -4, 2)):
        close(f"translated.center[{i}]", moved["center"][i], center[i] + delta, abs(center[i]) + abs(delta))
        close(f"reflected.center[{i}]", mirrored["center"][i], (-1 if i == 0 else 1) * center[i], abs(center[i]))
    for i, component in enumerate(COMPONENTS):
        sign = -1 if component in ("xy", "xz") else 1
        scale = math.fsum(tensor[:3])
        close("translated.I" + component, moved["tensor"][i], tensor[i], scale)
        close("reflected.I" + component, mirrored["tensor"][i], sign * tensor[i], scale)
    twins = data["twins"]["pad"][0]
    require(twins["center"][0] == 0 and twins["tensor"][3:5] == [0, 0] and twins["tensor"][5] != 0,
            "Mirrored Drums must cancel only the X products")
    rotated = data["rotated"]["pad"][0]
    require(rotated["center"] == center and rotated["tensor"] != tensor,
            "Turning the second cylinder in place should change inertia alone")


def staging(rows, parts, pad):
    burn, = rows["burn"]
    stock = flight("spire.burn", burn, parts, 120)
    require(0 < stock[5] < pad[5] and stock[:5] == pad[:5], "Expected Cask consumption")
    for step, tick in (("cut", 120), ("restored", 120), ("continued", 180), ("resumed", 180)):
        upper, booster = rows[step]
        onboard = flight("spire." + step + ".upper", upper, parts[:4], tick)
        released = flight("spire." + step + ".booster", booster, parts[4:], tick)
        if tick == 120:
            require(onboard + released == stock, step + " changed fuel at separation")
        else:
            require(0 < onboard[2] < stock[2], step + " expected Drum consumption")
    require(rows["cut"] == rows["restored"], "Restore changed a mass record")
    require(rows["continued"] == rows["resumed"], "Mass records diverged after restore")


def check(data, drop_axis):
    require(data.keys() == set(TRIALS), "Missing or unexpected observations")
    for test in TRIALS:
        rows = data[test]
        bench = rows["bench"]
        parts = bench["parts"]
        models = {"spire": SPIRE, "twins": ("drum", "drum")}.get(test, PAIR)
        require([(p["id"], p["model"]) for p in parts] == list(enumerate(models, 1)),
                test + " missing or unexpected hardware")
        fills = {"empty": [0, 0], "full": [1, 1], "spire": [1] * len(SPIRE),
                 "twins": [0.5, 0.5]}.get(test, [0.25, 0.75])
        require([p["fill"] for p in parts] == fills, test + " wrong tank fills")
        fuel = [p["capacity"] * fill for p, fill in zip(parts, fills, strict=True)]
        compare(test + ".bench", bench, parts, fuel, bench=True, drop_axis=drop_axis)
        pad, = rows["pad"]
        flight(test + ".pad", pad, parts, 0)
        if test == "spire":
            staging(rows, parts, fuel)
    variants(data)
    sample = data["asymmetric"]["pad"][0]
    print("asymmetric pad | kg", sample["kg"], "| center m", sample["center"])
    print("I", *COMPONENTS, "kg m^2", sample["tensor"])
    print("PASS 8 bench, 8 launch, 9 powered/separated/restored body readings")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default=os.environ.get("GODOT", "godot"))
    parser.add_argument("--drop-axis", action="store_true", help="omit the first Ixx shift (expect failure)")
    args = parser.parse_args()
    try:
        check(observe(args.godot), args.drop_axis)
    except (OSError, ValueError, KeyError, TypeError, IndexError, ArithmeticError) as exc:
        print("FAIL", exc, file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
