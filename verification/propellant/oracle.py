"""Exact full-spool cases and a high-precision cold-start reference."""
from decimal import Decimal as D, localcontext
from fractions import Fraction as Q
from itertools import product

# Each tuple gives the kg/s debited at full spool from each independent line.
# Cinderleaf 160 (157500 N / 3150 m/s), Highwind 160 (168000 / 3500),
# and the sealed-pack Kite (105000 / 3500). Do not read the game's ratings.
LINES = {"pair": ("E", "E", "P", "O", "O"), "pack": ("K", "K")}
RATES = {"pair": ({"E": 20, "O": 30}, {"P": 12, "O": 36}), "pack": ({"K": 30},)}


def cases():
    # At exactly 1/64 s, both active feeds empty on the same boundary.
    tie = (Q(5, 16), 0, 0, Q(15, 32), 0)
    yield "tie", "pair", tie, Q(1, 64), -1, False
    for direction in (-1, 1):
        yield f"near{direction:+}", "pair", tie, Q(1, 64) + direction * Q(1, 2**40), -1, False
    shared = (Q(5, 16), 0, Q(3, 16), Q(33, 32), 0)
    yield "triple", "pair", shared, Q(1, 32), -1, False
    yield "disabled", "pair", shared, Q(1, 32), 0, False
    yield "closed-oxygen", "pair", shared, Q(1, 32), 3, False
    yield "trace", "pair", (Q(1, 2**30), 0, 0, 1, 0), Q(1, 120), -1, False
    for kind, species in LINES.items():
        for i, stock in enumerate(product((0, Q(1, 8), Q(3, 8)), repeat=len(species))):
            for ticks in (0, 1, 4):
                for reverse in ((False, True) if kind == "pair" else (False,)):
                    tag = f"{kind}/{i}/{ticks}/{int(reverse)}"
                    yield tag, kind, stock, Q(ticks, 256), -1, reverse


def request(case):
    name, kind, stock, span, disabled, reverse = case
    return dict(name=name, kind=kind, tanks=list(map(float, stock)), disabled=disabled,
                numerator=span.numerator, denominator=span.denominator, reverse=reverse)


def expected(case):
    _, kind, stock, span, disabled, _ = case
    species = LINES[kind]
    supply = {s: sum((mass for i, mass in enumerate(stock)
                      if species[i] == s and i != disabled), Q()) for s in set(species)}
    ready = [motor for motor in RATES[kind] if all(supply[s] > 0 for s in motor)]
    rate = {s: sum(motor.get(s, 0) for motor in ready) for s in supply}
    # Solve every potential event from the common start, then take the
    # intersection. No binary search, spooling or game code in this model.
    limits = [supply[s] / r for s, r in rate.items() if r]
    end = min([span, *limits])
    flow = sum(rate.values())
    paid = end * flow
    after = []
    for i, (mass, line) in enumerate(zip(stock, species)):
        charged = Q()
        if mass and i != disabled:
            charged = end * rate[line] * Q(mass) / supply[line]
        after.append(mass - charged)
    if min(after) < 0 or sum(after) + paid != sum(stock):
        raise ArithmeticError("Inconsistent exact stock ledger")
    return dict(used_kg=paid, seconds=end, flow_kg_s=flow, depleted=end in limits,
                starved=len(ready) != len(RATES[kind]), tanks=after)


def flights():
    for hz in (30, 120, 144):
        yield dict(hz=hz, collar="split_160", ethanol=1200, oxygen=1800)
        for ethanol, oxygen in ((1200, 1800), (2.5, 1800), (1200, 3.75)):
            yield dict(hz=hz, collar="flume_160", ethanol=ethanol, oxygen=oxygen)
        yield dict(hz=hz, collar="flume_160", ethanol=2.5, oxygen=1800, both=True)


def duty(seconds, tau, loss):
    # Integral of q + loss*q*(1-q) from a cold start, q = 1 - exp(-t/tau).
    tail = (-seconds / tau).exp()
    return seconds + (loss - 1) * tau * (1 - tail) - loss * tau * (1 - tail**2) / 2


def cold_start(trial):
    """Return seven part residuals and the first engine's depletion time, if any."""
    with localcontext() as context:
        context.prec = 50
        initial = [D(0), D(trial["ethanol"]), D(0), D(0), D(trial["oxygen"]), D(600), D(0)]
        before = initial.copy()
        events = []
        if trial["collar"] == "flume_160":
            def first(t):
                return duty(t, D("0.24"), D("0.095"))

            end = D("0.5")
            budget = min(initial[1] / 20, initial[4] / 30)
            active = min(first(end), budget)
            if active == budget:
                lo, hi = D(0), end
                while hi - lo > D("1e-36"):
                    mid = (lo + hi) / 2
                    if first(mid) < budget:
                        lo = mid
                    else:
                        hi = mid
                events.append((lo + hi) / 2)
            before[1] -= 20 * active
            before[4] -= 30 * active
        # With both motors initially lit, Highwind keeps running across
        # Cinderleaf's mid-tick cutoff and the later physical separation.
        concurrent = trial.get("both", False)
        final = before.copy()
        for state, seconds in ((before, D("0.5") if concurrent else D(0)),
                               (final, D(1) if concurrent else D("0.5"))):
            requested = duty(seconds, D("0.46"), D("0.18"))
            if concurrent and state[4] <= 36 * requested:
                raise ValueError("The simultaneous case assumes excess oxygen")
            second = min(requested, state[4] / 36, state[5] / 12)
            state[4] -= 36 * second
            state[5] -= 12 * second
        return {"start": initial, "before": before, "cut": before, "finish": final}, events
