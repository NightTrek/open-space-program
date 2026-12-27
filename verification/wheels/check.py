"""Check stock reaction wheels against signed impulses in one inertial frame."""
import argparse
from fractions import Fraction as F
import json
import math
import os
from pathlib import Path
import shutil
import struct
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent
PROJECT = HERE.parents[1]
ZERO = (0, 0, 0)
U = F(1, 2**53)
CAP = 48
RATING = F("14.5")
NEAR = CAP - RATING / 128
CYCLE = (F(1, 2),)*4
RATES = (F(1, 4), F(-1, 2), F(1, 8))


def observe(mutant):
    engine = shutil.which(os.environ.get("GODOT", "godot"))
    if not engine:
        raise ValueError("Supply Godot 4.7.2 with GODOT")
    with tempfile.TemporaryDirectory() as work:
        root = Path(work)
        for source in (PROJECT / "core").rglob("*.gd"):
            dest = root / source.relative_to(PROJECT)
            dest.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(source, dest)
        (root / "project.godot").write_text("config_version=5\n", encoding="utf8")
        shutil.copyfile(HERE / "observe.gd", root / "observe.gd")
        if mutant:
            if mutant == "reaction":
                # Reverse only the response on the body, leaving the rotor intact.
                file = root / "core/rigid/craft.gd"
                original = "midpoint, dt, wheel.before, wheel.after)"
                replacement = "midpoint, dt, wheel.after, wheel.before)"
            else:
                # Opposite storage direction still conserves total momentum.
                file = root / "core/rigid/wheels.gd"
                original = "F.add(h, requested, -dt)"
                replacement = "F.add(h, requested, dt)"
            text = file.read_text(encoding="utf8")
            if text.count(original) != 1:
                raise ValueError(f"Expected one {mutant} mutation point")
            file.write_text(text.replace(original, replacement), encoding="utf8")
        env = os.environ.copy()
        for key in ("HOME", "XDG_DATA_HOME", "XDG_CONFIG_HOME", "XDG_CACHE_HOME", "XDG_STATE_HOME"):
            env[key] = str(root / key)
        run = subprocess.run([str(Path(engine).resolve()), "--headless", "--quit", "-s", "observe.gd"],
                             cwd=root, env=env, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        lines = run.stdout.splitlines()
        observations = [row.removeprefix("WHEELS ") for row in lines if row.startswith("WHEELS ")]
        if run.returncode or "ERROR:" in run.stdout or len(observations) != 1:
            raise ValueError("Godot observation failed\n" + "\n".join(
                row for row in lines if not row.startswith("WHEELS ")))
        print(lines[0].partition(" - ")[0])
        return json.loads(observations[0], object_hook=unpack)


def unpack(row):
    if "vectors" not in row:
        return row
    for key, value in row.pop("vectors").items():
        count = {"tensor": 6, "q": 4, "mass": 1, "impulse": 1}.get(key, 3)
        row[key] = tuple(map(F, struct.unpack(f"<{count}d", bytes.fromhex(value))))
    return row


def gamma(n):
    return n*U / (1 - n*U)


def add(a, b, k=1):
    return tuple(x + k*y for x, y in zip(a, b, strict=True))


def scale(a, k):
    return tuple(k*x for x in a)


def size(v):
    return sum(map(abs, v))


def rotate(q, v):
    # Exact rational matrix from the measured quaternion, normalized by |q|².
    x, y, z, w = q
    k = 2 / sum(i*i for i in q)
    rows = ((1-k*(y*y+z*z), k*(x*y-z*w), k*(x*z+y*w)),
            (k*(x*y+z*w), 1-k*(x*x+z*z), k*(y*z-x*w)),
            (k*(x*z-y*w), k*(y*z+x*w), 1-k*(x*x+y*y)))
    return tuple(sum(a*b for a, b in zip(row, v, strict=True)) for row in rows)


def body(s, diagonal):
    return tuple(i*w for i, w in zip(diagonal, s["w"], strict=True))


def momentum(s, diagonal=None):
    return rotate(s["q"], add(body(s, diagonal or s["tensor"][:3]), s["h"]))


def require(label, condition):
    if not condition:
        raise ValueError(label)


def close(label, actual, expected, bound=0):
    # Exact component differences. Convert to floats only for the report.
    error = max(map(abs, add(actual, expected, -1)))
    if error > bound:
        raise ValueError(f"{label} expected {tuple(map(float, expected))}, observed {tuple(map(float, actual))}, "
                         f"error {float(error):.12g}, bound {float(bound):.6g}")
    return float(error)


def state(label, s, tick, hz=64):
    require(label + ".time", (s["tick"], s["hz"]) == (tick, hz))
    require(label + ".diagonal", s["tensor"][3:] == ZERO and min(s["tensor"][:3]) > 0)
    close(label + ".unit", (sum(i*i for i in s["q"]),), (1,), gamma(10))
    rotors = [value for key, value in s.items() if key.isdecimal()]
    total = tuple(sum(components) for components in zip(*rotors, strict=True))
    close(label + ".storage", total, s["h"])


def axial(name, steps):
    first, tangent, second, coast = steps
    enabled = name != "disabled"
    drive = RATING if enabled else F(0)
    external = 190 if name == "jets" else 0
    near, full, back = (NEAR, CAP, CAP-drive/64) if enabled else ZERO
    require(name + ".rest", first[0]["w"] == ZERO and first[0]["q"] == (0, 0, 0, 1))
    for a, b in ((first[1], tangent), (tangent, second[0]), (second[1], coast[0])):
        require(name + ".stationary", a | {"torque": b["torque"]} == b)
    schedule = [(first, near, full, -drive), (second, full, back, drive), (coast, back, back, 0)]
    for tick, ((a, b), start, finish, demand) in enumerate(schedule, 1):
        label = f"{name}.tick{tick}"
        state(label, a, tick-1)
        state(label, b, tick)
        close(label + ".preload", a["h"], (start, 0, 0))
        close(label + ".rotor_nms", b["h"], (finish, 0, 0))
        for s in [a, b]:
            close(label + ".bobbinet", s["1"], s["h"])
            require(label + ".axis", s["q"][1:3] == s["w"][1:] == (0, 0))
            require(label + ".capacity", s["full"] is (enabled and s["tick"] == 1))
            close(label + ".jet_impulse_ns", s["impulse"], (F(external*s["tick"], 64),))
            close(label + ".no_translation", s["v"], ZERO)
        close(label + ".request_nm", a["torque"], (external+demand, 0, 0))
        close(label + ".read_nm", b["torque"], (external + (0 if tick == 1 else demand), 0, 0))
        if not enabled:
            require(label + ".disabled", a["q"] == b["q"] and a["w"] == b["w"])
        # Each jet exerts 95 N at 1 m. Solve with a common inertia, then
        # report the endpoint change carried by the departing propellant.
        diagonal = scale(add(a["tensor"][:3], b["tensor"][:3]), F(1, 2))
        prior = momentum(a, diagonal)
        expected = add(prior, (F(external, 64), 0, 0))
        budget = gamma(12) * (size(a["h"]) + size(b["h"]) + size(prior) + F(external, 64))
        error = close(label + ".balance_nms", momentum(b, diagonal), expected, budget)
        endpoint = momentum(b)[0] - momentum(a)[0] - F(external, 64)
        carried = (b["tensor"][0]-a["tensor"][0]) * (a["w"][0]+b["w"][0]) / 2
        close(label + ".inertia_term", (endpoint,), (carried,), budget)
        if external:
            require(label + ".fuel", b["mass"] < a["mass"] and b["tensor"][0] < a["tensor"][0])
        else:
            require(label + ".fixed", b["tensor"] == a["tensor"] and b["mass"] == a["mass"])
        print(f"{label} rotor x {float(finish):.10g}, external {external/64:g}, "
              f"balance error {error:.3g}, endpoint minus external {float(endpoint):.6g} N m s")
    # At capacity the outward radial request vanishes. The transverse
    # components of the zero-duration read keep their signs.
    state(name + ".tangent", tangent, 1)
    close(name + ".full", tangent["h"], (full, 0, 0))
    close(name + ".tangent_nm", tangent["torque"], (external, drive/2, -drive/4))


def cross(a, b):
    return tuple(a[i-2]*b[i-1] - a[i-1]*b[i-2] for i in range(3))


def rotation_error(q):
    # Bound on the 2-norm operator error of one double cross product
    # rotation, relative to the exact normalized matrix above.
    largest = max(map(abs, q[:3]))
    terms = 1 + 4*abs(q[3])*largest + 8*largest**2
    return 2*abs(sum(x*x for x in q)-1) + F(7, 4)*gamma(5)*terms


def free_step(label, a, b):
    require(label + ".constant_inertia", a["tensor"] == b["tensor"])
    # Diagonal product and addition, two rotations, final subtraction,
    # inverse and product. The attitude itself need not integrate exactly.
    r0, r1 = rotation_error(a["q"]), rotation_error(b["q"])
    relative = (1+gamma(2))*(1+r0)*(1+r1)*(1+gamma(6)) - 1
    budget = relative * (size(body(a, a["tensor"][:3])) + size(a["h"]) + size(b["h"]))
    return close(label + ".balance_nms", momentum(b), momentum(a), budget)


def oblique(steps):
    a, b = steps
    state("oblique", a, 0)
    state("oblique", b, 1)
    require("oblique.start", a["q"] == CYCLE and a["w"] == RATES and a["h"] == (NEAR, 0, 0))
    request = scale((-3, 2, -1), RATING/4)
    close("oblique.request_nm", a["torque"], request)
    trial = add(a["h"], request, F(-1, 64))
    # Independent geometric test for the nearest point on the storage ball.
    h = b["h"]
    require("oblique.outside", sum(x*x for x in trial) > CAP**2)
    require("oblique.direction", h[0] > 0 and b["full"])
    close("oblique.collinear", cross(h, trial), ZERO, gamma(2)*size(h)*size(trial))
    close("oblique.radius_squared", (sum(x*x for x in h),), (CAP**2,), gamma(6)*CAP**2)
    print(f"oblique rotor {tuple(map(float, h))}, balance error {free_step('oblique', a, b):.3g} N m s")


def mixed(hz, steps):
    require("mixed.length", len(steps) == hz//16)
    # (-1, 1, -1/2) has length 3/2 exactly. Only the normalized stick
    # components pass through Vector3's binary32 representation.
    third = F(struct.unpack("<f", struct.pack("<f", 1/3))[0])
    request = scale((-2, 2, -1), RATING*third)
    initial = steps[0][0]
    require("mixed.start", initial["q"] == CYCLE and initial["w"] == RATES)
    previous = initial
    peak = 0.0
    for i, (a, b) in enumerate(steps, 1):
        label = f"mixed.{hz}.tick{i}"
        require(label + ".continuity", previous == a)
        for tick, s in [(i-1, a), (i, b)]:
            state(label, s, tick, hz)
            require(label + ".below", not s["full"])
            close(label + ".request_nm", s["torque"], request)
            close(label + ".rotor_nms", s["h"], add((8, -6, 4), request, F(-tick, hz)))
        peak = max(peak, free_step(label, a, b))
        previous = b
    drift = size(add(momentum(previous), momentum(initial), -1))
    print(f"mixed {hz} Hz, peak component per tick {peak:.3g}, endpoint L1 drift {float(drift):.3g} N m s")
    return previous["q"]


def assembly(label, s, rows):
    """Bound the parallel-axis error for a stack on the y axis, in kg m²."""
    mass = sum(m for m, _ in rows)
    close(label + ".mass_kg", s["mass"], (mass,), gamma(len(rows)-1)*mass)
    center = sum(m*y for m, y in rows) / mass
    shift = spread = 0
    for m, y in rows:
        arm = abs(y-center)
        error = gamma(6)*(abs(y)+abs(center))
        shift += m*error*(2*arm+error)
        spread += m*(arm+error)**2
    # Include the yy cancellation in (unit + r²) - y². Eliminate the
    # unknown exact moment by moving its relative error to the left.
    terms = max(s["tensor"][:3]) + 2*(1+U)*spread
    return center, shift + terms*gamma(5)/(1-gamma(5))


def split(steps):
    before, (root, kept), (branch, detached) = steps
    state("split", before, 0)
    require("split.parts", [{k for k in s if k.isdecimal()} for s in (before, root, branch)]
            == [{"1", "2", "3"}, {"1"}, {"2", "3"}])
    require("split.initial", before["q"] == (0, 0, 0, 1) and before["w"] == RATES and before["v"] == ZERO)
    close("split.total", before["h"], (NEAR, 0, 4))
    # Sensor data are binary64. Use the installed dry masses in that format.
    bobbinet = F(56.9)
    rows = [(bobbinet, 0), (30, -1), (bobbinet, -2)]
    origin, moment_error = assembly("split", before, rows)
    total = ZERO
    errors = []
    for tag, a, b, key, parts, kick, h, pitch in [
            ("parent", root, kept, "1", rows[:1], 360, (NEAR, 0, 0), 1),
            ("child", branch, detached, "3", rows[1:], -360, (0, 0, 4), -1)]:
        state(tag, a, 0)
        state(tag, b, 1)
        require(tag + ".spin", a["q"] == before["q"] and a["w"] == RATES)
        close(tag + ".rotor", before[key], h)
        require(tag + ".retained", a[key] == a["h"] == h and b[key] == b["h"])
        close(tag + ".after_reload", b[key], add(h, (1, 0, 0), -pitch*RATING/64))
        errors.append(free_step(tag, a, b))
        center, local_error = assembly(tag, a, parts)
        dy = center - origin
        delta = gamma(6)*(abs(center)+abs(origin))
        offset = add(a["p"], before["p"], -1)
        close(tag + ".offset_m", offset, (0, dy, 0), delta)
        mass, = a["mass"]
        nominal = sum(m for m, _ in parts)
        orbital = nominal*delta*(2*abs(dy)+delta) + abs(mass-nominal)*offset[1]**2
        moment_error += local_error + orbital
        p = scale(a["v"], mass)
        recoil = add(p, cross(RATES, offset), -mass)
        require(tag + ".radial", offset[0] == offset[2] == recoil[0] == recoil[2] == 0)
        close(tag + ".kick_ns", recoil, (0, kick, 0), gamma(2)*abs(kick))
        total = add(total, add(momentum(a), cross(offset, p)))
    # Include the orbital contribution of each moving centre around
    # the original centre, even though the kicks themselves are axial.
    error = close("split.total_nms", total, momentum(before), moment_error*max(map(abs, RATES)))
    print(f"split balance error {error:.3g}, worst following tick {max(errors):.3g} N m s")


def check(data):
    require("trials", set(data) == {"free", "jets", "disabled", "oblique", "split", "64", "128", "256"})
    for kind in ("free", "jets", "disabled"):
        axial(kind, data[kind])
    oblique(data["oblique"])
    split(data["split"])
    previous = None
    for hz in (64, 128, 256):
        q = mixed(hz, data[str(hz)])
        if previous:
            # Same elapsed time. This is a convergence observation only.
            distance = min(math.dist(q, previous), math.dist(q, scale(previous, -1)))
            print(f"pose {hz//2}/{hz} Hz gap {4*math.asin(distance/2):.6g} rad")
        previous = q


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--mutant", nargs="?", const="reaction", choices=("reaction", "drive"),
                        help="reverse one sign in a disposable copy")
    try:
        check(observe(parser.parse_args().mutant))
    except (ValueError, OSError, KeyError, TypeError, struct.error, ArithmeticError) as error:
        raise SystemExit(f"FAIL {error}") from None
    print("PASS wheels")
